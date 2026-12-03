#!/usr/bin/env python3
"""새 회화 초안(data/new_dialogues/L<n>/*.txt) 검사 — 레벨 안 낱말 비율·레벨 밖 낱말·새로 덮은 낱말.
  ../.venv_ru/bin/python tools/new_dialogue_check.py <파일|폴더>...      (원형 표는 ../_review_refs/cliff/merged.json)
초안 형식(섀도잉 프롬프트 답과 같음): 머리 `=== id`·`level: L1`… 뒤 `화자 | 러시아어 | 한국어 | note | emotion=… [| f=여성형 / 한국어]`.
합격 = 2음절 이상 낱말에 모두 강세 부호, L1·L2 는 вы 없음(ты·단수만), 낱말의 90% 이상이 그 레벨 끝 순위 안, 레벨 밖 원형 4종류 이하(옛 회화 분류와 같은 규칙). 학습범위 밖(1,714위~)·표에 없는 말도 레벨 밖으로 센다."""
import csv, glob, json, os, re, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import progress_ru as P
import check_dialogues as C
ROOT = Path(__file__).resolve().parents[1]
REF = ROOT.parent / '_review_refs/cliff'
M = json.load(open(REF / 'merged.json', encoding='utf-8'))
pc = {}
for x in csv.DictReader(open(REF / 'top5000_lemma.csv', encoding='utf-8-sig')):
    k = P.norm(x['lemma']); pc.setdefault(k, {}); pc[k][x['pos']] = pc[k].get(x['pos'], 0) + int(x['count'])
intj = {k for k in M['order'] if k in pc and max(pc[k], key=pc[k].get) == 'INTJ'}
full = [k for k in M['order'] if k not in intj]; f = [M['cnt'][k] for k in full][:P.POP]
rk = {k: i + 1 for i, k in enumerate(full)}
a, b = P.ends(f, 0, [55, 60]); (l1,) = P.ends(f, b, [55]); l2, l3, l4 = P.ends(f, l1, [60, 70, 80])
END = {1: l1, 2: l2, 3: l3, 4: l4}
MISS = {int(k): {w for _, w, _ in v} for k, v in json.load(open(ROOT / 'data/new_dialogues/missing_words.json', encoding='utf-8')).items()}
BASE_NAMES = {'аня', 'катя', 'дима', 'миша', 'алекс', 'стелла', 'name'}


def parse(p):
    head, rows = {}, []
    for ln in open(p, encoding='utf-8').read().splitlines():
        ln = ln.strip()
        if ln.startswith('==='):
            head['id'] = ln[3:].strip()
        elif re.match(r'^[A-D]\s*\|', ln):
            c = [x.strip() for x in ln.split('|')]
            fx = next((x[2:].split(' / ')[0] for x in c[4:] if x.startswith('f=')), '')
            rows.append((c[0], c[1], fx))
        elif ':' in ln and not rows:
            k, v = ln.split(':', 1); head[k.strip()] = v.strip()
    return head, rows


def check(p):
    head, rows = parse(p)
    lv = int(re.sub(r'\D', '', head.get('level', '1')) or 1); e = END[lv]
    names = BASE_NAMES | {P.norm(re.sub(P.rd_ru.ACC, '', x)).lower() for x in re.split(r'[,;/ ]+', head.get('b', '') + ' ' + head.get('names', '')) if x}
    toks = []
    for _, ru, fx in rows:
        for L in P.lemmas(ru.replace('{name}', '') + ' ' + fx.replace('{name}', ''), names):
            w = min(L, key=lambda x: rk.get(x, 10 ** 6)); toks.append((w, rk.get(w, 10 ** 6)))
    if not toks:
        return head.get('id', p), lv, 0, [], set(), False, [], []
    nost = [w for _, ru, fx in rows for w in C.missing_stress(ru + ' ' + fx)]
    vy = [ru for sp, ru, _ in rows if lv < 3 and re.search(r'\b[Вв](ы|ам|ас|ами)\b', P.rd_ru.ACC and ru.replace(P.rd_ru.ACC, ''))]
    known = sum(r <= e for _, r in toks) / len(toks)
    out = sorted({w for w, r in toks if r > e}, key=lambda w: rk.get(w, 10 ** 6))
    new = {w for w, _ in toks if w in MISS.get(lv, set())}
    return head.get('id', p), lv, known, out, new, known >= .9 and len(out) <= 4 and not nost and not vy, nost, vy


def main():
    files = []
    for a in sys.argv[1:]:
        files += sorted(glob.glob(f'{a}/*.txt')) if os.path.isdir(a) else [a]
    cov = {}; bad = 0
    for p in files:
        i, lv, known, out, new, ok, nost, vy = check(p)
        cov.setdefault(lv, set()).update(new); bad += not ok
        print(f"{'OK ' if ok else 'BAD'} {i} L{lv} 아는 {known:.0%} 레벨밖 {len(out)} {' '.join(f'{w}({rk.get(w, chr(8211))})' for w in out[:8])} · 새 낱말 {len(new)}" + (f" · 강세 없음 {' '.join(nost[:6])}" if nost else '') + (f' · L1·L2 에 вы {len(vy)}줄' if vy else ''))
    for lv, s in sorted(cov.items()):
        print(f'L{lv} 새로 덮은 낱말 {len(s)}/{len(MISS[lv])}')
    print('편', len(files), '불합격', bad)


if __name__ == '__main__':
    main()
