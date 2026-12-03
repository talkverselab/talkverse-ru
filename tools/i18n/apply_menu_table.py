#!/usr/bin/env python3
"""공용 화면 문구 번역표(저장소 밖 ~/talkverse/_shared/menu, uk 관리) → data/i18n/tr/<코드>.json.

  python3 tools/i18n/apply_menu_table.py

원문이 같으면 표의 번역으로 바꾼다(shared 먼저, app/ru 가 우선). 값이 "" 인 것(일부러 비움)과 표에 없는 문구는 지금 번역 그대로 둔다.
앞 공백이 있던 단위 말은 공백을 지킨다. HOLD 와 러시아어가 빠진 표 값은 지금 번역을 둔다.
자리표가 원문과 다르거나 한글이 남은 표 값은 쓰지 않고 알린다. 다음 = pack_ui.py → script_publish.py --publish.
"""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MENU = ROOT.parents[1] / '_shared/menu'
HAN = re.compile('[가-힣]')
PH = re.compile(r'\{\d+\}')
CYR = re.compile('[А-Яа-яЁё]')
# 이 앱 문맥과 뜻이 달라 uk 에 알린 키 — 표가 고쳐질 때까지 지금 번역을 둔다(동화=소리의 동화, 목=목구멍, 대상어=배우는 말)
HOLD = {'동화', '목', '대상어'}


def main():
    src = json.loads((ROOT / 'data/i18n/ui_src.json').read_text(encoding='utf-8'))
    for p in sorted((ROOT / 'data/i18n/tr').glob('*.json')):
        code = p.stem
        table = {}
        for q in (MENU / f'shared/{code}.json', MENU / f'app/ru/{code}.json'):
            table.update(json.loads(q.read_text(encoding='utf-8')))
        tr = json.loads(p.read_text(encoding='utf-8'))
        hit = changed = empty = missing = held = 0
        bad = []
        for part in ('s', 't'):
            for k in src[part]:
                if k in HOLD:
                    held += 1; continue
                if k not in table:
                    missing += 1; continue
                v = table[k]
                if not v:
                    empty += 1; continue
                if HAN.search(v) or sorted(PH.findall(k)) != sorted(PH.findall(v)):
                    bad.append((k, v)); continue
                old = tr[part].get(k, '')
                if CYR.search(k) and CYR.search(old) and not CYR.search(v):
                    held += 1; continue  # 표 값에서 원문의 러시아어가 빠졌다 — 지금 번역을 둔다(uk 에 알림)
                if old.startswith(' ') and not v.startswith(' '):
                    v = ' ' + v  # 수 뒤에 붙는 단위 말의 앞 공백
                hit += 1
                if old != v:
                    tr[part][k] = v; changed += 1
            tr[part] = dict(sorted(tr[part].items()))
        p.write_text(json.dumps(tr, ensure_ascii=False, indent=0) + '\n', encoding='utf-8')
        print(f'{code}: 표 적용 {hit} (바뀜 {changed}) · 빈 값 {empty} · 표에 없음 {missing} · 보류 {held} · 못 씀 {len(bad)}')
        for k, v in bad:
            print('   못 씀', repr(k), '→', repr(v))


if __name__ == '__main__':
    main()
