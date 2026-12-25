#!/usr/bin/env python3
"""앱에 넣는 절벽구간 자료(베트남어 tools/freq/build_cliff_app_vi.py 와 같은 꼴, 2026-12-03 사용자 확정 구간).
서버 원고(script_publish 의 cliff 폴더)로도 나가므로 새 빌드 없이 고칠 수 있다.
  python3 tools/cliff_json_ru.py [원형 표 merged.json]   (기본 ~/talkverse/ru/_review_refs/cliff/merged.json — 저장소 밖, 올리지 않음)
  → assets/data/cliff/words_ru.json   {words:[{rank,word,reading,ko,x?}]}  x = 가르치지 않는 까닭(학습범위 밖)
  → assets/data/cliff/levels_ru.json  소개 화면·절벽 단어 화면이 읽는다(L0~L4 — L0A·L0B 나눔은 12-03 사용자 지시로 없앰, sub 없음)
  → assets/data/cliff/curve_ru.json   소개 화면 그래프 [순위, 누적 %]
구간 계산은 tools/progress_ru.py 와 같다: 이름·사전 밖·감탄사를 뺀 원형 상위 2,500 = 100%,
L0 = 60%(계산 때만 55% 자리 63위도 확인), L1 = 나머지의 55%, L2·L3·L4 = 남은 것의 60·70·80%. 확정 값 86·460·1,195·1,423·1,706(12-03 이름 25개를 더 뺀 뒤).
강세·뜻 보충: tools/data/lemma_stress_ru.json({원형: 강세 표시 형}) · tools/data/lemma_ko_ru.json({원형: 뜻}) — 앱 문장에서 못 찾은 것만 쓴다."""
import csv, glob, json, re, sys, unicodedata
from collections import Counter
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import rd_ru

ROOT = Path(__file__).resolve().parents[1]
REFS = ROOT.parent / '_review_refs' / 'cliff'
OUT = ROOT / 'assets/data/cliff'
POP = 2500
CONFIRMED = [63, 86, 460, 1195, 1423, 1706]   # 사용자 확정(12-02·12-03, 12-03 사람 이름 25개를 더 빼고 다시 셈) — 계산이 이것과 다르면 멈춘다
OUT_OF_RANGE = '학습범위 밖'
norm = lambda s: s.replace('ё', 'е')
n0 = lambda n: f'{n:,}'
WORD = re.compile(r'[А-Яа-яЁё́]+(?:-[А-Яа-яЁё́]+)*')


def ends(f, start, targets):   # progress_ru.ends 와 같다
    base, s, out, ti = sum(f[start:]), 0, [], 0
    for i in range(start, len(f)):
        s += f[i]
        while ti < len(targets) and s / base * 100 >= targets[ti]:
            out.append(i); ti += 1
    return out


def ranked(merged):
    """(full 원형 목록 — 감탄사 뺀 것, 빈도) — progress_ru.main 과 같은 규칙."""
    M = json.load(open(merged, encoding='utf-8'))
    pc = {}
    for x in csv.DictReader(open(Path(merged).with_name('top5000_lemma.csv'), encoding='utf-8-sig')):
        k = norm(x['lemma']); pc.setdefault(k, {}); pc[k][x['pos']] = pc[k].get(x['pos'], 0) + int(x['count'])
    intj = {k for k in M['order'] if k in pc and max(pc[k], key=pc[k].get) == 'INTJ'}
    full = [k for k in M['order'] if k not in intj]
    return full, [M['cnt'][k] for k in full]


def stressed_forms():
    """앱 원고(회화·L0 문장·주제 단어)에 강세 표시로 나온 낱말 → 가장 많이 쓴 강세 꼴. 키 = 강세·ё 를 뺀 소문자."""
    seen = {}
    def add(text):
        t = unicodedata.normalize('NFC', re.sub(r'\{[a-z_]+\}', ' ', text or ''))   # NFC — ё·й 를 한 글자로(강세 ◌́ 는 따로 남는다)
        for w in WORD.findall(t):
            w = w.lower()
            if rd_ru.ACC in w or 'ё' in w:
                seen.setdefault(norm(w.replace(rd_ru.ACC, '')), Counter())[w] += 1
    for fn in glob.glob(str(ROOT / 'assets/data/dialogues/R*/*/*.json')):
        for t in json.load(open(fn, encoding='utf-8')).get('turns', []):
            add(t.get('es')); add(t.get('es_f'))
    for st in json.load(open(ROOT / 'assets/data/sentences/l0_sentences_ru.json', encoding='utf-8'))['sets']:
        for s in st['sentences']:
            add(s.get('ru')); add(s.get('ru_f'))
    for th in json.load(open(ROOT / 'assets/data/vocab/travel_words.json', encoding='utf-8'))['themes']:
        for sec in th['sections']:
            for w in sec['words']:
                add(w.get('tx'))
    return {k: c.most_common(1)[0][0] for k, c in seen.items()}


