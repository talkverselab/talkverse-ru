#!/usr/bin/env python3
"""화면 문구 번역 할 일 — 원본(data/i18n/ui_src.json)에 있는데 번역 원고(data/i18n/tr/<코드>.json)에 아직 없는 문구.

  python3 tools/i18n/todo_ui.py                 # 언어마다 data/i18n/todo/<코드>.json 을 다시 쓴다(남은 것이 없으면 지운다)
  python3 tools/i18n/todo_ui.py --merge <코드>  # 번역 담당이 쓴 data/i18n/todo_out/<코드>.json 을 검사하고 tr/<코드>.json 에 합친다

할 일 형식 = 원본과 같은 {"s": [한국어 문장…], "t": [한국어 틀…]}.
번역 결과 형식 = {"s": {한국어: 번역}, "t": {한국어 틀: 번역 틀}} — 할 일의 키를 모두, 번역하지 않을 것은 "" (지침 data/i18n/TRANSLATE_BRIEF.md).
합친 뒤 tools/i18n/pack_ui.py 로 묶음을 만든다.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
I18N = ROOT / 'data/i18n'
HAN = re.compile('[가-힣]')
PH = re.compile(r'\{\d+\}')
CODES = ['en', 'ja', 'zh-Hant', 'th', 'vi', 'id', 'ms', 'fil', 'my', 'km', 'lo', 'hi', 'uz', 'kk', 'mn',
         'es', 'pt', 'de', 'fr', 'it', 'nl', 'zh-Hans', 'tr', 'pl', 'hu', 'el', 'ar', 'fa']  # 12-13 추가 7개(ru = 이 앱이 가르치는 말이라 뺌)


def load(p, default):
    return json.loads(p.read_text(encoding='utf-8')) if p.exists() else default


def write_todo():
    src = load(I18N / 'ui_src.json', None)
    (I18N / 'todo').mkdir(parents=True, exist_ok=True)
    total = 0
    for code in CODES:
        tr = load(I18N / f'tr/{code}.json', {'s': {}, 't': {}})
        s = [k for k in src['s'] if k not in tr.get('s', {})]
        t = [k for k in src['t'] if k not in tr.get('t', {})]
        out = I18N / f'todo/{code}.json'
        if s or t:
            out.write_text(json.dumps({'s': s, 't': t}, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
        elif out.exists():
            out.unlink()
        total += len(s) + len(t)
        print(f'{code}: 남은 문장 {len(s)} · 틀 {len(t)}')
    print('모두', total)


def merge(code):
    todo = load(I18N / f'todo/{code}.json', None)
    got = load(I18N / f'todo_out/{code}.json', None)
    if todo is None or got is None:
        sys.exit(f'todo/{code}.json 또는 todo_out/{code}.json 이 없다')
    errs = []
    for part in ('s', 't'):
        want, have = set(todo[part]), set(got.get(part, {}))
        if want - have: errs.append(f'{part} 빠진 키 {len(want - have)}개: {sorted(want - have)[:3]}')
        if have - want: errs.append(f'{part} 원본에 없는 키 {len(have - want)}개: {sorted(have - want)[:3]}')
        for k, v in got.get(part, {}).items():
            if not isinstance(v, str): errs.append(f'{part} 값이 문자열이 아님: {k!r}')
            elif v and HAN.search(v): errs.append(f'{part} 한글이 남음: {k!r} → {v!r}')
            elif v and sorted(PH.findall(k)) != sorted(PH.findall(v)): errs.append(f'{part} 자리표가 다름: {k!r} → {v!r}')
    if errs:
        sys.exit('\n'.join(errs[:30]))
    p = I18N / f'tr/{code}.json'
    tr = load(p, {'s': {}, 't': {}})
    for part in ('s', 't'):
        tr.setdefault(part, {}).update(got[part])
        tr[part] = dict(sorted(tr[part].items()))
    p.write_text(json.dumps(tr, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
    empty = sum(1 for part in ('s', 't') for v in got[part].values() if not v)
    print(f'{code}: 합침 문장 {len(got["s"])} · 틀 {len(got["t"])} (빈 값 {empty}) → {p.relative_to(ROOT)}')


if __name__ == '__main__':
    if len(sys.argv) == 3 and sys.argv[1] == '--merge':
        merge(sys.argv[2])
    write_todo()
