#!/usr/bin/env python3
"""뜻풀이 번역 할 일 — 원본(data/i18n/content_src/*.json)에 있는데 번역 원고(data/i18n/content_tr/<코드>/*.json)에 아직 없는 문장.

  python3 tools/i18n/todo_content.py [코드…]      # 기본 en. data/i18n/content_todo/<코드>/c1.json … 을 다시 쓴다(남은 것이 없으면 지운다)
  python3 tools/i18n/todo_content.py --merge <코드> # 번역 담당이 쓴 content_todo_out/<코드>/cN.json 을 묶음별로 검사해 통과한 것만 content_tr 에 합친다
                                                   # (합친 묶음의 todo·todo_out 파일만 지우고, 남은 묶음 번호는 바꾸지 않는다)
할 일을 다시 뽑는 것(첫 줄)은 번역 담당이 아무도 돌지 않을 때만 — 묶음 번호가 새로 매겨진다.

할 일 묶음 = [{"ko": 한국어, "ru": 러시아어 짝(있으면)}, …] — 배우는 차례, 한 묶음 약 5,000글자·500문장 이하.
번역 결과 = {한국어: 번역} — 그 묶음의 ko 를 모두, 번역하지 않을 것은 "" (지침 data/i18n/TRANSLATE_CONTENT_BRIEF.md).
화면 문구(data/i18n/ui_src.json)와 같은 문장은 화면 문구 번역이 이기므로 할 일에 넣지 않는다.
합친 뒤 tools/i18n/pack_content.py 로 서버 묶음을 만든다.
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from content_check import problems  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
I18N = ROOT / 'data/i18n'
SRC = I18N / 'content_src'
MAX_CHARS, MAX_ROWS = 5000, 500


def load(p, default):
    return json.loads(p.read_text(encoding='utf-8')) if p.exists() else default


def areas():
    """[(갈래, [항목…])…] — 파일 이름 차례가 아니라 extract_content.py 의 갈래 차례."""
    from extract_content import AREAS
    return [(n, load(SRC / f'{n}.json', [])) for n, _ in AREAS]


def done(code):
    d = {}
    for p in sorted((I18N / 'content_tr' / code).glob('*.json')):
        d.update(load(p, {}))
    return d


def write_todo(code):
    ui = set(load(I18N / 'ui_src.json', {'s': []})['s'])
    have = done(code)
    rows = [r for _, rs in areas() for r in rs if r['ko'] not in ui and r['ko'] not in have]
    dst = I18N / 'content_todo' / code
    dst.mkdir(parents=True, exist_ok=True)
    for old in dst.glob('c*.json'):
        old.unlink()
    chunks, cur, chars = [], [], 0
    for r in rows:
        if cur and (chars + len(r['ko']) > MAX_CHARS or len(cur) >= MAX_ROWS):
            chunks.append(cur); cur, chars = [], 0
        cur.append(r); chars += len(r['ko'])
    if cur: chunks.append(cur)
    for i, c in enumerate(chunks, 1):
        (dst / f'c{i}.json').write_text(json.dumps(c, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
    if not chunks: dst.rmdir()
    print(f'{code}: 남은 문장 {len(rows)} · 묶음 {len(chunks)}개 ({", ".join(f"c{i} {len(c)}" for i, c in enumerate(chunks, 1))})')


def merge(code):
    todo_dir, out_dir = I18N / 'content_todo' / code, I18N / 'content_todo_out' / code
    area_of = {r['ko']: n for n, rs in areas() for r in rs}
    got_all, bad, merged, done_files = {}, [], [], []
    for tp in sorted(todo_dir.glob('c*.json'), key=lambda p: int(p.stem[1:])):
        op = out_dir / tp.name
        if not op.exists():
            continue
        want = [r['ko'] for r in load(tp, [])]
        try:
            got = load(op, None)
        except json.JSONDecodeError as e:
            bad.append(f'{tp.stem}: JSON 이 안 열림 {e}'); continue
        errs = []
        if not isinstance(got, dict):
            errs.append('{한국어: 번역} 객체가 아님')
        else:
            miss, extra = set(want) - set(got), set(got) - set(want)
            if miss: errs.append(f'빠진 키 {len(miss)}개: {sorted(miss)[:3]}')
            if extra: errs.append(f'원본에 없는 키 {len(extra)}개: {sorted(extra)[:3]}')
            for k in want:
                if k in got:
                    errs += [f'{k!r} → {got[k]!r}: {x}' for x in problems(k, got[k])]
        if errs:
            bad.append(f'{tp.stem}: ' + '\n    '.join(errs[:20])); continue
        got_all.update(got); merged.append(f'{tp.stem} {len(got)} (빈 값 {sum(1 for v in got.values() if not v)})')
        done_files.append((tp, op))
    tr_dir = I18N / 'content_tr' / code
    tr_dir.mkdir(parents=True, exist_ok=True)
    by_area = {}
    for k, v in got_all.items():
        by_area.setdefault(area_of.get(k, 'misc'), {})[k] = v
    for n, rs in areas():
        if n not in by_area: continue
        p = tr_dir / f'{n}.json'
        cur = load(p, {}); cur.update(by_area[n])
        order = {r['ko']: i for i, r in enumerate(rs)}
        cur = dict(sorted(cur.items(), key=lambda kv: order.get(kv[0], 1 << 30)))
        p.write_text(json.dumps(cur, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
    # 합친 묶음의 할 일·결과 파일만 지운다 — 다른 묶음 번호는 그대로(다른 번역 담당이 아직 쓰는 중일 수 있다)
    for tp, op in done_files:
        tp.unlink(); op.unlink()
    print(f'{code}: 합침 {", ".join(merged) or "없음"} → {tr_dir.relative_to(ROOT)}/<갈래>.json')
    if bad:
        print('고칠 것(이 묶음들은 합치지 않음):\n  ' + '\n  '.join(bad))
    return not bad


if __name__ == '__main__':
    if len(sys.argv) == 3 and sys.argv[1] == '--merge':
        sys.exit(0 if merge(sys.argv[2]) else 1)
    for c in sys.argv[1:] or ['en']:
        write_todo(c)