def reading(lemma, stressed, spell):
    """(보일 철자, 한글 독음). 철자 = 빈도표에 적힌 꼴(ё 포함), 없으면 원형. ё 는 한 음절 낱말(чем·чём, все·всё)에서
    뜻이 갈리므로 빈도표 철자가 없으면 여러 음절 낱말만 강세 꼴에서 되살린다.
    독음 = 강세 꼴이 있거나, 모음이 하나뿐이거나, 소리대로 다시 쓰는 낱말일 때만. 아니면 빈 글자."""
    vowels = sum(c in rd_ru.VOW for c in lemma)
    s = stressed.get(lemma)
    word = spell.get(lemma) or (s.replace(rd_ru.ACC, '') if s and vowels > 1 else lemma)
    if s and s.replace(rd_ru.ACC, '') == word and word not in rd_ru.CLITIC:   # не́ 처럼 강세가 옮겨 붙은 꼴이 아니라 낱말 그대로
        return word, rd_ru.word_rd(s)
    if word in rd_ru.RESPELL or word in rd_ru.CLITIC or vowels == 1 or 'ё' in word:
        return word, rd_ru.word_rd(word)
    return word, ''


def fixed(words):
    """tools/data/word_fix_ru.json 을 덮어쓴다 — 철자·뜻·강세를 고치고, 뺄 낱말은 줄만 지운다(순위 번호는 그대로)."""
    fx = json.load(open(ROOT / 'tools/data/word_fix_ru.json', encoding='utf-8'))
    drop = {k for ks in fx['drop'].values() for k in ks}
    known = {norm(w['word']) for w in words}
    miss = [k for k in [*fx['rename'], *drop, *fx['ko'], *fx['stress']] if k not in known]
    if miss:
        sys.exit(f'word_fix_ru.json 의 원형이 표에 없습니다: {miss}')
    new = {norm(v[0]) for v in fx['rename'].values()}
    out = []
    for w in words:
        k = norm(w['word'])
        if k in fx['rename']:
            word, s, ko = fx['rename'][k]
            w.update(word=word, stressed=s, ko=ko, reading=rd_ru.word_rd(s or word))
        elif k in drop or k in new:   # new — 바로잡은 낱말이 뒤 순위에 또 있으면 하나만 둔다
            continue
        if k in fx['ko']:
            w['ko'] = fx['ko'][k]
        if k in fx['stress']:
            w['stressed'] = fx['stress'][k]; w['reading'] = rd_ru.word_rd(w['stressed'])
        out.append(w)
    return out


LEVELS = [   # 뜻·형식 = 사용자 확정 문구(베트남어·진행률 페이지와 같음), 특징·보기 = 러시아어 구간 낱말
    ('L0', '화자들이 가장 많이 쓰는 문장', '자주 쓰는 문장',
     '말의 뼈대입니다. 대명사·전치사·접속사와 быть · мочь · знать · хотеть 같은 뼈대 동사, 보고 이해하고 생각하는 동사입니다.',
     'я · не · что · это · быть · знать · хотеть · понимать'),
    ('L1', '챗으로 갈 수 있는 교두보', '짧은 채팅(8줄)',
     '기본 동사와 명사입니다. 매일 하는 동작, 가족·시간·수, 기분을 말합니다.',
     'делать · жить · любить · дом · время · друг · сегодня'),
    ('L2', '친구를 만들 수 있는 교두보', '긴 채팅·대화(8~12줄)',
     '생활 낱말입니다. 몸 상태·감정·사람 사이, 집 안팎과 거리, 먹을거리를 말합니다.',
     'чувствовать · помощь · чай · улица · неделя · ошибка'),
    ('L3', '일상 회화 가능', '장면 회화(12~16줄)',
     '장면 낱말입니다. 나이·몸·집 안처럼 장면마다 다른 낱말과 생각을 잇는 말입니다.',
     'кухня · возраст · взрослый · интерес · огромный'),
    ('L4', '원하는 분야의 이야기 가능', '다섯 주제로 나눈 회화',
     '분야 낱말입니다. 여행·일·음식 같은 분야에 들어가야 쓰는 말입니다.',
     'концерт · радио · студент · весело · длинный'),
]


