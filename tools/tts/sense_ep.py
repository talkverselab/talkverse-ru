#!/usr/bin/python3
"""언어감각 코스 문장(assets/data/grammar/sense_course.json, 10급 73문장) → 음성용 편 sense_L01~L10(턴 = 그 급의 문장 차례).
  python3 tools/tts/sense_ep.py   → data/tts/episodes/sense_LNN.json + data/tts/plan/sense_LNN.json
- 앱은 DialogueAudio.sentenceLine 으로 편 이름이 sense_ 로 시작하는 줄을 문장 글자(색칠 표시 {낱말|번호} 를 뺀 글)로 찾는다.
- 모든 줄이 학습자 말(A): 남성판·여성판 두 목소리(같은 글). 감정은 전부 neutral. 문장을 고치면 다시 돌린다."""
import glob, json, os, re
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MARK = re.compile(r'\{([^|}]+)\|(\d+)\}')
plain = lambda s: MARK.sub(lambda m: m.group(1), s)
levels = json.load(open(f'{R}/assets/data/grammar/sense_course.json', encoding='utf-8'))['levels']
for d in ('episodes', 'plan'):
    os.makedirs(f'{R}/data/tts/{d}', exist_ok=True)
for p in glob.glob(f'{R}/data/tts/episodes/sense_*.json') + glob.glob(f'{R}/data/tts/plan/sense_*.json'):
    os.remove(p)
total = 0
for i, lv in enumerate(levels, 1):
    ep = f'sense_L{i:02d}'; turns, plan = [], {}
    for le in lv['lessons']:
        for s in le.get('sentences', []):
            n = len(turns) + 1; ru = plain(s['ru'])
            turns.append({'num': n, 'speaker': 'A', 'es': ru, 'rd': '', 'ko': plain(s.get('ko', '')), 'segs': [['neutral', ru]]})
            plan[str(n)] = {'segs': [['neutral', ru]]}
    if not turns:
        continue
    json.dump({'id': ep, 'title': f'언어감각 {lv["id"]}', 'speakers': {'A': '나'}, 'turns': turns},
              open(f'{R}/data/tts/episodes/{ep}.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    json.dump({'ep': ep, 'cast': {}, 'turns': plan}, open(f'{R}/data/tts/plan/{ep}.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    total += len(turns); print(ep, len(turns), '줄')
print('합계', total)
