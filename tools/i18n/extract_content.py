#!/usr/bin/env python3
"""학습 자료 뜻풀이 뽑기 — assets 의 한국어 뜻풀이·설명을 번역 원본 `data/i18n/content_src/<갈래>.json` 으로(베트남어앱 도구를 옮김, 2026-12-03).

  python3 tools/i18n/extract_content.py

· 갈래 차례 = 배우는 차례(L0 문장 → 문법 한 장 → 언어감각 → 문법 스텝 → 절벽 단어 → 빈도 단어 → 주제 단어 → 회화 → OPI·OPIc → 그 밖의 표).
  앞 갈래에 나온 문장은 뒤 갈래에서 뺀다.
· 뽑지 않는 것: 한글 독음(rd·rd_f·reading — 소리 표기라 번역하면 뜻으로 바뀐다), 도구 메모(_meta)·작업 단계(stage)·제외 사유(x),
  앱이 읽지 않는 옛 파일(dialogues/_meta.json)과 dialogues/L1.json 의 머리말(편 목록 `episodes` 만 뽑는다).
· 독음 줄은 앱이 옮기지 않는다(KoReadingText 등이 material Text) — 그래서 독음과 글자가 같은 뜻풀이(「나」「바다」…)도 그대로 뽑는다.
· 항목 = {"ko": 한국어, "ru": 같은 칸의 러시아어(있으면 — 번역할 때 뜻을 잡는 데 쓴다. 같은 뜻풀이가 여러 낱말에 쓰이면 「 / 」로 4개까지)}.
· 다음 = tools/i18n/todo_content.py(번역 할 일) → 번역 → todo_content.py --merge <코드> → tools/i18n/pack_content.py(서버 묶음).
"""
import csv
import glob
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / 'assets'
DATA = ASSETS / 'data'
HAN = re.compile('[가-힣ㄱ-ㅎㅏ-ㅣ]')
CYR = re.compile('[А-Яа-яЁё]')
SKIP = {'rd', 'rd_f', 'reading', '_meta', 'x', 'stage', 'lemmas'}
READ = {'rd', 'rd_f', 'reading'}
CTX = ('ru', 'es', 'word', 'tx', 'tl', 'stressed')  # 회화 턴의 러시아어 칸 이름은 `es`(키트 그대로)

# (갈래 이름, 파일 glob 들) — 차례가 곧 중복 제거 차례
AREAS = [
    ('sentences', ['data/sentences/**/*.json']),
    ('grammar_points', ['data/grammar/points_ru.json']),
    ('sense', ['data/grammar/sense_course.json']),
    ('grammar_lessons', ['data/grammar/lesson*.json']),
    ('cliff', ['data/cliff/**/*.json']),
    ('freq', ['data/freq/lang_es_top.csv']),
    ('vocab', ['data/vocab/**/*.json']),
    ('dialogues', ['data/dialogues/R[0-5]/**/*.json']),
    ('starter', ['data/dialogues/L[1-3].json#episodes']),  # 처음 편(홈 「오늘의 학습」·학습 탭) — 편 목록만(머리말·등장인물 설명은 화면에 안 나온다)
    ('opi', ['data/opi/practice_ru.json', 'data/opi/words_ru.json']),  # OPI·OPIc 주제·질문·보기·답안 틀({칸} 자리표)·주제별 낱말
    ('misc', ['data/dialogue_topics.json', 'data/map_places.json', 'curriculum_ru.json']),
]


def _ru(o, k):
    """칸 k 의 러시아어 짝 — 여성판(ko_f)이면 여성판(es_f·ru_f)을 먼저."""
    keys = [c + '_f' for c in CTX] + list(CTX) if k.endswith('_f') else CTX
    for c in keys:
        v = o.get(c)
        if isinstance(v, str) and CYR.search(v) and not HAN.search(v):
            return v
    return ''


def walk(o, out, reads):
    if isinstance(o, dict):
        for k, v in o.items():
            if k in READ and isinstance(v, str):
                reads.add(v.strip())
            if k in SKIP:
                continue
            if isinstance(v, str):
                if HAN.search(v):
                    out.append((v, _ru(o, k)))
            else:
                walk(v, out, reads)
    elif isinstance(o, list):
        for v in o:
            if isinstance(v, str):
                if HAN.search(v):
                    out.append((v, ''))
            else:
                walk(v, out, reads)


def read_csv(p, out, reads):
    with open(p, encoding='utf-8') as f:
        for r in csv.DictReader(f):
            ko = (r.get('ko') or '').strip()
            if HAN.search(ko):
                out.append((ko, r.get('word') or ''))


def collect():
    """[(갈래, [(ko, ru)…])…], 독음 집합."""
    reads, areas = set(), []
    for name, pats in AREAS:
        out = []
        for pat in pats:
            pat, _, only = pat.partition('#')  # `파일#칸` = 그 칸만
            for p in sorted(glob.glob(str(ASSETS / pat), recursive=True)):
                if p.endswith('.csv'):
                    read_csv(p, out, reads)
                else:
                    j = json.loads(Path(p).read_text(encoding='utf-8'))
                    walk(j.get(only, []) if only else j, out, reads)
        areas.append((name, out))
    return areas, reads


def main():
    areas, reads = collect()
    dst = ROOT / 'data/i18n/content_src'
    dst.mkdir(parents=True, exist_ok=True)
    for old in dst.glob('*.json'):
        old.unlink()
    # 같은 뜻풀이가 여러 러시아어에 쓰이면(「배」, 「나」…) 짝을 모두 모은다 — 번역 담당이 어느 쪽에도 맞는 말을 고르게
    pairs = {}
    for _, out in areas:
        for ko, ru in out:
            ps = pairs.setdefault(ko, [])
            if ru and ru not in ps and len(ps) < 4:
                ps.append(ru)
    seen, total = set(), 0
    for name, out in areas:
        rows = []
        for ko, _ in out:
            if ko in seen:
                continue
            seen.add(ko)
            ru = ' / '.join(pairs[ko])
            rows.append({'ko': ko, 'ru': ru} if ru else {'ko': ko})
        (dst / f'{name}.json').write_text(json.dumps(rows, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
        total += len(rows)
        print(f'{name}: {len(rows)}문장 · {sum(len(r["ko"]) for r in rows):,}글자 · 러시아어 짝 {sum("ru" in r for r in rows)}')
    clash = sorted({r['ko'] for _, out in areas for r in [{'ko': k} for k, _ in out]} & reads)
    print(f'모두 {total}문장 (독음과 글자가 같은 뜻풀이 {len(clash)} — 독음 줄은 옮기지 않으므로 그대로 둠)')


if __name__ == '__main__':
    main()