def main(merged=str(REFS / 'merged.json')):
    full, F = ranked(merged)
    f = F[:POP]; tot = sum(f)
    a, b = ends(f, 0, [55, 60]); (l1,) = ends(f, b, [55]); l2, l3, l4 = ends(f, l1, [60, 70, 80])
    E = [a, b, l1, l2, l3, l4]
    if E != CONFIRMED:
        sys.exit(f'구간이 확정 값과 다릅니다: {E} ≠ {CONFIRMED}')
    ko, spell = {}, {}
    for x in csv.DictReader(open(ROOT / 'assets/data/freq/lang_es_top.csv', encoding='utf-8-sig')):
        ko.setdefault(norm(x['word']), x['ko'].strip()); spell.setdefault(norm(x['word']), x['word'].strip())
    st = stressed_forms()
    words = []
    for k, v in json.load(open(ROOT / 'tools/data/lemma_ko_ru.json', encoding='utf-8')).items() if (ROOT / 'tools/data/lemma_ko_ru.json').exists() else []:
        if not ko.get(norm(k)):
            ko[norm(k)] = v
    extra = json.load(open(ROOT / 'tools/data/lemma_stress_ru.json', encoding='utf-8')) if (ROOT / 'tools/data/lemma_stress_ru.json').exists() else {}
    for k, v in extra.items():
        st.setdefault(norm(k), v)
    for i, k in enumerate(full[:POP]):   # 12-03 사용자: 학습범위 밖은 2,500위까지만
        word, rd = reading(k, st, spell)
        s = st.get(k) or ''
        if sum(c in rd_ru.VOW for c in s.lower()) < 2 or 'ё' in s:   # 한 음절·ё 낱말은 강세 부호를 달지 않는다
            s = ''
        w = {'rank': i + 1, 'word': word, 'stressed': s if s.replace(rd_ru.ACC, '') == word else '', 'reading': rd, 'ko': ko.get(k, '')}
        if i + 1 > l4:
            w['x'] = OUT_OF_RANGE
        words.append(w)
    words = fixed(words)
    OUT.mkdir(parents=True, exist_ok=True)
    json.dump({'words': words}, open(OUT / 'words_ru.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))

    cum = lambda e: round(sum(f[:e]) / tot * 100, 1)
    bounds = [(1, b), (b + 1, l1), (l1 + 1, l2), (l2 + 1, l3), (l3 + 1, l4)]
    levels = [{'key': key, 'from': s, 'to': e, 'words': e - s + 1, 'learn': e - s + 1, 'cum': cum(e),
               'meaning': m, 'form': fm, 'feature': ft, 'examples': ex} for (key, m, fm, ft, ex), (s, e) in zip(LEVELS, bounds)]
    doc = {
        'lead': f'러시아 사람들이 주고받는 말에서 자주 나오는 낱말은 아주 적습니다. 자주 쓰는 낱말 {n0(POP)}개를 놓고 보면 처음 {b}개가 그 쓰임의 '
                f'{cum(b):.0f}%를 차지하고, {n0(l1)}개면 {cum(l1):.0f}%입니다. 그 뒤로는 낱말을 아무리 더 외워도 들리는 비율이 조금씩만 오릅니다. '
                '이 급한 경사를 「절벽」이라 부르고, 절벽이 꺾이는 자리마다 단계를 나눴습니다.',
        'levels': levels,
        'cap': l4,
        # 주제 다섯 개(사용자 2026-12-02, 전 언어). merge = 편 폴더 → 다섯 주제.
        'domains': {
            'list': [{'key': 'travel', 'label': '여행', 'emoji': '🛵'}, {'key': 'life', 'label': '생활', 'emoji': '🏠'}, {'key': 'love', 'label': '연애', 'emoji': '💗'},
                     {'key': 'friends', 'label': '친구·문화', 'emoji': '☕'}, {'key': 'work', 'label': '일·공부', 'emoji': '💼'}],
            'merge': {'culture': 'friends'},
        },
        'method': [
            '말뭉치: 러시아어 영화·드라마 대사.',
            '단위: 원형(기본형) 하나를 1개로 셉니다. 격·시제로 바뀐 모양은 모두 기본형 하나로 모읍니다.',
            '빈도: 각 낱말의 등장 횟수 ÷ 전체 등장 횟수. 가중치는 없습니다.',
            f'100%: 사람 이름, 사전에 없는 말, 감탄사를 뺀 자주 쓰는 낱말 {n0(POP)}개를 100%로 놓습니다.',
            '끊는 법: L0는 전체의 60%에 닿는 자리. L1은 L0를 뺀 나머지의 55%. '
            'L2·L3·L4는 L0·L1을 뺀 나머지의 60·70·80%에서 끊습니다.',
            f'학습 범위는 {n0(l4)}개까지입니다. 그 뒤 낱말은 {n0(POP)}위까지 지우지 않고 목록에 「{OUT_OF_RANGE}」으로 남겨 둡니다.',
        ],
        'use': [
            '자주 쓰는 문장: L0 낱말을 문장으로 익힙니다.',
            '절벽 단어: L0부터 L4까지 20개씩 한 단원입니다. 「회화 단어 포함」을 누르면 이 앱의 회화에 나오는 말이 뒤에 붙습니다.',
        ],
    }
    json.dump(doc, open(OUT / 'levels_ru.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)

    s, pts = 0, [[0, 0]]
    marks = set(range(10, 201, 10)) | set(range(250, POP + 1, 50)) | set(E)
    for i, x in enumerate(f, 1):
        s += x
        if i in marks:
            pts.append([i, round(s / tot * 100, 1)])
    json.dump({'_meta': f'절벽 곡선: [순위, 누적 비율 %] — 자주 쓰는 낱말 {n0(POP)}개를 100%로(앱 소개 그래프)', 'points': pts},
              open(OUT / 'curve_ru.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    inr = [w for w in words if not w.get('x')]
    print(len(words), '낱말 · 학습범위 밖', len(words) - len(inr), '· 범위 안', len(inr), '· 뜻', sum(bool(w['ko']) for w in inr), '독음', sum(bool(w['reading']) for w in inr),
          [(l['key'], l['from'], l['to'], l['cum']) for l in levels])


if __name__ == '__main__':
    main(*sys.argv[1:2])
