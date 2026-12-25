#!/usr/bin/env python3
"""뜻풀이 번역 원고 → 서버 묶음(베트남어앱 도구를 옮김, 2026-12-03).

  python3 tools/i18n/pack_content.py            # 묶음만 만들어 수를 본다(build/i18n_content/<코드>.json)
  python3 tools/i18n/pack_content.py --upload   # 서버 script/ru/i18n_content/<코드>.json 에 올린다

원고 = data/i18n/content_tr/<코드>/*.json {한국어: 번역}. 앱(lib/core/ui_lang.dart)은 고른 언어의 묶음만
`https://auth.talkverse.uk/art/script/ru/i18n_content/<코드>.json` 에서 받아(ETag) 화면 문구 묶음 뒤에 얹는다 — 빌드·script_publish 없이 반영.
화면 문구와 같은 키는 뺀다(화면 문구가 이긴다). 낱말 카드에서만 다르게 옮길 뜻(답안 문장 속에서는 「헬스장에서」처럼 꼴이 바뀌는 것)은 data/i18n/content_word/<코드>.json 에 적으면 낱말 전용 칸(c)으로 나간다.
검사(tools/i18n/content_check.py)에 걸린 줄은 빼고 센다(앱에서는 한국어로 나온다).
`{name}` 이 든 문장은 앱이 이름을 넣은 뒤에 그리므로 틀(t, `{0}`)로 보낸다. 틀은 고정 글자가 긴 것부터(먼저 맞는 것을 쓴다).
"""
import json
import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from content_check import HAN, problems  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
PREFIX = 'talkverse-art/script/ru/i18n_content'


def pack(code_dir, ui):
    s, t, c, empty, bad = {}, [], {}, 0, 0
    for p in sorted(code_dir.glob('*.json')):
        for ko, tr in json.loads(p.read_text(encoding='utf-8')).items():
            if ko in ui:
                if tr and not problems(ko, tr): c[ko] = tr  # 화면 문구와 글자가 같은 낱말 — 낱말 전용 칸(UiLang.trWord)
                continue
            if not tr: empty += 1; continue
            if problems(ko, tr): bad += 1; continue
            if '{name}' in ko:
                k = ko.replace('{name}', '{0}')
                if not HAN.search(re.sub(r'\{0\}', '', k)): bad += 1; continue  # 「{name}」 뿐인 틀은 모든 문장에 맞아 버린다
                t.append([k, tr.replace('{name}', '{0}')])
            else:
                s[ko] = tr
    t.sort(key=lambda x: -len(x[0].replace('{0}', '')))
    return {'s': s, 't': t, 'c': c}, empty, bad


def main():
    ui = set(json.loads((ROOT / 'data/i18n/ui_src.json').read_text(encoding='utf-8'))['s'])
    out_dir = ROOT / 'build/i18n_content'
    out_dir.mkdir(parents=True, exist_ok=True)
    src = ROOT / 'data/i18n/content_tr'
    packs = {}
    for d in sorted(src.iterdir()) if src.exists() else []:
        if not d.is_dir(): continue
        b, empty, bad = packs[d.name] = pack(d, ui)
        w = ROOT / f'data/i18n/content_word/{d.name}.json'
        if w.exists(): b['c'].update({k: v for k, v in json.loads(w.read_text(encoding='utf-8')).items() if v and not problems(k, v)})
    # 앱은 영어 묶음을 먼저 깔고 고른 언어를 얹는다 — 어느 한 언어의 c 에 있는 열쇠는 모든 언어 c 에 있어야 영어가 새지 않는다(12-26)
    keys = set().union(*(b['c'] for b, _, _ in packs.values()))
    for code, (b, empty, bad) in packs.items():
        ui_tr = json.loads((ROOT / f'assets/data/i18n/{code}.json').read_text(encoding='utf-8'))['s']
        for k in sorted(keys - set(b['c'])):
            v = ui_tr.get(k) or b['s'].get(k)
            if v: b['c'][k] = v
            else: print(f'  {code}: 낱말 칸 「{k}」 번역 없음')
        f = out_dir / f'{code}.json'
        f.write_text(json.dumps(b, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
        print(f'{code}: 문장 {len(b["s"])} · 이름 틀 {len(b["t"])} · 빈 값 {empty} · 검사에 걸려 뺌 {bad} · {f.stat().st_size // 1024}KB')
        if '--upload' in sys.argv:
            r = subprocess.run(['npx', '-y', 'wrangler@4', 'r2', 'object', 'put', f'{PREFIX}/{code}.json', '--file', str(f),
                                '--content-type', 'application/json; charset=utf-8', '--remote'], cwd=ROOT, capture_output=True, text=True)
            if r.returncode != 0: sys.exit(f'올리기 실패 {code}\n{r.stdout[-300:]}{r.stderr[-300:]}')
            print('  올림')


if __name__ == '__main__':
    main()
