#!/usr/bin/env python3
"""새 회화 초안 → 줄마다 바꿔 말한 문장 2개(사용자 12-03 「패러프레이징 요청해서 받아서 검토하고 일단 저장」).
  PARA_URL=<chat 주소> PARA_MODEL=<모델> python3 tools/paraphrase_run.py [--wait N]
data/new_dialogues/L*/<id>.txt 중 data/new_dialogues/para/<id>.json 이 없는 편을 **한 번에 한 편씩** 보낸다(서버를 여러 세션이 줄 서서 쓰므로 동시 요청 금지).
한 편 제한 30분, 실패하면 5분 뒤 다시(세 번까지). --wait N = 새 편이 N 편이 될 때까지 기다리며 돈다.
결과: {"id", "lines": [{"n", "speaker", "ru", "ko", "para": [변형1, 변형2]}]} — 검토 전 원본 답. 검토는 Claude 가 따로 하고 review 칸에 적는다.
주소·모델 이름은 저장소에 적지 않는다(인계 문서에 있음)."""
import glob, json, os, re, sys, time, urllib.request
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
D = ROOT / 'data/new_dialogues'; OUT = D / 'para'
URL, MODEL = os.environ['PARA_URL'], os.environ['PARA_MODEL']
ACC = '́'
log = lambda *a: print(time.strftime('%H:%M:%S'), *a, flush=True)
LEVEL = {'L1': 'очень простой (уровень A1: короткие частые слова, одно предложение)', 'L2': 'простой (A2: частые слова, коротко)', 'L3': 'средний (B1: обычная разговорная речь)'}


def parse(p):
    head, rows = {}, []
    for ln in p.read_text(encoding='utf-8').splitlines():
        ln = ln.strip()
        if ln.startswith('==='):
            head['id'] = ln[3:].strip()
        elif re.match(r'^[A-D]\s*\|', ln):
            c = [x.strip() for x in ln.split('|')]
            rows.append({'n': len(rows) + 1, 'speaker': c[0], 'ru': c[1], 'ko': c[2] if len(c) > 2 else ''})
        elif ':' in ln and not rows:
            k, v = ln.split(':', 1); head[k.strip()] = v.strip()
    return head, rows


def ask(head, rows):
    reg = 'на «ты» (никакого «вы»)' if head.get('register', 'ty') == 'ty' else 'в той же форме обращения (ты или вы), что и в оригинале'
    lines = '\n'.join(f"{r['n']}. {r['speaker']}: {r['ru'].replace(ACC, '')}" for r in rows)
    sys_p = ('Ты носитель русского языка и редактор учебных диалогов. Для каждой реплики дай ДВА других способа сказать то же самое, '
             'как сказал бы живой человек в этой ситуации. Смысл, тон и эмоция те же. Обращение ' + reg + '. Уровень языка: ' + LEVEL.get(head.get('level'), LEVEL['L2']) +
             ' — не сложнее оригинала. Только кириллица, без ударений, без транслитерации и пояснений. «{name}» оставляй как есть. '
             'Ответ — только JSON вида {"1": ["вариант 1", "вариант 2"], "2": [...], ...} для всех реплик.')
    body = {'model': MODEL, 'stream': False, 'think': False, 'options': {'temperature': 0.7, 'num_ctx': 4096},
            'messages': [{'role': 'system', 'content': sys_p}, {'role': 'user', 'content': f"Ситуация: {head.get('scene', '')}\n\n{lines}"}]}
    req = urllib.request.Request(URL, data=json.dumps(body).encode(), headers={'Content-Type': 'application/json'})
    txt = json.load(urllib.request.urlopen(req, timeout=1800))['message']['content']
    m = re.search(r'\{.*\}', txt, re.S)
    J = json.loads(m.group(0))
    return {int(k): v for k, v in J.items()}


def todo():
    """아직 안 보낸 편 — 작성 중일 수 있는 편(15분 안에 고친 파일)은 다음 차례로 미룬다."""
    return [p for p in sorted(glob.glob(str(D / 'L*/*.txt'))) if not (OUT / f'{Path(p).stem}.json').exists() and time.time() - os.path.getmtime(p) > 900]


def main():
    want = int(sys.argv[sys.argv.index('--wait') + 1]) if '--wait' in sys.argv else 0
    OUT.mkdir(exist_ok=True); done = 0
    while True:
        ps = todo()
        if not ps:
            if len(glob.glob(str(OUT / '*.json'))) >= want:
                break
            time.sleep(120); continue
        p = Path(ps[0]); head, rows = parse(p)
        for t in range(3):
            try:
                t0 = time.time(); J = ask(head, rows)
                for r in rows:
                    r['para'] = [x for x in J.get(r['n'], []) if isinstance(x, str)][:2]
                json.dump({'id': head.get('id', p.stem), 'level': head.get('level'), 'lines': rows}, open(OUT / f'{p.stem}.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
                done += 1; log(p.stem, len(rows), '줄', f'{time.time() - t0:.0f}초', '빈 줄', sum(len(r['para']) < 2 for r in rows)); break
            except Exception as e:
                log('실패', p.stem, t + 1, str(e)[:200]); time.sleep(300)
        else:
            log('건너뜀', p.stem); json.dump({'id': p.stem, 'failed': True, 'lines': []}, open(OUT / f'{p.stem}.json', 'w', encoding='utf-8'))
    log('끝', done)


if __name__ == '__main__':
    main()
