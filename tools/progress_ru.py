#!/usr/bin/env python3
"""「러시아어 절벽구간과 진행률」 페이지 생성(본보기 vi tools/review/progress_vi.py, 차례는 uk 공지 12-03 저녁 ①~⑦).
  ../.venv_ru/bin/python tools/progress_ru.py <원형 표 merged.json> <고를 안 pops.json> <출력 폴더>
원형 표 = 품사별 줄을 원형으로 합치고 이름·사전 밖 말을 뺀 빈도표(order·cnt). 저장소 밖(~/talkverse/ru/_review_refs/cliff/)에 둔다.
pops.json = 확정 전에 견줘 본 안(100%로 놓는 낱말 수 × 끊는 법) — 같은 폴더의 pops.json. 견줘 본 안 표에만 쓴다.
구간 확정(사용자 12-02·12-03) = 이름·사전 밖·감탄사를 뺀 원형 상위 2,500 = 100%, L0 = 60%, L1 = 나머지의 55%, L2·L3·L4 = 남은 것의 60·70·80%
→ L0 1~86 · L1 ~460 · L2 ~1,195 · L3 ~1,423 · L4 ~1,706(12-03 사람 이름 25개를 더 뺀 뒤). L0A·L0B 나눔은 12-03 사용자 지시로 없앰.
계산이 assets/data/cliff/levels_ru.json(tools/cliff_json_ru.py)과 다르면 멈춘다. 낱말 목록은 assets/data/cliff/words_ru.json(2,500위까지, 그 뒤 「학습범위 밖」).
낱말 그림 수 = 앱이 읽는 서버 그림 목록(ArtService.manifestUrl) — 환경 변수 ART_MANIFEST=<받아 둔 json> 이 있으면 그것, 없으면 받아 본다(못 받으면 「확인 못 함」).
공개 페이지: 도구·모델·자료 이름, 서버 주소를 적지 않는다(「바꿔쓰기 모델」「검수 모델」). pymorphy3 필요."""
import csv, glob, json, os, re, sys, time, urllib.request
from collections import Counter
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_dialogues as C, rd_ru
import pymorphy3
ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / 'assets/data'
POP = 2500
NAMES = ['L0', 'L1', 'L2', 'L3', 'L4']
CLS = ['c0', 'c2', 'c3', 'c5', 'c6']
CONFIRMED = [86, 460, 1195, 1423, 1706]   # 사용자 확정 12-03
ART_URL = 'https://auth.talkverse.uk/art/ru/manifest'   # lib/services/art_service.dart 와 같은 목록
EP_LABEL = {'R0': '왕초보', 'R1': 'L1', 'R2': 'L2', 'R3': 'L3', 'R4': 'L4', 'R5': '최상급'}   # lib/core/level_label.dart dialogueLabel
BASE_NAMES = {'аня', 'катя', 'дима', 'миша', 'алекс', 'стелла', 'name'}
GOAL = {1: 40, 2: 30, 3: 40}   # 새로 쓸 회화 목표 편 수(전 언어 기준, 조금 적거나 많아도 됨)
norm = lambda s: s.replace('ё', 'е')
n0 = lambda n: f'{n:,}'
morph = pymorphy3.MorphAnalyzer()


def ends(f, start, targets):
    base, s, out, ti = sum(f[start:]), 0, [], 0
    for i in range(start, len(f)):
        s += f[i]
        while ti < len(targets) and s / base * 100 >= targets[ti]:
            out.append(i); ti += 1
    return out


def lemmas(text, names):
    """(가장 앞 순위 원형) 목록 — 이름은 뺀다."""
    out = []
    for w in C.words(text):
        for q in w.replace(rd_ru.ACC, '').lower().split('-'):
            if not q:
                continue
            L = {norm(a.normal_form) for a in morph.parse(q)}
            if not L & names:
                out.append(L)
    return out


