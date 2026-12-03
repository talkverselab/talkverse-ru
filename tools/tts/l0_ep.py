#!/usr/bin/python3
"""L0 「자주 쓰는 문장」(하루 20, sets 10개) → 음성용 편 l0_day01~10(턴 = 그날 문장 차례 1~20). fr tools/tts/l0_ep.py 와 같은 꼴.
  python3 tools/tts/l0_ep.py   → data/tts/episodes/l0_dayNN.json(회화 꼴, ttslib.EP 가 읽음) + data/tts/plan/l0_dayNN.json
- 앱은 DialogueAudio.sentenceLine 으로 편 이름이 l0_ 로 시작하는 줄을 문장 글자(text)로 찾는다 — 턴 번호에 기대지 않음.
- 모든 줄이 학습자 말(A): 남성판 am · 여성판 af. 여성형이 다른 문장(ru_f)은 여성판이 그 글을 읽는다. 감정은 전부 neutral. 문장을 고치면 다시 돌린다."""
import glob, json, os
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sets = json.load(open(f'{R}/assets/data/sentences/l0_sentences_ru.json', encoding='utf-8'))['sets']
for d in ('episodes', 'plan'):
    os.makedirs(f'{R}/data/tts/{d}', exist_ok=True)
for p in glob.glob(f'{R}/data/tts/episodes/l0_day*.json') + glob.glob(f'{R}/data/tts/plan/l0_day*.json'):
    os.remove(p)
total = 0
for day, st in enumerate(sets, 1):
    ep = f'l0_day{day:02d}'; turns, plan = [], {}
    for n, s in enumerate(st['sentences'], 1):
        t = {'num': n, 'speaker': 'A', 'es': s['ru'], 'rd': s.get('rd', ''), 'ko': s['ko'], 'sid': s['id'], 'segs': [['neutral', s['ru']]]}
        plan[str(n)] = {'segs': [['neutral', s['ru']]]}
        if s.get('ru_f'):
            t.update(es_f=s['ru_f'], rd_f=s.get('rd_f', ''), segs_f=[['neutral', s['ru_f']]])
            plan[str(n)].update(segs_f=[['neutral', s['ru_f']]], differs=True)
        turns.append(t)
    json.dump({'id': ep, 'title': f'L0 자주 쓰는 문장 {day}일차', 'speakers': {'A': '나'}, 'turns': turns},
              open(f'{R}/data/tts/episodes/{ep}.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    json.dump({'ep': ep, 'cast': {}, 'turns': plan}, open(f'{R}/data/tts/plan/{ep}.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    total += len(turns); print(ep, len(turns), '줄')
print('합계', total)
