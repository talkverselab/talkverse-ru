#!/usr/bin/env python3
"""OPI·OPIc 주제별 낱말 원고(data/opi/words_src.py) → assets/data/opi/words_ru.json(서버 원고 대상 — tools/script_publish.py 의 opi 폴더).
  python3 tools/build_opi_words_ru.py      (먼저 tools/build_opi_practice_ru.py 로 practice_ru.json 을 만든 뒤)

자료 = {topics:[{id, words:[{ru, ko, ex?:{ru, ko}}]}]} — 차례·id 는 실전연습 주제(practice_ru.json)와 같다(잠금도 주제 차례를 따른다).
검사: 주제가 실전연습과 하나씩 맞는가 · 주제 안 겹침 · 강세(두 음절 이상 낱말에 하나) · 앱 자료에 나온 같은 낱말 꼴과 강세 자리가 같은가 ·
예문 조각이 그 주제 답안(보기를 모두 채운 문장, 두 성)·질문·보기에 글자 그대로 있는가."""
import glob
import json
import os
import re
import sys
from collections import defaultdict

R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ns = {}
exec(open(f'{R}/data/opi/words_src.py', encoding='utf-8').read(), ns)
W = ns['W']
ACC = '́'
VOW = set('аеёиоуыэюяАЕЁИОУЫЭЮЯ')
CLITIC = {'нибудь', 'то', 'либо', 'таки', 'ка'}
LEVELS = ('basic', 'upgraded', 'advanced')
REF = re.compile(r'\{(\w+)(?::([^}]+))?\}')
GENDER = re.compile(r'<([^<>|]*)\|([^<>|]*)>')
HAN = re.compile('[가-힣]')


def acc(s):
    return s.replace('`', ACC)


def plain(w):
    return w.replace(ACC, '').replace('ё', 'е').replace('Ё', 'Е').lower()


def stress_bad(text):
    bad = []
    for w in re.findall(r'[А-Яа-яЁё́\-]+', text):
        parts = [p for p in w.split('-') if p]
        core = [p for p in parts if p.replace(ACC, '').lower() not in CLITIC]
        for p in core:
            n = sum(c in VOW for c in p)
            marks = p.count(ACC) + p.lower().count('ё')
            if (n >= 2 and marks != 1) or marks > 1:
                bad.append(w)
    return bad


# 앱 자료 전체에서 강세가 붙은 낱말 꼴 → 강세 자리(같은 꼴이 다른 자리로 나오면 둘 다 둔다)
SEEN = defaultdict(set)


def collect(o):
    if isinstance(o, dict):
        for v in o.values():
            collect(v)
    elif isinstance(o, list):
        for v in o:
            collect(v)
    elif isinstance(o, str):
        for w in re.findall(r'[А-Яа-яЁё́]+', o):
            if ACC in w:
                SEEN[plain(w)].add(w.lower().replace('ё', 'е'))


for p in glob.glob(f'{R}/assets/data/**/*.json', recursive=True):
    if p.endswith('opi/words_ru.json'):
        continue
    try:
        collect(json.load(open(p, encoding='utf-8')))
    except ValueError:
        pass

topics = json.load(open(f'{R}/assets/data/opi/practice_ru.json', encoding='utf-8'))['topics']


def texts_of(t):
    """주제의 러시아어 글 — 질문 · 보기(두 성) · 답안 틀을 모든 보기·꼴·두 성으로 채운 것. 소문자."""
    slots = {s['id']: s for s in t['slots']}
    out = [t['q']['ru']]
    for s in t['slots']:
        for o in s.get('options') or []:
            for x in [o['ru'], *(o.get('rf') or {}).values()]:
                out += [GENDER.sub(lambda m: m.group(1 + g), x) for g in (0, 1)]
    for k in LEVELS:
        for line in t[k]:
            ids = [m.group(1) for m in REF.finditer(line['ru']) if m.group(1) in slots]
            n = max([len(slots[i].get('options') or [1]) for i in ids] or [1])
            for i in range(n):
                for g in (0, 1):
                    def one(m):
                        s = slots[m.group(1)]
                        if not s.get('options'):
                            return 'Alex'
                        o = s['options'][i % len(s['options'])]
                        return (o.get('rf') or {}).get(m.group(2), o['ru']) if m.group(2) else o['ru']
                    out.append(GENDER.sub(lambda m: m.group(1 + g), REF.sub(one, line['ru'])))
    return [x.lower() for x in out]


bad, out, n = [], [], 0
ids = [t['id'] for t in topics]
if set(W) != set(ids):
    bad.append(f'주제가 실전연습과 다름: 빠짐 {sorted(set(ids) - set(W))} 남음 {sorted(set(W) - set(ids))}')
for t in topics:
    tid = t['id']
    texts = texts_of(t)
    seen, words = set(), []
    for row in W.get(tid, []):
        if len(row) not in (2, 4):
            bad.append(f'{tid} 칸 수 {row}')
            continue
        ru, ko = acc(row[0]).strip(), row[1].strip()
        if not ru or not HAN.search(ko) or HAN.search(ru):
            bad.append(f'{tid} 빈 칸·글자 {row}')
        if plain(ru) in seen:
            bad.append(f'{tid} 겹침 {ru}')
        seen.add(plain(ru))
        bad += [f'{tid} 강세 「{w}」 ← {ru}' for w in stress_bad(ru)]
        for w in re.findall(r'[А-Яа-яЁё́]+', ru):
            if ACC not in w:
                continue
            known = SEEN.get(plain(w))
            if known and w.lower().replace('ё', 'е') not in known:
                bad.append(f'{tid} 강세 자리가 앱 자료와 다름 「{w}」 ← {sorted(known)}')
        item = {'ru': ru, 'ko': ko}
        if len(row) == 4:
            ex, exko = acc(row[2]).strip(), row[3].strip()
            if not any(ex.lower() in x for x in texts):
                bad.append(f'{tid} 예문 조각이 답안에 없음 「{ex}」')
            bad += [f'{tid} 예문 강세 「{w}」 ← {ex}' for w in stress_bad(ex)]
            item['ex'] = {'ru': ex, 'ko': exko}
        words.append(item)
        n += 1
    if len(words) < 25:
        bad.append(f'{tid} 낱말 {len(words)}개 — 25개 이상')
    out.append({'id': tid, 'words': words})
if bad:
    sys.exit('\n'.join(bad))
json.dump({'written_by': 'c', 'topics': out}, open(f'{R}/assets/data/opi/words_ru.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
print('주제', len(out), '낱말', n, '예문 조각', sum('ex' in w for t in out for w in t['words']))