def svg(label, f, start, cuts, colors, xmax, note_fmt):
    """누적 넓이 그래프 — start(0부터)부터 남은 낱말을 100%로. cuts = 끝 순위(전체 순위), colors = 구간 색."""
    W, H, l, r, t, b = 720, 300, 44, 706, 16, 266
    base = sum(f[start:]); X = lambda i: l + (i - start) / (xmax - start) * (r - l); Y = lambda p: b - p / 100 * (b - t)
    cum, s = [0.0], 0
    for i in range(start, xmax):
        s += f[i]; cum.append(s / base * 100)
    o = [f'<svg viewBox="0 0 {W} {H}" role="img" aria-label="{label}">']
    for p in (0, 20, 40, 60, 80, 100):
        o.append(f'<line x1="{l}" x2="{r}" y1="{Y(p):.1f}" y2="{Y(p):.1f}" class="g"/><text x="{l - 6}" y="{Y(p) + 4:.1f}" class="ax" text-anchor="end">{p}%</text>')
    step = max(1, (xmax - start) // 900)
    prev = start
    for k, (cut, col) in enumerate(list(zip(cuts, colors)) + [(xmax, 'c4')]):
        if cut <= prev:
            continue
        idx = list(range(prev, cut, step)) + [cut]
        pts = [f'{X(prev):.1f},{b:.1f}'] + [f'{X(i):.1f},{Y(cum[i - start]):.1f}' for i in idx] + [f'{X(cut):.1f},{b:.1f}']
        o.append(f'<polygon points="{" ".join(pts)}" fill="var(--{col})" opacity=".8"/>')
        if k < len(cuts):
            yy = Y(cum[cut - start]); ty = max(t + 10, yy - 22 - (k % 2) * 12)
            o.append(f'<line x1="{X(cut):.1f}" x2="{X(cut):.1f}" y1="{ty + 4:.1f}" y2="{b:.1f}" class="cut"/><text x="{min(r - 40, max(l + 34, X(cut))):.1f}" y="{ty:.1f}" class="ax" text-anchor="middle">{note_fmt(cut, cum[cut - start])}</text>')
        prev = cut
    idx = list(range(start, xmax, step)) + [xmax]
    o.append(f'<polyline points="{" ".join(f"{X(i):.1f},{Y(cum[i - start]):.1f}" for i in idx)}" fill="none" stroke="var(--fg)" stroke-width="1.6"/>')
    ticks = sorted({start + 1} | {x for x in range(1000, xmax + 1, 1000)})
    for x in ticks:
        o.append(f'<text x="{X(x - 1 if x == start + 1 else x):.1f}" y="288" class="ax" text-anchor="middle">{n0(x)}위</text>')
    return ''.join(o) + '</svg>'


def meter(cls, a, b):
    pct = round(100 * a / b) if b else 0
    return f'<td class="m"><div class="mt"><span class="{cls}" style="width:{min(pct, 100)}%"></span></div><span class="mv">{n0(a)}/{n0(b)} · {pct}%</span></td>'




def pct(a, b):
    return f'{100 * a / b:.0f}%' if b else '—'


def parse_draft(p):
    """새 회화 초안(.txt) → (머리, [(화자, 러시아어, 여성형, src)]) — tools/new_dialogue_check.py 와 같은 형식."""
    head, rows = {}, []
    for ln in open(p, encoding='utf-8').read().splitlines():
        ln = ln.strip()
        if ln.startswith('==='):
            head['id'] = ln[3:].strip()
        elif re.match(r'^[A-D]\s*\|', ln):
            c = [x.strip() for x in ln.split('|')]
            fx = next((x[2:].split(' / ')[0] for x in c[4:] if x.startswith('f=')), '')
            src = next((x[4:] for x in c[4:] if x.startswith('src=')), '')
            rows.append((c[0], c[1], fx, src))
        elif ':' in ln and not rows:
            k, v = ln.split(':', 1); head[k.strip()] = v.strip()
    return head, rows


def draft_lemmas(head, rows):
    names = BASE_NAMES | {norm(re.sub(rd_ru.ACC, '', x)).lower() for x in re.split(r'[,;/ ]+', head.get('b', '') + ' ' + head.get('names', '')) if x}
    return {x for _, ru, fx, _ in rows for L in lemmas(ru.replace('{name}', '') + ' ' + fx.replace('{name}', ''), names) for x in L}


def art_words():
    """앱이 읽는 그림 목록의 낱말(강세 뗌). 못 받으면 None."""
    try:
        if os.environ.get('ART_MANIFEST'):
            j = json.load(open(os.environ['ART_MANIFEST'], encoding='utf-8'))
        else:
            j = json.loads(urllib.request.urlopen(ART_URL, timeout=30).read().decode('utf-8'))
        return {x['word'].replace(rd_ru.ACC, '') for x in j.get('items', []) if x.get('word') and (x.get('key_512') or x.get('key_1024'))}
    except Exception as e:
        print('그림 목록 못 받음', e)
        return None


def main(merged, pops, outdir):
    M = json.load(open(merged, encoding='utf-8'))
    # 감탄사도 뺀다(이탈리아어와 같게) — 원본 표의 품사 중 가장 많이 나온 것이 INTJ 인 원형. спасибо·здравствуйте 는 L0 문장에서 배운다.
    pc = {}
    for x in csv.DictReader(open(Path(merged).with_name('top5000_lemma.csv'), encoding='utf-8-sig')):
        k = norm(x['lemma']); pc.setdefault(k, {}); pc[k][x['pos']] = pc[k].get(x['pos'], 0) + int(x['count'])
    intj = [k for k in M['order'] if k in pc and max(pc[k], key=pc[k].get) == 'INTJ']
    full = [k for k in M['order'] if k not in set(intj)]; F_all = [M['cnt'][k] for k in full]
    order = full[:POP]; f = F_all[:POP]; tot = sum(f); rk = {k: i + 1 for i, k in enumerate(full)}
    (b,) = ends(f, 0, [60]); (l1,) = ends(f, b, [55]); l2, l3, l4 = ends(f, l1, [60, 70, 80])
    E = [b, l1, l2, l3, l4]
    LV = json.load(open(ROOT / 'assets/data/cliff/levels_ru.json', encoding='utf-8'))
    if E != CONFIRMED or [x['to'] for x in LV['levels']] != CONFIRMED:
        sys.exit(f'끝 순위가 확정 값과 다름: 계산 {E} · 앱 {[x["to"] for x in LV["levels"]]} · 확정 {CONFIRMED}')
    WL = json.load(open(ROOT / 'assets/data/cliff/words_ru.json', encoding='utf-8'))['words']
    bad = [w['rank'] for w in WL[:l4] if norm(w['word']) != order[w['rank'] - 1]]
    if bad:
        sys.exit(f'앱 낱말 목록과 순위가 다름: {bad[:10]}')
    # L0 문장
    sents = [s for t in json.load(open(ROOT / 'assets/data/sentences/l0_sentences_ru.json', encoding='utf-8'))['sets'] for s in t['sentences']]
    seen_l0 = {x for s in sents for L in lemmas(s['ru'] + ' ' + s.get('ru_f', ''), set()) for x in L}
    # 앱 회화(옛 분류 — 베트남어와 같은 규칙으로 새 구간에 다시 나눔)
    eps, alltok, ep_dir = [], [], Counter(); ep_turns = Counter()
    for fn in sorted(glob.glob(str(ROOT / 'assets/data/dialogues/R*/*/*.json'))):
        ep = json.load(open(fn, encoding='utf-8')); rdir = Path(fn).parts[-3]
        ep_dir[rdir] += 1; ep_turns[rdir] += len(ep['turns'])
        nm = {re.sub(rd_ru.ACC, '', v).lower() for v in ep['speakers'].values()} | {'аня', 'катя', 'дима', 'миша'}
        toks = []
        for t in ep['turns']:
            for L in lemmas(t['es'] + ' ' + t.get('es_f', ''), nm):
                w = min(L, key=lambda x: rk.get(x, 10 ** 6)); toks.append((w, rk.get(w, 10 ** 6), L))
        lvl = 4
        for lv, ei, need in ((1, 1, 0), (2, 2, 3), (3, 3, 4)):
            e = E[ei]; known = sum(r <= e for _, r, _ in toks) / len(toks)
            out = {w for w, r, _ in toks if r > e}; own = {w for w, r, _ in toks if E[ei - 1] < r <= e}
            if known >= .9 and len(out) <= 4 and len(own) >= need:
                lvl = lv; break
        eps.append((ep['id'], lvl, {x for _, _, L in toks for x in L})); alltok += [r for _, r, _ in toks]
    n_ep = len(eps); n_turn = sum(ep_turns.values()); cnt_lv = {lv: sum(1 for _, x, _ in eps if x == lv) for lv in (1, 2, 3, 4)}
    seen_upto = {0: set(seen_l0)}
    for lv in (1, 2, 3, 4):
        seen_upto[lv] = seen_upto[lv - 1] | {x for _, x_lv, ws in eps if x_lv == lv for x in ws}
    seen_any = seen_upto[4]
    # 새 회화 초안(L1~L3) · 바꿔쓰기 받은 편 · 확정본
    ND = ROOT / 'data/new_dialogues'
    drafts = {lv: sorted(glob.glob(str(ND / f'L{lv}/*.txt'))) for lv in (1, 2, 3)}
    final = {lv: sorted(glob.glob(str(ND / f'final/L{lv}/*.txt'))) for lv in (1, 2, 3)}
    para = sorted(glob.glob(str(ND / 'para/*.json')))
    para_lv = Counter(int(re.match(r'n(\d)_', Path(p).name).group(1)) for p in para if re.match(r'n\d_', Path(p).name))
    d_words, d_turns, src = {}, Counter(), Counter()
    for lv in (1, 2, 3):
        d_words[lv] = set()
        for p in drafts[lv] + final[lv]:
            h, rows = parse_draft(p); d_words[lv] |= draft_lemmas(h, rows)
        d_turns[lv] = sum(len(parse_draft(p)[1]) for p in drafts[lv])
        for p in final[lv]:
            src.update(r[3] or 'base' for r in parse_draft(p)[1])
    n_draft = sum(len(v) for v in drafts.values()); n_final = sum(len(v) for v in final.values())
    d_upto = {0: set()}
    for lv in (1, 2, 3, 4):
        d_upto[lv] = d_upto[lv - 1] | d_words.get(lv, set())
    d_any = d_upto[4]
    lv_words = {i: order[(E[i - 1] if i else 0):E[i]] for i in range(5)}
    known_cum = [round(100 * sum(r <= e for r in alltok) / len(alltok), 1) for e in E]
    rows, prev = [], 0
    for n, e in zip(NAMES, E):
        sh = sum(f[prev:e]) / tot * 100
        rows.append((n, prev + 1, e, e - prev, sh, sum(f[:e]) / tot * 100, sh / (e - prev) * 100)); prev = e
    # 무료 범위·화면 목록
    free = json.load(open(ROOT / 'data/review/free_episodes_ru.json', encoding='utf-8'))
    free_by_dir = {'R' + str(i): len(free.get(k, [])) for i, k in enumerate(['R0', 'L1', 'L2', 'L3', 'L4', 'R5'])}
    cat = json.load(open(ROOT / 'tool/usage_catalog.json', encoding='utf-8'))['pages']
    tier = Counter(p['tier'] for p in cat)
    kind = lambda pg: '회화' if re.match(r'r\d_', pg) else {'l0': '자주 쓰는 문장(L0)', 'sense': '언어감각 익히기', 'grammar': '문법', 'opi': '말하기 시험 연습'}.get(pg.split('/')[0], '기타')
    cat_k = {}
    for p in cat:
        cat_k.setdefault(kind(p['page']), Counter())[p['tier']] += 1
    opi_first = next((p['page'] for p in cat if p['page'].startswith('opi/')), '')
    # 화면 언어
    ui = json.load(open(ROOT / 'data/i18n/ui_src.json', encoding='utf-8')); n_ui = len(ui['s']) + len(ui['t'])
    langs = []
    for fn in sorted(glob.glob(str(ROOT / 'data/i18n/tr/*.json'))):
        t = json.load(open(fn, encoding='utf-8'))
        done = sum(1 for k in ui['s'] if (t['s'].get(k) if isinstance(t['s'], dict) else None)) + sum(1 for k in ui['t'] if (t['t'].get(k) if isinstance(t['t'], dict) else None))
        langs.append((Path(fn).stem, done))
    ui_done = sum(1 for _, d in langs if d >= n_ui); ui_min = min(d for _, d in langs)
    csrc = {Path(fn).name: [x['ko'] for x in json.load(open(fn, encoding='utf-8'))] for fn in sorted(glob.glob(str(ROOT / 'data/i18n/content_src/*.json')))}
    n_csrc = sum(len(v) for v in csrc.values())
    ui_en = json.load(open(ROOT / 'data/i18n/tr/en.json', encoding='utf-8'))['s']
    c_done = {}
    for lang in sorted({Path(d).name for d in glob.glob(str(ROOT / 'data/i18n/content_tr/*'))}):
        n = 0
        for nm, ks in csrc.items():
            fn = ROOT / f'data/i18n/content_tr/{lang}/{nm}'
            t = json.load(open(fn, encoding='utf-8')) if fn.exists() else {}
            n += sum(1 for k in ks if t.get(k))
        c_done[lang] = n
    en_miss = [k for nm, ks in csrc.items() for k in ks if not json.load(open(ROOT / f'data/i18n/content_tr/en/{nm}', encoding='utf-8')).get(k)] if 'en' in c_done else []
    en_by_ui = sum(1 for k in en_miss if isinstance(ui_en, dict) and ui_en.get(k))
    # 음성
    A = json.load(open(ROOT / 'data/tts/audio_ru.json', encoding='utf-8'))
    a_ep = {k: v for k, v in A.items() if not k.startswith('l0')}; a_l0 = {k: v for k, v in A.items() if k.startswith('l0')}
    a_ep_lines = sum(len(v) for v in a_ep.values()); a_ep_turns = len({(k, x['turn']) for k, v in a_ep.items() for x in v})
    a_l0_lines = sum(len(v) for v in a_l0.values()); a_l0_sents = len({(k, x['turn']) for k, v in a_l0.items() for x in v})
    voices = len({x['voice'] for v in A.values() for x in v})

    def count_ru(o):
        if isinstance(o, dict):
            return (1 if isinstance(o.get('ru'), str) else 0) + sum(count_ru(v) for k, v in o.items() if k != 'ru')
        return sum(count_ru(v) for v in o) if isinstance(o, list) else 0
    n_sense = count_ru(json.load(open(ROOT / 'assets/data/grammar/sense_course.json', encoding='utf-8')))
    opi = json.load(open(ROOT / 'assets/data/opi/practice_ru.json', encoding='utf-8'))['topics']
    n_opi_topic = len(opi); n_opi_ans = sum(len(t.get(k, [])) for t in opi for k in ('basic', 'upgraded', 'advanced'))
    n_opi_w = sum(len(t['words']) for t in json.load(open(ROOT / 'assets/data/opi/words_ru.json', encoding='utf-8'))['topics'])
    # 낱말 그림
    aw = art_words()
    # 마지막 빌드(HANDOFF 의 Zealot·TestFlight 기록 중 가장 큰 번호)
    hand = (ROOT.parent / 'HANDOFF.md').read_text(encoding='utf-8') if (ROOT.parent / 'HANDOFF.md').exists() else ''
    zb = [(int(m.group(1)), m.group(2)) for m in re.finditer(r'Zealot (\d+) \S+ \(.*?\) · TestFlight (\d+)', hand)] + [(int(m.group(1)), m.group(2)) for m in re.finditer(r'Zealot 빌드 (\d+)[^·\n]*· TestFlight (\d+)', hand)]
    zb.sort()
    last_z, last_tf = zb[-1] if zb else (0, '')
    tf_date = f'20{last_tf[:2]}-{last_tf[2:4]}-{last_tf[4:6]}' if len(last_tf) >= 6 else ''

    H = []
    def _done(name):
        try:
            rows = [l.rstrip('\n').split('\t') for l in open(os.path.expanduser(f'~/talkverse/{name}'), encoding='utf-8')]
            rows = [r for r in rows if r and r[0] == 'ru']
            return rows[-1] if rows else None
        except OSError:
            return None
    n_in = len(glob.glob(str(DATA / 'dialogues/R[123]/*/n[123]_*.json')))
    cd, bd = _done('CONV_DONE.tsv'), _done('BUILD_DONE.tsv')
    conv_line = f'다 씀 {n_final}편(앱에 넣음 {n_in}편)' if n_final >= n_draft else f'쓰는 중 {n_final}/{n_draft}'
    build_line = f'{bd[1]} 끝(<a href="{bd[3]}">{bd[3]}</a>)' if bd else '아직'
    TOP = f'<p style="font-size:16px;margin:8px 0 2px"><b>회화:</b> {conv_line}</p><p style="font-size:16px;margin:2px 0 10px"><b>빌드:</b> {build_line}</p>\n'
    H.append(f'<header><h1>러시아어 절벽구간과 진행률</h1>\n{TOP}<p class="mut">{time.strftime("%Y년 %m월 %d일 %H:%M").replace(" 0", " ")} 기준입니다. 확정한 절벽구간 다섯 단계(L0 1~{b}위 · L1 ~{n0(l1)} · L2 ~{n0(l2)} · L3 ~{n0(l3)} · L4 ~{n0(l4)}위, 원형 단위)로 ① 낱말과 커버률 ② 회화 ③ 무료 범위 ④ 화면 언어 ⑤ 음성 ⑥ 낱말 그림 ⑦ 빌드와 정할 것을 차례로 정리했고, 아래쪽에 구간을 끊은 방법과 그래프, 낱말 목록을 붙였습니다. {n0(l4 + 1)}위부터 {n0(POP)}위까지는 학습범위 밖으로 목록에만 둡니다. 낱말은 원형(기본형)으로 셉니다.</p></header>')
    # ① 구간별 낱말 수·커버률
    tr = ''
    for i, (r, c) in enumerate(zip(rows, CLS)):
        ws = lv_words[i]; app_n = sum(w in seen_any for w in ws); with_d = sum(w in seen_any or w in d_any for w in ws)
        tr += f'<tr><th><span class="dot {c}"></span>{r[0]}</th><td>{n0(r[1])}~{n0(r[2])}위</td><td>{n0(r[3])}</td><td>{r[5]:.1f}%</td>{meter(c, app_n, len(ws))}{meter(c, with_d, len(ws))}<td>+{n0(with_d - app_n)}</td></tr>'
    allw = order[:l4]; app_all = sum(w in seen_any for w in allw); d_all = sum(w in seen_any or w in d_any for w in allw)
    tr += f'<tr><th>합계</th><td>1~{n0(l4)}위</td><td>{n0(l4)}</td><td>{rows[-1][5]:.1f}%</td>{meter("c4", app_all, l4)}{meter("c4", d_all, l4)}<td>+{n0(d_all - app_all)}</td></tr>'
    H.append(f'<section><h2>① 구간별 낱말 수와 커버률</h2>\n<div class="tw"><table><thead><tr><th>구간</th><th>빈도 순위</th><th>낱말 수</th><th>전체 누적(대사에서 덮는 몫)</th><th style="text-align:left">앱 콘텐츠에 나오는 낱말</th><th style="text-align:left">+ 새 회화 초안까지</th><th>초안이 더한 낱말</th></tr></thead><tbody>{tr}</tbody></table></div>\n<p class="mut" style="margin-top:10px">「앱 콘텐츠」는 지금 앱에 든 회화 {n_ep}편과 L0 「자주 쓰는 문장」 {len(sents)}개입니다. 그 구간 낱말 가운데 한 번이라도 나오는 낱말 수를 셌습니다. 「새 회화 초안」은 새로 쓴 L1~L3 회화 {n_draft}편(12-03 밤 앱에 넣음 — 그래서 두 칸이 같아집니다)입니다. 전체 누적은 그 구간 끝까지 다 알 때 대사 낱말의 몇 %를 아는지입니다.</p>')
    tr = ''
    for lv in range(5):
        ws = lv_words[lv]; cls = CLS[lv]; goal = round(len(ws) * .95); met = sum(w in seen_upto[lv] for w in ws); metd = sum(w in seen_upto[lv] or w in d_upto[lv] for w in ws)
        if lv == 4:
            tr += f'<tr><th><span class="dot {cls}"></span>L4</th><td>{n0(len(ws))}</td><td>—</td><td class="m"><span class="mv">{met}개 · 목표 없음</span></td><td class="m"><span class="mv">{metd}개</span></td><td>—</td></tr>'
        else:
            tr += f'<tr><th><span class="dot {cls}"></span>L{lv}</th><td>{n0(len(ws))}</td><td>{n0(goal)}</td>{meter(cls, met, goal)}{meter(cls, metd, goal)}<td>{n0(max(0, goal - metd))}</td></tr>'
    H.append(f'<h2 style="margin-top:6px">레벨별 낱말 목표</h2>\n<div class="tw"><table><thead><tr><th>레벨</th><th>학습 낱말</th><th>목표(95%)</th><th style="text-align:left">그 레벨까지 배우면서 만나는 낱말 — 지금 앱</th><th style="text-align:left">— 새 초안까지</th><th>목표까지 남은 낱말</th></tr></thead><tbody>{tr}</tbody></table></div>\n<p class="mut" style="margin-top:10px">「그 레벨까지 배우면서 만나는 낱말」은, 예를 들어 L1 줄이면 L0 문장과 L1 회화를 모두 공부한 사람이 L1 낱말 {n0(len(lv_words[1]))}개 가운데 실제로 한 번이라도 본 낱말 수입니다. 앱 회화는 아래 ②의 규칙으로 레벨을 다시 나눈 것이고, 새 초안은 쓴 레벨 그대로 셉니다. 목표는 학습 낱말의 95%입니다. L4는 주제별로 골라 배우는 단계라 낱말 목표를 두지 않습니다. 사람 이름 {sum(1 for d in M["dropped"] if d[1] == "이름")}개, 사전에 없는 말 {sum(1 for d in M["dropped"] if d[1] != "이름")}개, 감탄사 {len(intj)}개는 표를 만들 때 이미 뺐습니다.</p></section>')
    # ② 회화 편 수
    tr = ''.join(f'<tr><th>{EP_LABEL.get(d, d)}</th><td>{ep_dir[d]}편</td><td>{n0(ep_turns[d])}</td><td>{free_by_dir.get(d, 0)}편</td></tr>' for d in sorted(ep_dir))
    tr += f'<tr><th>합계</th><td>{n_ep}편</td><td>{n0(n_turn)}</td><td>{sum(free_by_dir.values())}편</td></tr>'
    H.append(f'<section><h2>② 회화 편 수</h2>\n<h2 style="font-size:16px">앱에 든 회화</h2><div class="tw"><table><thead><tr><th>앱 단계</th><th>편 수</th><th>대사 줄</th><th>무료 편</th></tr></thead><tbody>{tr}</tbody></table></div>\n<p class="mut" style="margin-top:10px">앱에 든 회화는 {n_ep}편 · {n0(n_turn)}줄입니다. 이 가운데 새로 넣은 {n_in}편은 아직 녹음이 없어 기기 음성으로 나옵니다. 앱 단계는 문법 순서로 쓴 옛 단계(왕초보·L1~L4·최상급)입니다.</p>')
    tr = ''
    for lv, cls in ((1, 'c2'), (2, 'c3'), (3, 'c5')):
        tr += f'<tr><th><span class="dot {cls}"></span>L{lv}</th>{meter(cls, len(drafts[lv]), GOAL[lv])}<td>{n0(d_turns[lv])}</td><td>{len(final[lv])}편</td><td>0편</td><td>{len(glob.glob(str(DATA / f"dialogues/R{lv}/*/n{lv}_*.json")))}편</td></tr>'
    tr += f'<tr><th>합계</th><td class="m"><span class="mv">{n_draft}/{sum(GOAL.values())}편</span></td><td>{n0(sum(d_turns.values()))}</td><td>{n_final}/{n_draft}편</td><td>0편</td><td>{n_in}편</td></tr>'
    n_cg = sum(1 for lv in final for p in final[lv] if 'written_by: cg' in open(p, encoding='utf-8').read())
    H.append(f'<h2 style="font-size:16px;margin-top:18px">새로 쓰는 회화(절벽구간 낱말에 맞춤)</h2><div class="tw"><table><thead><tr><th>레벨</th><th style="text-align:left">쓴 편 수 / 목표</th><th>대사 줄</th><th>밑글 확정</th><th>원어민 검토</th><th>앱에 넣은 편</th></tr></thead><tbody>{tr}</tbody></table></div>\n<p class="mut" style="margin-top:10px">새 회화는 L1 {len(drafts[1])}편 · L2 {len(drafts[2])}편 · L3 {len(drafts[3])}편, 모두 {n_draft}편을 썼습니다. 처음에는 줄마다 바꿔쓰기 모델의 변형을 받아 고르려 했으나 그만두고, 쓴 밑글을 한 번 더 읽어 틀린 강세·문법·어색한 줄만 고쳐 그대로 본문으로 확정합니다(밑글 확정 {n_final}/{n_draft}편, 이 가운데 먼저 바꿔쓰기를 거친 {n_cg}편은 그대로 둠). 확정한 편은 모두 앱과 서버 원고에 넣었고(음성은 녹음 전이라 기기 음성으로 나옴), 원어민 검토는 아직입니다. 목표 편 수(L1 40 · L2 30 · L3 40)는 기준일 뿐이라 조금 적거나 많아도 됩니다.</p>')
    mean = [('L0', 'c0', '화자들이 가장 많이 쓰는 문장', '자주 쓰는 문장', f'문장 {len(sents)}개'),
            ('L1', 'c2', '챗으로 갈 수 있는 교두보', '짧은 채팅(8줄)', 1), ('L2', 'c3', '친구를 만들 수 있는 교두보', '긴 채팅·대화(8~12줄)', 2),
            ('L3', 'c5', '일상 회화 가능', '장면 회화(12~16줄)', 3), ('L4', 'c6', '원하는 분야의 이야기 가능', '다섯 주제로 나눔', 4)]
    tr = ''
    for name, cls, m1, m2, have in mean:
        if isinstance(have, int):
            lv = have; nd = len(drafts.get(lv, []))
            have = f'{cnt_lv[lv] + nd}편<span class="sub">앱 회화 {cnt_lv[lv]} · 새 초안 {nd}</span>'
        tr += f'<tr><th><span class="dot {cls}"></span>{name}</th><td class="tx">{m1}</td><td class="tx">{m2}</td><td>{have}</td></tr>'
    H.append(f'<h2 style="font-size:16px;margin-top:18px">레벨의 뜻과 레벨별 회화</h2><div class="tw"><table><thead><tr><th>레벨</th><th style="text-align:left">뜻</th><th style="text-align:left">형식</th><th>있는 것</th></tr></thead><tbody>{tr}</tbody></table></div>\n<p class="mut" style="margin-top:10px">앱 회화 {n_ep}편은 문법 단계에 맞춰 쓴 것이라, 베트남어와 같은 규칙으로 새 구간에 다시 나눴습니다. 낱말의 90% 이상을 알고 그 레벨 밖 낱말이 4종류 이하이면서, 그 레벨 구간의 낱말을 L2는 3종류 이상, L3는 4종류 이상 쓰는 편만 L1~L3에 두고 나머지는 L4에 둡니다(L1 {cnt_lv[1]} · L2 {cnt_lv[2]} · L3 {cnt_lv[3]} · L4 {cnt_lv[4]}편).</p></section>')
    # ③ 무료 범위·화면 목록
    tr = ''.join(f'<tr><th>{EP_LABEL.get(d, d)} 회화</th><td>{free_by_dir.get(d, 0)} / {ep_dir[d]}편</td></tr>' for d in sorted(ep_dir))
    l0days = cat_k.get('자주 쓰는 문장(L0)', Counter())
    tr += f'<tr><th>자주 쓰는 문장(L0)</th><td>전부 무료 ({sum(l0days.values())}일 과정)</td></tr><tr><th>말하기 시험 연습</th><td>첫 주제(자기소개)만 무료 · {n_opi_topic}개 주제</td></tr>'
    sense = cat_k.get('언어감각 익히기', Counter())
    tr += f'<tr><th>언어감각 익히기</th><td>S1~S{sense.get("free", 0)} 무료 · {sum(sense.values())}회</td></tr>'
    tr2 = ''.join(f'<tr><th>{k}</th><td>{v.get("free", 0)}</td><td>{v.get("pro", 0)}</td><td>{v.get("exam", 0)}</td><td>{sum(v.values())}</td></tr>' for k, v in sorted(cat_k.items(), key=lambda kv: -sum(kv[1].values())))
    tr2 += f'<tr><th>합계</th><td>{tier.get("free", 0)}</td><td>{tier.get("pro", 0)}</td><td>{tier.get("exam", 0)}</td><td>{len(cat)}</td></tr>'
    H.append(f'<section><h2>③ 무료 범위와 화면 목록</h2>\n<div class="tw"><table style="min-width:360px"><thead><tr><th>내용</th><th>무료</th></tr></thead><tbody>{tr}</tbody></table></div>\n<h2 style="font-size:16px;margin-top:18px">화면 목록 {len(cat)}개 — 무료 {tier.get("free", 0)} · 이용권 {tier.get("pro", 0)} · 시험 {tier.get("exam", 0)}</h2><div class="tw"><table style="min-width:420px"><thead><tr><th>종류</th><th>무료</th><th>이용권</th><th>시험</th><th>합계</th></tr></thead><tbody>{tr2}</tbody></table></div>\n<p class="mut" style="margin-top:10px">화면 목록은 열람 기록을 남기는 화면(회화 한 편·문법·언어감각 한 회·문장 하루치·시험 주제 하나)입니다. 「시험」은 말하기 시험 연습 이용권으로 여는 화면입니다.</p></section>')
    # ④ 화면 언어
    ui_st = f'{ui_done}/{len(langs)}개 언어 끝' if ui_done == len(langs) else f'{len(langs)}개 언어 모두 {n0(ui_min)}개 번역 · 새로 생긴 {n0(n_ui - ui_min)}개 번역 차례 기다림'
    H.append(f'<section><h2>④ 화면 언어</h2>\n<div class="tw"><table style="min-width:420px"><thead><tr><th>항목</th><th>언어</th><th>문구 수</th><th>상태</th></tr></thead><tbody>'
             f'<tr><th>화면 문구</th><td>{len(langs) + 1}개(한국어 + {len(langs)})</td><td>{n0(n_ui)}</td><td>{ui_st}</td></tr>'
             f'<tr><th>콘텐츠 뜻풀이(회화·문장·낱말·문법·시험 연습)</th><td>영어</td><td>{n0(n_csrc)}</td><td>끝 — {n0(c_done.get("en", 0))}줄 + 화면 문구와 같은 {en_by_ui}줄{f" · 빈 줄 {len(en_miss) - en_by_ui}" if len(en_miss) - en_by_ui else ""}</td></tr>'
             f'<tr><th>콘텐츠 뜻풀이</th><td>나머지 {len(langs) - 1}개 언어</td><td>{n0(n_csrc)}</td><td>시작 전(차례 기다림)</td></tr></tbody></table></div>\n'
             f'<p class="mut" style="margin-top:10px">화면 문구는 한국어 원문 {n0(n_ui)}개(문구 {n0(len(ui["s"]))} · 빈칸 있는 틀 {len(ui["t"])})입니다. {"모두 " + str(len(langs)) + "개 언어로 옮겼습니다." if ui_done == len(langs) else "지금 고치는 화면에서 새로 생긴 " + n0(n_ui - ui_min) + "개를 빼고는 " + str(len(langs)) + "개 언어로 모두 옮겼습니다."} 콘텐츠 뜻풀이는 영어만 끝났고 나머지 언어는 아직입니다(그동안은 한국어 뜻이 보입니다).</p></section>')
    # ⑤ 음성
    H.append(f'<section><h2>⑤ 음성</h2>\n<div class="tw"><table style="min-width:420px"><thead><tr><th>내용</th><th>줄</th><th style="text-align:left">상태</th></tr></thead><tbody>'
             f'<tr><th>회화 {len(a_ep)}편</th><td>{n0(a_ep_lines)}</td><td class="tx">녹음 있음 — 대사 {n0(a_ep_turns)}줄 × 남녀 목소리 {voices}</td></tr>'
             f'<tr><th>자주 쓰는 문장(L0)</th><td>{n0(a_l0_lines)}</td><td class="tx">녹음 있음 — 문장 {a_l0_sents}개 × {voices}</td></tr>'
             f'<tr><th>언어감각 익히기</th><td>{n_sense}</td><td class="tx">기기 음성으로 읽음 — 녹음 차례 기다림</td></tr>'
             f'<tr><th>말하기 시험 연습</th><td>{n_opi_ans} + 낱말 {n_opi_w}</td><td class="tx">기기 음성으로 읽음 — 검토 전이라 녹음 목록에 아직 안 넣음</td></tr>'
             f'<tr><th>절벽 낱말</th><td>{n0(l4)}</td><td class="tx">기기 음성으로 읽음(녹음 계획 없음)</td></tr>'
             f'<tr><th>새 회화 초안</th><td>{n0(sum(d_turns.values()))}</td><td class="tx">검토·확정 뒤에 녹음</td></tr></tbody></table></div>\n'
             f'<p class="mut" style="margin-top:10px">녹음은 {n0(a_ep_lines + a_l0_lines)}줄입니다. 녹음이 없는 줄은 폰의 기기 음성(TTS)이 읽습니다.</p></section>')
    # ⑥ 낱말 그림
    if aw is None:
        H.append(f'<section><h2>⑥ 낱말 그림</h2><p class="mut">서버 그림 목록 기준 — 확인 못 함(목록을 받지 못했습니다). 절벽 낱말 L0~L4 {n0(l4)}개.</p></section>')
        art_has = None
    else:
        tr = ''; art_has = 0
        for i, (r, c) in enumerate(zip(rows, CLS)):
            ws = WL[r[1] - 1:r[2]]; h = sum(w['word'].replace(rd_ru.ACC, '') in aw for w in ws); art_has += h
            tr += f'<tr><th><span class="dot {c}"></span>{r[0]}</th><td>{n0(len(ws))}</td>{meter(c, h, len(ws))}<td>{n0(len(ws) - h)}</td></tr>'
        tr += f'<tr><th>합계</th><td>{n0(l4)}</td>{meter("c4", art_has, l4)}<td>{n0(l4 - art_has)}</td></tr>'
        H.append(f'<section><h2>⑥ 낱말 그림</h2>\n<div class="tw"><table style="min-width:420px"><thead><tr><th>구간</th><th>낱말</th><th style="text-align:left">그림 있는 낱말</th><th>그림 없는 낱말</th></tr></thead><tbody>{tr}</tbody></table></div>\n<p class="mut" style="margin-top:10px">앱이 읽는 서버 그림 목록({n0(len(aw))}개 낱말)과 절벽 낱말을 낱말 글자로 맞춰 셌습니다. 그림이 없는 {n0(l4 - art_has)}개는 그림 만들기가 다시 열리면 그립니다(대명사·접속사처럼 그림으로 나타내기 어려운 낱말도 들어 있음).</p></section>')
    # ⑦ 마지막 빌드·사용자가 정할 것
    import shutil
    free_gb = shutil.disk_usage('/System/Volumes/Data' if os.path.exists('/System/Volumes/Data') else '/').free // 2 ** 30
    todo = ['앱 폴더의 옛 작업 안내 파일 지우기 — 다른 언어 쪽의 부탁',
            '임시 파일 약 0.2GB 지우기(빌드 찌꺼기와 옛 음성 작업 보관본 포함)',
            '동네 지도 그림 — 그림 만들기가 다시 열릴 때까지 기다림',
            '말하기 시험 연습 이용권 상품 — 서버·스토어 등록',
            '원어민 검토 — 회화·시험 연습·번역',
            'L0 「자주 쓰는 문장」 녹음을 폰에서 들어 보기']
    H.append(f'<section><h2>⑦ 마지막 빌드와 사용자가 정할 것</h2>\n<p>마지막 빌드: 안드로이드 빌드 {last_z} · iOS {last_tf}{f" ({tf_date})" if tf_date else ""}. 그 뒤 고친 내용(L0 문장·절벽구간 새 끝값·시험 연습 메뉴 등)은 아직 빌드하지 않았습니다 — 맥의 빈 디스크가 30GB 아래라(지금 {free_gb}GB) 빌드를 미뤘습니다.</p>\n<ol style="margin:10px 0 0;padding-left:22px">' + ''.join(f'<li>{t}</li>' for t in todo) + '</ol></section>')
    # 절벽구간
    H.append('<h1 style="margin-top:14px">절벽구간</h1>')
    bars = ''.join(f'<span class="{c}" style="flex:{r[3]}" title="{r[0]}"></span>' for r, c in zip(rows, CLS))
    bars2 = ''.join(f'<span class="{c}" style="flex:{r[4]:.1f}" title="{r[0]}"><b>{r[0]}</b></span>' for r, c in zip(rows, CLS)) + f'<span class="rest" style="flex:{100 - rows[-1][5]:.1f}"></span>'
    tr = ''.join(f'<tr><th><span class="dot {c}"></span>{r[0]}</th><td>{n0(r[1])}~{n0(r[2])}위</td><td>{n0(r[3])}</td><td>{r[4]:.1f}%p</td><td>{r[5]:.1f}%</td><td>{r[6]:.1f}</td><td class="grp">{k}%</td></tr>' for r, c, k in zip(rows, CLS, known_cum))
    cmin = lambda i: (n0(M['cnt'][order[rows[i][1] - 1]]), n0(M['cnt'][order[rows[i][2] - 1]]))
    feat = [
        ('말의 뼈대', f'대명사·전치사·접속사와 быть · мочь · знать · хотеть 같은 뼈대 동사, 보고 이해하고 생각하는 동사와 때·정도를 말하는 낱말. 「자주 쓰는 문장」으로 배우는 범위입니다. 한 낱말이 {cmin(0)[0]}~{cmin(0)[1]}번 나옵니다.', 'я · не · что · это · быть · знать · хотеть · понимать'),
        ('기본 동사·명사', f'매일 하는 동작, 가족·시간·수, 기분을 말하는 낱말. 동사와 명사가 거의 반반입니다. {cmin(1)[0]}~{cmin(1)[1]}번.', 'делать · жить · любить · дом · время · друг · мама · сегодня'),
        ('생활 낱말', f'몸 상태·감정·사람 사이, 집 안팎과 거리, 먹을거리를 말하는 낱말. 구간에서 가장 넓습니다. {cmin(2)[0]}~{cmin(2)[1]}번.', 'чувствовать · помощь · чай · улица · неделя · ошибка · вино · станция'),
        ('장면 낱말', f'나이·몸·집 안처럼 장면마다 다른 낱말과 생각을 잇는 말. {cmin(3)[0]}~{cmin(3)[1]}번이라 한 편에 한두 번만 나옵니다.', 'кухня · возраст · взрослый · интерес · разумеется · огромный · жаловаться'),
        ('분야 낱말', f'주제에 들어가야 쓰는 낱말. {cmin(4)[0]}~{cmin(4)[1]}번뿐이라 순위가 우연에 가깝고, 옛 영화에서 온 낱말(барышня · моряк · пушка)이 섞여 있어 고를 때 걸러야 합니다.', 'концерт · радио · студент · весело · длинный · спасать · обмануть'),
    ]
    ftr = ''.join(f'<tr><th><span class="dot {c}"></span>{r[0]}</th><td class="tx"><b>{x[0]}</b></td><td class="tx">{x[1]}</td><td class="tx" lang="ru">{x[2]}</td></tr>' for r, c, x in zip(rows, CLS, feat))
    P = json.load(open(pops, encoding='utf-8'))
    ptr = ''
    for p in P['pops']:
        ptr += f'<tr><th>{"전체 " if p["N"] == P["kept"] else "상위 "}{n0(p["N"])}</th><td>{"베트남어 방식" if p["m"] == "B" else "12월 1일 방식"}</td>' + ''.join(f'<td>{n0(e)}</td>' for e in p['ends'][1:]) + f'<td class="grp">{p["known"][5]}%</td><td>{p["lines"][5]}%</td></tr>'
    H.append(f'<section><h2>구간 — L0 · L1 · L2 · L3 · L4</h2>\n<div class="bars" style="margin-top:6px"><span class="lab">낱말 수</span><div class="bar">{bars}</div><span class="lab">덮는 몫</span><div class="bar">{bars2}</div></div>\n<div class="tw" style="margin-top:14px"><table><thead><tr><th>구간</th><th>빈도 순위</th><th>낱말 수</th><th>덮는 몫</th><th>전체 누적</th><th>낱말 100개당 %p</th><th class="grp">지금 회화 {n_ep}편에서 아는 낱말(누적)</th></tr></thead><tbody>{tr}</tbody></table></div><h2 style="margin-top:22px">구간별 특징</h2><div class="tw"><table><thead><tr><th>구간</th><th style="text-align:left">성격</th><th style="text-align:left">어떤 낱말인가</th><th style="text-align:left">보기</th></tr></thead><tbody>{ftr}</tbody></table></div>\n<p class="mut" style="margin-top:10px">학습 범위는 1~{n0(l4)}위이고, {n0(l4 + 1)}~{n0(POP)}위는 학습범위 밖으로 목록에만 남깁니다. 예전에 둘로 나눴던 L0는 하나로 합쳤습니다.</p>\n<p class="mut" style="margin-top:6px">끊는 법: L0는 전체의 60%에 닿는 자리. L1은 L0를 뺀 나머지의 55%. L2 · L3 · L4는 L0 · L1을 뺀 나머지의 60 · 70 · 80%(이탈리아어와 같은 방법). 100%로 놓는 것은 사람 이름 · 사전에 없는 말 · 감탄사를 뺀 원형 상위 {n0(POP)}개입니다.</p>\n<h2 style="margin-top:22px">견줘 본 안 — 확정 전에 고른 것</h2><div class="tw"><table><thead><tr><th>100%로 놓는 낱말 수</th><th>끊는 법</th><th>L0 끝</th><th>L1 끝</th><th>L2 끝</th><th>L3 끝</th><th>L4 끝 = 배울 낱말</th><th class="grp">회화에서 아는 낱말</th><th>통째로 읽히는 줄</th></tr></thead><tbody>{ptr}</tbody></table></div>\n<p class="mut" style="margin-top:10px">100%로 놓는 낱말 수에 따라 끊기는 자리가 크게 달라집니다. 12월 1일 방식은 L2 · L3 · L4를 나머지의 60 · 70 · 80%에서 끊습니다. 회화 두 칸은 L4 끝까지 다 알 때의 값입니다. 이 표는 감탄사와 사람 이름 일부를 빼기 전 값입니다. 확정 값(감탄사·사람 이름을 뺀 상위 {n0(POP)} · 12월 1일 방식)은 {" · ".join(n0(e) for e in E)}입니다.</p></section>')
    # 그래프
    pf = lambda cut, c: f'{n0(cut)}위 · {c:.0f}%'
    g1 = svg('L0 포함', f, 0, [b], ['c0'], POP, pf)
    g2 = svg('L0 제외', f, b, [l1], ['c2'], POP, pf)
    g3 = svg('L0 · L1 제외', f, l1, [l2, l3, l4], ['c3', 'c5', 'c6'], POP, pf)
    leg = lambda items: '<div class="leg">' + ''.join(f'<span><span class="dot {c}"></span>{n}</span>' for c, n in items) + '</div>'
    H.append(f'<section><h2>그래프 1 — L0 포함, 전체 낱말로</h2><div class="fig">{g1}{leg([("c0", "L0"), ("c4", "그 뒤")])}</div>\n<p class="mut" style="margin-top:8px">세로는 전체 대사에서 차지하는 누적 몫입니다. 낱말 {b}개가 60%를 덮습니다.</p></section>')
    H.append(f'<section><h2>그래프 2 — L0 제외, {b + 1}위부터 남은 낱말로</h2><div class="fig">{g2}{leg([("c2", "L1"), ("c4", "그 뒤")])}</div>\n<p class="mut" style="margin-top:8px">L0가 덮는 60%를 빼고 남은 40%를 100%로 놓았습니다. 그 55%에 닿는 {n0(l1)}위가 L1의 끝입니다.</p></section>')
    H.append(f'<section><h2>그래프 3 — L0 · L1 제외, {n0(l1 + 1)}위부터 남은 낱말로</h2><div class="fig">{g3}{leg([("c3", "L2"), ("c5", "L3"), ("c6", "L4"), ("c4", "학습범위 밖")])}</div>\n<p class="mut" style="margin-top:8px">L0 · L1이 덮는 {rows[1][5]:.0f}%를 빼고 남은 {100 - rows[1][5]:.0f}%를 100%로 놓았습니다. 60 · 70 · 80%에서 끊어 L2 · L3 · L4가 됩니다.</p></section>')
    # 낱말 목록
    det = ''
    for r, c in zip(rows, CLS):
        det += f'<details class="lv" data-from="{r[1]}" data-to="{r[2]}"><summary><span class="dot {c}"></span><b>{r[0]}</b><span class="sm">{n0(r[1])}~{n0(r[2])}위 · 학습 {n0(r[3])}개</span></summary></details>'
    out_n = len(WL) - l4
    det += f'<details class="lv" data-from="{l4 + 1}" data-to="{len(WL)}" data-x="1"><summary><span class="dot c4"></span><b>학습범위 밖</b><span class="sm">{n0(l4 + 1)}~{n0(len(WL))}위 · {n0(out_n)}개 · 지우지 않고 둠</span></summary></details>'
    no_ko = sum(1 for w in WL[:l4] if not w.get('ko'))
    H.append(f'<section><h2>낱말 목록 — {n0(l4)}위가 기준</h2>\n<p class="mut">{n0(l4 + 1)}위부터 {n0(len(WL))}위까지는 「학습범위 밖」으로 두었습니다. 낱말마다 강세 표시형·한글 독음·뜻을 붙였습니다{f"(뜻 없는 낱말 {no_ko}개)" if no_ko else ""}.</p>\n<div style="margin-top:14px" id="lists">{det}</div></section>')
    css = open(Path(__file__).with_name('progress_ru.css'), encoding='utf-8').read()
    js = """<script>
fetch('cliff_ru_words.json').then(r=>r.json()).then(ws=>{document.querySelectorAll('#lists details').forEach(d=>{d.addEventListener('toggle',()=>{if(!d.open||d.dataset.done)return;d.dataset.done=1;const a=+d.dataset.from,b=+d.dataset.to,x=d.dataset.x,u=document.createElement('ul');u.className='tiles';
u.innerHTML=ws.filter(w=>w[0]>=a&&w[0]<=b).map(w=>`<li${x?' class="x"':''}><span class="rk">${w[0]}</span><span class="vi" lang="ru">${w[1]}</span><span class="rd">${w[2]}</span><span class="ko">${w[3]}</span></li>`).join('');d.appendChild(u)})})}).catch(()=>{document.getElementById('lists').insertAdjacentHTML('beforebegin','<p class="mut">낱말 목록을 불러오지 못했습니다. 페이지를 새로 고쳐 주세요.</p>')});
</script>"""
    out = Path(outdir); out.mkdir(parents=True, exist_ok=True)
    (out / 'index.html').write_text('<!DOCTYPE html>\n<html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">\n<title>러시아어 절벽구간과 진행률</title>\n<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400;500;700;900&family=Noto+Sans:wght@400;600&display=swap">\n<style>' + css + '</style></head><body><main>\n' + '\n'.join(H) + '\n</main>\n' + js + '\n</body></html>\n', encoding='utf-8')
    esc = lambda t: (t or '').replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')
    json.dump([[w['rank'], esc(w.get('stressed') or w['word']), esc(w.get('reading', '')), esc(w.get('ko', ''))] for w in WL], open(out / 'cliff_ru_words.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    if os.environ.get('MISSING_OUT'):   # 새 회화에 넣을 낱말: 그 레벨 학습 낱말 중 그 레벨까지 아직 안 나온 것(순위·뜻)
        ko = {norm(w['word']): w.get('ko', '') for w in WL}
        json.dump({lv: [[rk[w], w, ko.get(w, '')] for w in lv_words[lv] if w not in seen_upto[lv]] for lv in (1, 2, 3)},
                  open(os.environ['MISSING_OUT'], 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    print('끝 순위', E, '회화 분류', cnt_lv, '아는 낱말 누적', known_cum)
    for lv in range(5):
        ws = lv_words[lv]
        print(' L%d 학습 %d · 앱 %d · +초안 %d · 그 레벨까지 %d→%d' % (lv, len(ws), sum(w in seen_any for w in ws), sum(w in seen_any or w in d_any for w in ws), sum(w in seen_upto[lv] for w in ws), sum(w in seen_upto[lv] or w in d_upto[lv] for w in ws)))
    print('회화', n_ep, n_turn, dict(ep_dir), '초안', {k: len(v) for k, v in drafts.items()}, dict(d_turns), '바꿔쓰기', len(para), '확정', n_final, dict(src))
    print('무료', free_by_dir, '화면', len(cat), dict(tier), '화면문구', n_ui, ui_done, '/', len(langs), '최소', ui_min, '뜻풀이', n_csrc, c_done, '영어 빈 줄', len(en_miss), '화면 문구로 채움', en_by_ui)
    print('음성 회화', a_ep_lines, a_ep_turns, 'L0', a_l0_lines, a_l0_sents, '감각', n_sense, 'OPI', n_opi_ans, n_opi_w, '그림', art_has, '빌드', last_z, last_tf)


if __name__ == '__main__':
    main(*sys.argv[1:4])
