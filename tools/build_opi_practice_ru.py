#!/usr/bin/env python3
"""OPI·OPIc 실전연습 원고(data/opi/practice_src.py) → assets/data/opi/practice_ru.json(서버 원고 대상 — tools/script_publish.py).
  python3 tools/build_opi_practice_ru.py

검사: 틀의 칸·꼴이 보기에 다 있는가, 조사 표기, <남|여> 짝, 그리고 보기를 모두 넣어 본 러시아어 문장마다
두 음절 이상 낱말에 강세(U+0301 또는 ё)가 꼭 하나 있는가. 원고의 ` 는 강세 부호(U+0301)로 바꿔 낸다."""
import itertools
import json
import os
import re
import sys

R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ns = {}
exec(open(f'{R}/data/opi/practice_src.py', encoding='utf-8').read(), ns)
ACC = '́'
LEVELS = ('basic', 'upgraded', 'advanced')
REF_RU = re.compile(r'\{(\w+)(?::([^}]+))?\}')
REF_KO = re.compile(r'\{(\w+)(?::([^}]+))?\}(?:\[([^\]]+)\])?')
JOSA = {'이/가', '은/는', '을/를', '과/와', '으로/로'}
GENDER = re.compile(r'<([^<>|]*)\|([^<>|]*)>')
VOW = set('аеёиоуыэюяАЕЁИОУЫЭЮЯ')
CLITIC = {'нибудь', 'то', 'либо', 'таки', 'ка'}


def acc(s):
    return s.replace('`', ACC) if isinstance(s, str) else s


def fill_ru(tpl, slots, ans, g):
    def one(m):
        s = slots[m.group(1)]
        if not s['options']:
            return 'Alex'
        opt = s['options'][ans[m.group(1)] % len(s['options'])]
        return opt[3][m.group(2)] if m.group(2) else opt[1]
    out = GENDER.sub(lambda m: m.group(1 + g), REF_RU.sub(one, tpl))
    return out


def stress_bad(text):
    bad = []
    for w in re.findall(r"[А-Яа-яЁё`\-]+", text):
        parts = [p for p in w.split('-') if p]
        core = [p for p in parts if p.replace('`', '').lower() not in CLITIC]
        if not core:
            continue
        for p in core:
            n = sum(c in VOW for c in p)
            marks = p.count('`') + p.lower().count('ё')
            if n >= 2 and marks != 1:
                bad.append(w)
            elif marks > 1:
                bad.append(w)
        if len(parts) > len(core) and sum(p.count('`') + p.lower().count('ё') for p in core) != 1:
            bad.append(w)  # 「когда`-нибудь」: 앞 낱말에 강세 하나
    return bad


out, bad = [], []
for t in ns['T']:
    slots = {s['id']: s for s in t['slots']}
    tid = t['id']
    # 칸·꼴·조사
    for k in LEVELS:
        for ru, ko in t[k]:
            for m in REF_RU.finditer(ru):
                s = slots.get(m.group(1))
                if not s:
                    bad.append(f'{tid} 러 칸 없음 {m.group(0)}')
                elif m.group(2):
                    bad += [f'{tid}.{s["id"]} 러 꼴 {m.group(2)} 없음: {o[0]}' for o in (s['options'] or []) if m.group(2) not in o[3]]
            for m in REF_KO.finditer(ko):
                s = slots.get(m.group(1))
                if not s:
                    bad.append(f'{tid} 한 칸 없음 {m.group(0)}')
                    continue
                if m.group(3) and m.group(3) not in JOSA:
                    bad.append(f'{tid} 조사 {m.group(3)}')
                if m.group(2):
                    bad += [f'{tid}.{s["id"]} 한 꼴 {m.group(2)} 없음: {o[0]}' for o in (s['options'] or []) if m.group(2) not in o[2]]
            if ru.count('<') != len(GENDER.findall(ru)):
                bad.append(f'{tid} <남|여> 짝 {ru}')
    for s in t['slots']:
        for o in s['options'] or []:
            for x in [o[1], *o[3].values()]:
                if x.count('<') != len(GENDER.findall(x)):
                    bad.append(f'{tid}.{s["id"]} <남|여> 짝 {x}')
    # 강세 — 보기를 차례로 돌려 모든 보기·꼴·두 성으로 채워 본다
    seen = set()
    texts = [t['q']['ru']]
    for k in LEVELS:
        for ru, _ in t[k]:
            ids = [m.group(1) for m in REF_RU.finditer(ru) if m.group(1) in slots]
            n = max([len(slots[i]['options'] or [1]) for i in ids] or [1])
            for i in range(n):
                for g in (0, 1):
                    texts.append(fill_ru(ru, slots, {x: i for x in ids}, g))
    for x in texts:
        for w in stress_bad(x):
            if (tid, w) not in seen:
                seen.add((tid, w))
                bad.append(f'{tid} 강세 「{w}」 ← {x}')
    if not all(len(t[k]) >= 4 for k in LEVELS):
        bad.append(f'{tid} 단계 문장 수 부족')
    out.append({
        'id': tid, 'group': t['group'], 'title': t['title'], 'q': {'ru': acc(t['q']['ru']), 'ko': t['q']['ko']},
        'slots': [{'id': s['id'], 'ask': s['ask'], **({'hint': s['hint']} if s['hint'] else {}),
                   **({'options': [{'ko': a, 'ru': acc(b), **({'f': f} if f else {}), **({'rf': {k: acc(v) for k, v in rf.items()}} if rf else {})}
                                   for a, b, f, rf in s['options']]} if s['options'] else {})} for s in t['slots']],
        **{k: [{'ru': acc(a), 'ko': b} for a, b in t[k]] for k in LEVELS},
    })
if bad:
    sys.exit('\n'.join(bad))
os.makedirs(f'{R}/assets/data/opi', exist_ok=True)
json.dump({'written_by': 'c', 'topics': out}, open(f'{R}/assets/data/opi/practice_ru.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
print('주제', len(out), '문장', sum(len(t[k]) for t in out for k in LEVELS), ' '.join(f'{k} {sum(len(t[k]) for t in out)}' for k in LEVELS))
