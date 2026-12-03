#!/usr/bin/env python3
"""확정한 새 회화(data/new_dialogues/final/L<n>/<id>.txt) → 앱 편 파일(assets/data/dialogues/R<n>/<주제>/<id>.json).
  python3 tools/new_dialogue_to_app.py
편 id·줄 번호는 확정본 그대로(음성 열쇠가 된다 — 한 번 넣은 뒤에는 줄을 더하거나 빼지 않는다). 독음은 tools/rd_ru.py.
새 편은 무료 편이 아니다(free 없음). 넣은 뒤: build_episode_words_ru.py → script_publish.py(검사는 new_dialogue_check.py — check_dialogues.py 는 옛 편 규격용). 주제는 R1~R3 에 이미 있는 네 묶음에만 넣는다(주제마다 첫 편 무료 규칙)."""
import glob, json, re, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from rd_ru import to_rd

ISLAND = {'친구': 'friends', '인사·만남': 'friends', '연애·남녀 관계': 'love', '쇼핑·맛집': 'life', '취미·흥미': 'culture', '학교·직장': 'life'}
KIND = {'L1': 'short', 'L2': 'chat', 'L3': 'long'}


def conv(p):
    head, turns = {}, []
    for ln in p.read_text(encoding='utf-8').splitlines():
        ln = ln.strip()
        if ln.startswith('==='):
            head['id'] = ln[3:].strip()
        elif re.match(r'^[A-D]\s*\|', ln):
            c = [x.strip() for x in ln.split('|')]
            t = {'num': len(turns) + 1, 'speaker': c[0], 'es': c[1], 'ko': c[2], 'note': c[3], 'tags': [], 'emotion': 'neutral', 'new': [], 'rd': to_rd(c[1])}
            for x in c[4:]:
                if x.startswith('emotion='):
                    t['emotion'] = x[8:]
                elif x.startswith('f='):
                    ru, _, ko = x[2:].partition(' / ')
                    t['es_f'], t['ko_f'], t['rd_f'] = ru.strip(), (ko.strip() or c[2]), to_rd(ru.strip())
            turns.append(t)
        elif ':' in ln and not turns:
            k, v = ln.split(':', 1); head[k.strip()] = v.strip()
    lv = head['level']; island = ISLAND[head['topic'].split('(')[0].strip()]
    j = {'id': head['id'], 'region': 'R' + lv[1], 'island': island, 'kind': KIND[lv], 'title': head['title'], 'emoji': head['emoji'],
         'register': head.get('register', 'ty'), 'where': head.get('where', ''), 'scene': head.get('scene', ''), 'purpose': [], 'domain': [island],
         'speakers': {'A': '{name}', 'B': head['b']}, 'twist': 0, 'twist_type': '',
         'expressions': [x.strip() for x in head['expressions'].split(';') if x.strip()], 'flags': [], 'written_by': head.get('written_by', '?'), 'turns': turns}
    out = ROOT / f"assets/data/dialogues/{j['region']}/{island}/{j['id']}.json"
    out.parent.mkdir(parents=True, exist_ok=True)
    s = json.dumps({k: v for k, v in j.items() if k != 'turns'}, ensure_ascii=False)[:-1] + ', "turns": [\n' + ',\n'.join(' ' + json.dumps(t, ensure_ascii=False) for t in turns) + '\n]}\n'
    json.loads(s); out.write_text(s, encoding='utf-8')
    return j['region'], island, len(turns)


if __name__ == '__main__':
    from collections import Counter
    c = Counter(); n = 0
    for p in sorted(glob.glob(str(ROOT / 'data/new_dialogues/final/L*/n*.txt'))):
        r, i, k = conv(Path(p)); c[(r, i)] += 1; n += k
    print(sum(c.values()), '편', n, '줄', dict(sorted(c.items())))
