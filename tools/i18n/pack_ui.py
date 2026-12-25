#!/usr/bin/env python3
"""화면 문구 번역 묶음 만들기 — data/i18n/tr/<코드>.json(번역 원고) → assets/data/i18n/<코드>.json(앱·서버 원고).

  python3 tools/i18n/pack_ui.py          # 검사하고 묶음을 쓴다

검사: 원본(data/i18n/ui_src.json)에 없는 키는 버리고, 자리표가 원문과 다른 틀·한글이 남은 번역은 빼고 알린다(앱에서는 한국어로 나온다).
묶음 형식 {"s": {한국어: 번역}, "t": [[한국어 틀, 번역 틀]]} — 틀은 긴 것부터(먼저 맞는 것을 쓴다).
새 문구가 생기면 tools/i18n/extract_ui.py → tools/i18n/todo_ui.py(남은 것 = todo/<코드>.json) → 번역해 todo_out/<코드>.json →
tools/i18n/todo_ui.py --merge <코드> → 이 도구 → tools/script_publish.py --publish.
"""
import glob
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from pack_content import pack  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
HAN = re.compile('[가-힣]')
PH = re.compile(r'\{\d+\}')
# 코드에서는 없어졌지만 이미 깔린 앱(빌드 38·TestFlight 2612251744 까지)이 쓰는 문구 — 서버 묶음을 함께 쓰므로 빼지 않는다
KEEP_S = {'그림 준비 중', '처음 한 번만 그림을 내려받습니다. 다음부터는 바로 열립니다.',
          '모바일 데이터를 쓰고 있다면 와이파이에서 받는 것이 좋아요.', '나중에 — 그림 없이 먼저 열기'}
KEEP_T = {'그림 {0}장 · 약 {1}MB', '그림 {0}장을 받지 못했어요. 인터넷 연결을 확인해 주세요.'}


def main():
    src = json.loads((ROOT / 'data/i18n/ui_src.json').read_text(encoding='utf-8'))
    S, T = set(src['s']) | KEEP_S, set(src['t']) | KEEP_T
    out_dir = ROOT / 'assets/data/i18n'
    out_dir.mkdir(parents=True, exist_ok=True)
    for p in sorted(glob.glob(str(ROOT / 'data/i18n/tr/*.json'))):
        code = Path(p).stem
        d = json.loads(Path(p).read_text(encoding='utf-8'))
        s = {k: v for k, v in d.get('s', {}).items() if k in S and v and not HAN.search(v) and v != k}
        t, bad = [], 0
        for k, v in d.get('t', {}).items():
            if k not in T or not v: continue
            if sorted(PH.findall(k)) != sorted(PH.findall(v)) or HAN.search(v):
                bad += 1; continue
            t.append([k, v])
        t.sort(key=lambda x: -len(PH.sub('', x[0])))
        # 이름이 든 문장 틀(뜻풀이)도 뒤에 싣는다 — 깔린 앱(빌드 38 까지)은 틀을 화면 문구 → 영어 뜻풀이 → 고른 언어 뜻풀이 차례로 맞춰
        # 영어가 이긴다(12-26). 화면 문구 묶음에 있으면 영어보다 먼저 맞는다. 뜻풀이 번역이 바뀌면 이 도구도 다시 돌릴 것.
        cd = ROOT / 'data/i18n/content_tr' / code
        n_ui = len(t)
        if code != 'en' and cd.is_dir():
            have = {k for k, _ in t}
            t += [e for e in pack(cd, set(src['s']))[0]['t'] if e[0] not in have]
        han = sum(1 for k, v in d.get('s', {}).items() if k in S and v and HAN.search(v))
        (out_dir / f'{code}.json').write_text(json.dumps({'s': s, 't': t}, ensure_ascii=False, separators=(',', ':')) + '\n', encoding='utf-8')
        print(f'{code}: 문장 {len(s)}/{len(S)} · 틀 {n_ui}/{len(T)} + 이름 틀 {len(t) - n_ui} · 뺀 틀 {bad} · 한글 남아 뺀 문장 {han}')


if __name__ == '__main__':
    main()
