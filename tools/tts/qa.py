#!/usr/bin/env python3
"""생성된 문장 조각을 받아쓰기로 검사하고, 나쁜 조각의 재생성 작업을 만든다(mlx-whisper 필요).
  python qa.py <wav폴더> <편id>... [--jobs <moss_jobs.json>]   결과는 <wav폴더>/qa.json 에 쌓인다(조각 → sim·dur·tries·ok)
소문자로 바꾸고 ё→е, 공백·문장부호를 빼서 견준다. 나쁨 = 비슷함 0.72 미만 또는 길이가 글자 수에 견줘 지나치게 길거나 짧음.
재생성본은 PC 의 out/retake/<편>/<조각>.t<N>.wav — 받아 온 뒤 다시 돌리면 가장 잘 나온 판을 본 파일로 고른다. 세 번 해도 나쁘면 가장 나은 판을 쓰고 qa.json 에 ok=false 로 남긴다."""
import collections, difflib, glob, json, os, re, shutil, subprocess, sys
import mlx_whisper
import ttslib as L
M = 'mlx-community/whisper-large-v3-turbo'
TRIES = int(os.environ.get('TTS_TRIES', 3))   # 재생성 횟수(L0 는 2)
words = lambda s: [x for x in (re.sub(r'[\W_]+', '', w.lower().replace('ё', 'е'), flags=re.U) for w in s.split()) if x]
norm = lambda s: re.sub(r'[\W_]+', '', s.lower().replace('ё', 'е'), flags=re.U)


def dur(f):
    return float(subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', f], capture_output=True, text=True).stdout or 0)


def peak(f):
    o = subprocess.run(['ffmpeg', '-hide_banner', '-i', f, '-af', 'volumedetect', '-f', 'null', '-'], capture_output=True, text=True).stderr
    m = re.search(r'max_volume: (-?[\d.]+) dB', o)
    return float(m.group(1)) if m else -99.0


def score(f, text):
    """→ (비슷함, 길이, 군말). 군말 = 대본에 없는 낱말이 더 붙었거나 지나치게 긺 — 끝내 불합격이면 pack.py 가 그 줄을 빼고 기기 TTS 로 읽힌다."""
    w = norm(text); d = dur(f)
    if d <= 0 or peak(f) < -30:            # 거의 무음으로 나온 조각(생성 실패)
        return 0.0, d, False
    if d > 1.8 + 0.16 * len(w):           # 글자 수 기준으로 지나치게 길면 군말이 붙은 것으로 본다
        return 0.0, d, True
    if d < 0.02 * len(w):
        return 0.0, d, False
    if len(w) <= 3:                       # 아주 짧은 글은 받아쓰기를 믿을 수 없다 — 길이만 본다
        return (1.0 if d <= 2.0 else 0.0), d, d > 2.0
    raw = mlx_whisper.transcribe(f, path_or_hf_repo=M, language='ru', condition_on_previous_text=False)['text']
    a, b = words(text), words(raw)
    extra = len(b) > len(a) and bool(collections.Counter(b) - collections.Counter(a))
    return difflib.SequenceMatcher(None, w, norm(raw)).ratio(), d, extra


def main():
    a = sys.argv[1:]; jobs_out = None
    if '--jobs' in a:
        i = a.index('--jobs'); jobs_out = a[i + 1]; a = a[:i] + a[i + 2:]
    wav, eps = a[0], a[1:]
    qf = f'{wav}/qa.json'; Q = json.load(open(qf, encoding='utf-8')) if os.path.exists(qf) else {}
    jobs = []; bad = 0
    for ep in eps:
        for name, voice, emo, text in L.seg_files(ep):
            k = f'{ep}/{name}'; f = f'{wav}/{k}'; q = Q.setdefault(k, {'tries': 0})
            if not os.path.exists(f):
                q.update(sim=0.0, ok=False); bad += 1; continue
            sig = f'{os.path.getsize(f)}:{os.stat(f).st_mtime_ns}'  # 파일 이름이 아니라 내용 기준(같은 이름으로 다시 만든 조각에 옛 점수가 남던 버그, ko c6433c4 · 2026-11-23)
            if 'sim' not in q or q.get('sig') != sig or q.get('text') != text:
                q['sim'], q['dur'], q['extra'] = score(f, text)
                q['sig'], q['text'] = sig, text
            for c in sorted(glob.glob(f'{wav}/retake/{k[:-4]}.t*.wav')):          # 받아 온 재생성본 중 더 나은 것을 본 파일로
                s, d, x = score(c, text)
                if s > q['sim']:
                    shutil.copy(c, f); q['sim'], q['dur'], q['extra'] = s, d, x
                    q['sig'] = f'{os.path.getsize(f)}:{os.stat(f).st_mtime_ns}'
                os.remove(c)
            q['ok'] = q['sim'] >= 0.72
            if not q['ok']:
                bad += 1
                if q['tries'] < TRIES:
                    q['tries'] += 1
                    jobs.append({'out': f"{L.LANG}/retake/{k[:-4]}.t{q['tries']}.wav", 'text': text, 'language': 'Russian', 'reference': f'out/ref_{L.LANG}/{voice}_{emo}.wav', 'seed': 42 + 97 * q['tries']})
    json.dump(Q, open(qf, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    if jobs_out:
        json.dump(jobs, open(jobs_out, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    print(f'QA 편 {len(eps)} 나쁨 {bad} 재생성 {len(jobs)}')


if __name__ == '__main__':
    main()
