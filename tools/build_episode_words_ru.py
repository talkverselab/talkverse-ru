#!/usr/bin/env python3
"""회화 편마다 나오는 절벽 낱말(원형)과 낱말꼴 → 원형 표를 만든다(VI_STANDARD 2-4·2-6, 베트남어앱 방식).
  ../.venv_ru/bin/python tools/build_episode_words_ru.py      (pymorphy3 필요 — 굴절한 꼴을 원형으로 찾는다)

쓰는 파일(서버 원고로도 올라간다 — tools/script_publish.py 의 cliff 폴더):
  assets/data/cliff/episode_words_ru.json
    episodes  편 id → 그 편에 나오는 절벽 낱말 원형(나오는 차례, 겹침 없이, 남자판·여자판 줄 모두).
              앱의 「새 단어」는 여기서 그 편 단계 앞까지의 낱말을 빼고 보여 준다(lib/widgets/episode_word_intro.dart).
    forms     회화에 나온 낱말꼴(강세 뗀 소문자) → 절벽 낱말 원형. 「누적 단어 포함」이 줄을 그을 때 쓴다.
              원형과 꼴이 같은 것은 적지 않는다(앱이 원형을 바로 찾는다). 빈 값 = 줄을 긋지 않는다.
    lines     문장(강세 표시 그대로) → {꼴: 원형} — 그 문장에서만 forms 대신 쓴다. 고침은 tools/data/chip_fix_ru.json 에 적는다.

학습범위 밖(x)·뜻 없는 낱말은 넣지 않는다. 편 파일은 건드리지 않는다. 편을 고치거나 더하면 다시 돌린다."""
import glob, json, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / 'assets/data'
ACC = '́'
TOK = re.compile(r'[а-яё]+')


def toks(s):
    return TOK.findall(s.replace(ACC, '').lower())


def main():
    import pymorphy3
    morph = pymorphy3.MorphAnalyzer()
    cliff = json.load(open(DATA / 'cliff/words_ru.json', encoding='utf-8'))['words']
    norm = lambda w: w.replace('ё', 'е')
    lemma = {norm(w['word']): w['word'] for w in cliff if not w.get('x') and w.get('ko')}

    # 철자를 바로잡은 낱말(деньга → деньги …)은 원형 분석이 옛 원형을 내놓으므로 새 낱말로 잇는다
    fix = json.load(open(ROOT / 'tools/data/word_fix_ru.json', encoding='utf-8'))['rename']
    for k, v in fix.items():
        if norm(v[0]) in lemma:
            lemma.setdefault(k, v[0])

    # 사람이 바로잡은 것(엉뚱한 낱말에 이어진 꼴) — 꼴 전체의 기본값과 문장마다 다른 것
    chip = json.load(open(ROOT / 'tools/data/chip_fix_ru.json', encoding='utf-8'))
    for v in [*chip['forms'].values(), *(x[2] for x in chip['lines'])]:
        assert not v or norm(v) in lemma, f'단어표에 없는 원형 {v}'
    rules = [(f, re.compile(rx), v) for f, rx, v in chip['lines']]
    used, lines = set(), {}

    forms = {t: (lemma[norm(v)] if v else '') for t, v in chip['forms'].items()}

    def line_fix(text):
        """이 문장에서만 다르게 잇는 꼴 → 원형."""
        low = text.replace(ACC, '').lower()
        out = {}
        for i, (f, rx, v) in enumerate(rules):
            if f in toks(text) and rx.search(low):
                used.add(i)
                out[f] = lemma[norm(v)] if v else ''
        if out:
            lines[text] = out
        return out

    def lemma_of(t):
        if t in forms:
            return forms[t]
        hit = lemma.get(norm(t))
        if hit is None:
            for p in morph.parse(t):
                hit = lemma.get(norm(p.normal_form))
                if hit:
                    break
        forms[t] = hit
        return hit

    episodes = {}
    for f in sorted(glob.glob(str(DATA / 'dialogues/R[0-5]/*/*.json'))):
        d = json.load(open(f, encoding='utf-8'))
        seen, out = set(), []
        for t in d.get('turns', []):
            for text in (t.get('es') or '', t.get('es_f') or ''):
                own = line_fix(text)
                for tok in toks(text):
                    w = own[tok] if tok in own else lemma_of(tok)
                    if w and w not in seen:
                        seen.add(w)
                        out.append(w)
        episodes[d['id']] = out
    assert len(used) == len(rules), f'맞는 문장이 없는 줄 {[rules[i][:2] for i in range(len(rules)) if i not in used]}'
    # 빈 값 = 칩을 달지 않는다. 꼴이 다른 원형의 낱말과 같으면(вера 이름) 빈 값을 적어야 앱이 원형으로 찾지 않는다
    form_map = {k: v for k, v in sorted(forms.items()) if (v and k != v) or (v == '' and k in chip['forms'])}
    meta = ('회화 편마다 나오는 절벽 낱말 원형(나오는 차례)과 낱말꼴 → 원형 표. tools/build_episode_words_ru.py 가 만든다. '
            '「새 단어」는 편 단계 앞까지의 낱말을 빼고 보여 주고, 「누적 단어 포함」은 앞 단계 낱말에 줄을 긋는다. lines = 그 문장에서만 다르게 잇는 꼴(빈 값 = 줄 없음).')
    json.dump({'_meta': meta, 'episodes': episodes, 'forms': form_map, 'lines': lines},
              open(DATA / 'cliff/episode_words_ru.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    n = [len(v) for v in episodes.values()]
    print('편', len(episodes), '· 편당 낱말', min(n), '~', max(n), '평균', round(sum(n) / len(n), 1), '· 낱말꼴', len(form_map))


if __name__ == '__main__':
    sys.exit(main())
