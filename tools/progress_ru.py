#!/usr/bin/env python3
"""「러시아어 절벽구간과 진행률」 페이지 생성(베트남어 페이지와 같은 차례·표·그래프 — 사용자 2026-12-02, 본보기 vi tools/review/progress_vi.py).
  ../.venv_ru/bin/python tools/progress_ru.py <원형 표 merged.json> <고를 안 pops.json> <출력 폴더>
원형 표 = 품사별 줄을 원형으로 합치고 이름·사전 밖 말을 뺀 빈도표(order·cnt). 저장소 밖(~/talkverse/ru/_review_refs/cliff/)에 둔다.
구간 확정(사용자 2026-12-02 「이탈리아어에서 한것처럼」 → 「응」) = 이름·사전 밖·감탄사를 뺀 원형 상위 2,500 · 12월 1일 끊는 법(L2·L3·L4 = 나머지 60·70·80%), 학습 범위 1~1,713위.
(그 전 확정 「2,598위」 = 상위 3,000 · 베트남어 끊는 법은 이것으로 바뀜.) pymorphy3 필요."""
import csv, glob, json, os, re, sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_dialogues as C, rd_ru
import pymorphy3
ROOT = Path(__file__).resolve().parents[1]
POP = 2500
NAMES = ['L0A', 'L0B', 'L1', 'L2', 'L3', 'L4']
CLS = ['c0', 'c1', 'c2', 'c3', 'c5', 'c6']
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


def main(merged, pops, outdir):
    M = json.load(open(merged, encoding='utf-8'))
    # 감탄사도 뺀다(이탈리아어와 같게) — 원본 표의 품사 중 가장 많이 나온 것이 INTJ 인 원형. спасибо·здравствуйте 는 L0 문장에서 배운다.
    pc = {}
    for x in csv.DictReader(open(Path(merged).with_name('top5000_lemma.csv'), encoding='utf-8-sig')):
        k = norm(x['lemma']); pc.setdefault(k, {}); pc[k][x['pos']] = pc[k].get(x['pos'], 0) + int(x['count'])
    intj = [k for k in M['order'] if k in pc and max(pc[k], key=pc[k].get) == 'INTJ']
    full = [k for k in M['order'] if k not in set(intj)]; F_all = [M['cnt'][k] for k in full]
    order = full[:POP]; f = F_all[:POP]; tot = sum(f); rk = {k: i + 1 for i, k in enumerate(full)}
    a, b = ends(f, 0, [55, 60]); (l1,) = ends(f, b, [55]); l2, l3, l4 = ends(f, l1, [60, 70, 80])
    E = [a, b, l1, l2, l3, l4]
    band = lambda r: next((i for i, e in enumerate(E) if r <= e), 9)
    ko = {}
    for x in csv.DictReader(open(ROOT / 'assets/data/freq/lang_es_top.csv', encoding='utf-8-sig')):
        ko.setdefault(norm(x['word']), x['ko'])
    # L0 문장
    sents = [s for t in json.load(open(ROOT / 'assets/data/sentences/l0_sentences_ru.json', encoding='utf-8'))['sets'] for s in t['sentences']]
    seen_l0 = {x for s in sents for L in lemmas(s['ru'] + ' ' + s.get('ru_f', ''), set()) for x in L}
    # 옛 회화 분류(베트남어와 같은 규칙)
    eps, alltok = [], []
    for fn in sorted(glob.glob(str(ROOT / 'assets/data/dialogues/R*/*/*.json'))):
        ep = json.load(open(fn, encoding='utf-8'))
        nm = {re.sub(rd_ru.ACC, '', v).lower() for v in ep['speakers'].values()} | {'аня', 'катя', 'дима', 'миша'}
        toks = []
        for t in ep['turns']:
            for L in lemmas(t['es'] + ' ' + t.get('es_f', ''), nm):
                w = min(L, key=lambda x: rk.get(x, 10 ** 6)); toks.append((w, rk.get(w, 10 ** 6), L))
        lvl = 4
        for lv, ei, need in ((1, 2, 0), (2, 3, 3), (3, 4, 4)):
            e = E[ei]; known = sum(r <= e for _, r, _ in toks) / len(toks)
            out = {w for w, r, _ in toks if r > e}; own = {w for w, r, _ in toks if E[ei - 1] < r <= e}
            if known >= .9 and len(out) <= 4 and len(own) >= need:
                lvl = lv; break
        eps.append((ep['id'], lvl, {x for _, _, L in toks for x in L})); alltok += [r for _, r, _ in toks]
    n_ep = len(eps); cnt_lv = {lv: sum(1 for _, x, _ in eps if x == lv) for lv in (1, 2, 3, 4)}
    seen_upto = {0: set(seen_l0)}
    for lv in (1, 2, 3, 4):
        seen_upto[lv] = seen_upto[lv - 1] | {x for _, x_lv, ws in eps if x_lv == lv for x in ws}
    seen_any = seen_upto[4]
    lv_words = {0: order[:b], 1: order[b:l1], 2: order[l1:l2], 3: order[l2:l3], 4: order[l3:l4]}
    lvcls = {0: 'c0', 1: 'c2', 2: 'c3', 3: 'c5', 4: 'c6'}
    known_cum = [round(100 * sum(r <= e for r in alltok) / len(alltok), 1) for e in E]
    rows, prev = [], 0
    for n, e in zip(NAMES, E):
        sh = sum(f[prev:e]) / tot * 100
        rows.append((n, prev + 1, e, e - prev, sh, sum(f[:e]) / tot * 100, sh / (e - prev) * 100)); prev = e

    H = []
    H.append(f'<header><h1>러시아어 절벽구간과 진행률</h1>\n<p class="mut">{time.strftime("%Y년 %m월 %d일 %H:%M").replace(" 0", " ")} 기준입니다. 확정한 절벽구간 다섯 단계(이탈리아어와 같은 방법 — L0 1~{b}위 · L1 ~{n0(l1)} · L2 ~{n0(l2)} · L3 ~{n0(l3)} · L4 ~{n0(l4)}위, 원형 단위)로 회화와 낱말이 어디까지 됐는지 정리했고, 아래쪽에 구간을 끊은 방법과 그래프, 낱말 목록을 붙였습니다. {n0(l4 + 1)}위부터는 학습범위 밖입니다. 회화는 {n_ep}편입니다. 낱말은 원형(기본형)으로 셉니다.</p></header>')
    # ① 레벨의 뜻과 회화 목표
    mean = [('L0', 'c0', '화자들이 가장 많이 쓰는 문장', '자주 쓰는 문장', f'문장 {len(sents)}개', '<td class="m">—</td>'),
            ('L1', 'c2', '챗으로 갈 수 있는 교두보', '짧은 채팅(8줄)', None, 1), ('L2', 'c3', '친구를 만들 수 있는 교두보', '연애 위주의 긴 채팅·대화(8~12줄)', None, 2),
            ('L3', 'c5', '일상 회화 가능', '장면 회화(12~16줄)', None, 3), ('L4', 'c6', '원하는 분야의 이야기 가능', '다섯 주제로 나눔', None, 4)]
    tr = ''
    for name, cls, m1, m2, have, goal in mean:
        if have is None:
            lv = goal; have = f'{cnt_lv[lv]}편<span class="sub">옛 {cnt_lv[lv]} · 새 0</span>'
            g = meter(cls, 0, GOAL[lv]) if lv in GOAL else '<td class="m">—</td>'
        else:
            g = goal
        tr += f'<tr><th><span class="dot {cls}"></span>{name}</th><td class="tx">{m1}</td><td class="tx">{m2}</td><td>{have}</td>{g}</tr>'
    H.append(f'<section><h2>레벨의 뜻과 회화 목표</h2>\n<div class="tw"><table><thead><tr><th>레벨</th><th style="text-align:left">뜻</th><th style="text-align:left">형식</th><th>지금 있는 것</th><th style="text-align:left">새로 쓰는 회화 / 목표</th></tr></thead><tbody>{tr}</tbody></table></div>\n<p class="mut" style="margin-top:10px">옛 회화 {n_ep}편은 문법 단계에 맞춰 쓴 것이라, 베트남어와 같은 규칙으로 다시 나눴습니다. 낱말의 90% 이상을 알고 그 레벨 밖 낱말이 4종류 이하이면서, 그 레벨 구간의 낱말을 L2는 3종류 이상, L3는 4종류 이상 쓰는 편만 L1~L3에 두고 나머지는 L4에 둡니다. L1~L3의 나머지는 절벽구간 낱말에 맞춰 새로 씁니다(아직 0편, 새 회화 쓰기 지시 뒤). 목표 편 수(L1 40 · L2 30 · L3 40)는 기준일 뿐이라 조금 적거나 많아도 됩니다. 음성은 {n_ep}편 모두에 있습니다.</p></section>')
    # 새 회화 리뷰 진행(사용자 2026-12-02 저녁 — 전 언어)
    tr = f'<tr><th><span class="dot c0"></span>L0</th><td>문장 {len(sents)}개</td><td>— <span class="sub">리뷰 없이 바로 게시(사용자 12-02)</span></td><td>{len(sents)}개</td><td class="tx">리뷰 페이지 없음</td></tr>'
    for lv, cls in ((1, 'c2'), (2, 'c3'), (3, 'c5')):
        tr += f'<tr><th><span class="dot {cls}"></span>L{lv}</th>{meter(cls, 0, GOAL[lv])}<td>0편</td><td>0편</td><td class="tx">리뷰 페이지 없음 — 초안 0편</td></tr>'
    H.append(f'<section><h2>새 회화 리뷰 진행</h2>\n<div class="tw"><table><thead><tr><th>레벨</th><th style="text-align:left">쓴 편 수 / 목표</th><th>사용자 리뷰를 마친 편</th><th>앱에 넣은 편</th><th style="text-align:left">리뷰 페이지</th></tr></thead><tbody>{tr}</tbody></table></div>\n<p class="mut" style="margin-top:10px">새 회화는 아직 한 편도 쓰지 않았습니다. 구간이 확정되고 쓰기 지시가 오면 초안을 리뷰 페이지(편마다 판정·메모 칸)에 올리고 여기에 링크를 답니다.</p></section>')
    # ② 레벨별 낱말 목표
    tr = ''
    for lv, name in enumerate(['L0', 'L1', 'L2', 'L3', 'L4']):
        ws = lv_words[lv]; cls = lvcls[lv]; goal = round(len(ws) * .95); met = sum(w in seen_upto[lv] for w in ws); anyw = sum(w in seen_any for w in ws)
        now = f'문장 {len(sents)}개' if lv == 0 else f'{cnt_lv[lv]}편'
        plan = now if lv == 0 else (f'{cnt_lv[lv] + GOAL[lv]}편<span class="sub">옛 {cnt_lv[lv]} + 새 {GOAL[lv]}</span>' if lv in GOAL else f'{cnt_lv[lv]}편<span class="sub">그대로</span>')
        if lv == 4:
            tr += f'<tr><th><span class="dot {cls}"></span>{name}</th><td>{now}</td><td>{plan}</td><td>{n0(len(ws))}</td><td>0</td><td>—</td><td class="m"><span class="mv">{met}개 · 목표 없음</span></td><td>—</td>{meter(cls, anyw, len(ws))}</tr>'
        else:
            tr += f'<tr><th><span class="dot {cls}"></span>{name}</th><td>{now}</td><td>{plan}</td><td>{n0(len(ws))}</td><td>0</td><td>{n0(goal)}</td>{meter(cls, met, goal)}<td>{n0(max(0, goal - met))}</td>{meter(cls, anyw, len(ws))}</tr>'
    H.append(f'<section><h2>레벨별 낱말 목표</h2>\n<div class="tw"><table><thead><tr><th>레벨</th><th>회화 편 수(지금)</th><th>회화 편 수(예정)</th><th>학습 낱말</th><th>제외</th><th>목표(95%)</th><th style="text-align:left">그 레벨까지 배우면서 만나는 낱말 / 목표</th><th>더 넣을 낱말</th><th style="text-align:left">전체 회화 어디에든 나오는 낱말</th></tr></thead><tbody>{tr}</tbody></table></div>\n<p class="mut" style="margin-top:10px">「그 레벨까지 배우면서 만나는 낱말」은 이런 뜻입니다. 예를 들어 L1 줄은, L0 문장과 L1 회화를 모두 공부한 사람이 L1 낱말 {n0(len(lv_words[1]))}개 가운데 실제로 한 번이라도 본 낱말 수입니다. 목표는 학습 낱말의 95%입니다. 「더 넣을 낱말」이 목표까지 남은 수이고, 새 회화로 채웁니다. L4는 주제별로 골라 배우는 단계라 낱말 목표를 두지 않습니다. 오른쪽 칸은 레벨과 상관없이 앱의 어느 회화·문장에든 나오는 낱말 수입니다. 사람 이름 {sum(1 for d in M["dropped"] if d[1] == "이름")}개, 사전에 없는 말 {sum(1 for d in M["dropped"] if d[1] != "이름")}개, 감탄사 {len(intj)}개는 표를 만들 때 이미 뺐기 때문에 「제외」는 아직 0입니다. 뜻풀이는 앱에 든 낱말에만 있고, 원형에는 강세 표시가 없어 독음은 아직 없습니다.</p></section>')
    # ③ 절벽구간
    H.append('<h1 style="margin-top:14px">절벽구간</h1>')
    bars = ''.join(f'<span class="{c}" style="flex:{r[3]}" title="{r[0]}"></span>' for r, c in zip(rows, CLS))
    bars2 = ''.join(f'<span class="{c}" style="flex:{r[4]:.1f}" title="{r[0]}"><b>{r[0]}</b></span>' for r, c in zip(rows, CLS)) + f'<span class="rest" style="flex:{100 - rows[-1][5]:.1f}"></span>'
    tr = ''.join(f'<tr><th><span class="dot {c}"></span>{r[0]}</th><td>{n0(r[1])}~{n0(r[2])}위</td><td>{n0(r[3])}</td><td>{r[4]:.1f}%p</td><td>{r[5]:.1f}%</td><td>{r[6]:.1f}</td><td class="grp">{k}%</td></tr>' for r, c, k in zip(rows, CLS, known_cum))
    cmin = lambda i: (n0(M['cnt'][order[rows[i][1] - 1]]), n0(M['cnt'][order[rows[i][2] - 1]]))
    feat = [
        ('말의 뼈대', f'대명사·전치사·접속사와 быть · мочь · знать · хотеть 같은 뼈대 동사. 한 낱말이 {cmin(0)[0]}~{cmin(0)[1]}번 나옵니다.', 'я · не · что · это · быть · мочь · знать · хотеть'),
        ('뼈대 마무리', '보고 이해하고 생각하는 동사와 때·정도를 말하는 낱말. 여기까지가 「자주 쓰는 문장」으로 배우는 범위입니다.', 'видеть · понимать · думать · почему · когда · очень · хорошо · уже'),
        ('기본 동사·명사', f'매일 하는 동작, 가족·시간·수, 기분을 말하는 낱말. 동사와 명사가 거의 반반입니다. {cmin(2)[0]}~{cmin(2)[1]}번.', 'делать · жить · любить · дом · время · друг · мама · сегодня'),
        ('생활 낱말', f'몸 상태·감정·사람 사이, 집 안팎과 거리, 먹을거리를 말하는 낱말. 구간에서 가장 넓습니다. {cmin(3)[0]}~{cmin(3)[1]}번.', 'чувствовать · помощь · чай · улица · неделя · ошибка · вино · станция'),
        ('장면 낱말', f'나이·몸·집 안처럼 장면마다 다른 낱말과 생각을 잇는 말. {cmin(4)[0]}~{cmin(4)[1]}번이라 한 편에 한두 번만 나옵니다.', 'кухня · возраст · взрослый · интерес · разумеется · огромный · жаловаться'),
        ('분야 낱말', f'주제에 들어가야 쓰는 낱말. {cmin(5)[0]}~{cmin(5)[1]}번뿐이라 순위가 우연에 가깝고, 옛 영화에서 온 낱말(барышня · моряк · пушка)이 섞여 있어 고를 때 걸러야 합니다.', 'концерт · радио · студент · весело · длинный · спасать · обмануть'),
    ]
    ftr = ''.join(f'<tr><th><span class="dot {c}"></span>{r[0]}</th><td class="tx"><b>{x[0]}</b></td><td class="tx">{x[1]}</td><td class="tx" lang="ru">{x[2]}</td></tr>' for r, c, x in zip(rows, CLS, feat))
    P = json.load(open(pops, encoding='utf-8'))
    ptr = ''
    for p in P['pops']:
        mark = ''
        ptr += f'<tr><th>{"전체 " if p["N"] == P["kept"] else "상위 "}{n0(p["N"])}{mark}</th><td>{"베트남어 방식" if p["m"] == "B" else "12월 1일 방식"}</td>' + ''.join(f'<td>{n0(e)}</td>' for e in p['ends']) + f'<td class="grp">{p["known"][5]}%</td><td>{p["lines"][5]}%</td></tr>'
    H.append(f'<section><h2>구간 — L0 · L1 · L2 · L3 · L4</h2>\n<div class="bars" style="margin-top:6px"><span class="lab">낱말 수</span><div class="bar">{bars}</div><span class="lab">덮는 몫</span><div class="bar">{bars2}</div></div>\n<div class="tw" style="margin-top:14px"><table><thead><tr><th>구간</th><th>빈도 순위</th><th>낱말 수</th><th>덮는 몫</th><th>전체 누적</th><th>낱말 100개당 %p</th><th class="grp">지금 회화 {n_ep}편에서 아는 낱말(누적)</th></tr></thead><tbody>{tr}</tbody></table></div><h2 style="margin-top:22px">구간별 특징</h2><div class="tw"><table><thead><tr><th>구간</th><th style="text-align:left">성격</th><th style="text-align:left">어떤 낱말인가</th><th style="text-align:left">보기</th></tr></thead><tbody>{ftr}</tbody></table></div>\n<p class="mut" style="margin-top:10px">L0는 L0A와 L0B 둘로 나뉩니다. 이 안에서 학습 범위는 1~{n0(l4)}위이고, 그 뒤는 학습범위 밖입니다.</p>\n<p class="mut" style="margin-top:6px">끊는 법: L0A · L0B는 전체의 55 · 60%. L1은 L0를 뺀 나머지의 55%. L2 · L3 · L4는 L0 · L1을 뺀 나머지의 60 · 70 · 80%(이탈리아어와 같은 방법). 100%로 놓는 것은 사람 이름 · 사전에 없는 말 · 감탄사를 뺀 원형 상위 2,500개입니다(대사 전체의 81.5%).</p>\n<h2 style="margin-top:22px">견줘 본 안 — 확정 전에 고른 것</h2><div class="tw"><table><thead><tr><th>100%로 놓는 낱말 수</th><th>끊는 법</th><th>L0A 끝</th><th>L0B 끝</th><th>L1 끝</th><th>L2 끝</th><th>L3 끝</th><th>L4 끝 = 배울 낱말</th><th class="grp">회화에서 아는 낱말</th><th>통째로 읽히는 줄</th></tr></thead><tbody>{ptr}</tbody></table></div>\n<p class="mut" style="margin-top:10px">100%로 놓는 낱말 수에 따라 끊기는 자리가 크게 달라집니다. 12월 1일 방식은 L2 · L3 · L4를 나머지의 60 · 70 · 80%에서 끊습니다. 회화 두 칸은 L4 끝까지 다 알 때의 값입니다. 이 표는 감탄사를 빼기 전 값입니다. 확정 값(감탄사를 뺀 상위 2,500 · 12월 1일 방식)은 63 · 87 · 466 · 1,205 · 1,432 · 1,713입니다.</p></section>')
    # ④ 그래프(가로축 3,000 낱말까지)
    pct = lambda cut, c: f'{n0(cut)}위 · {c:.0f}%'
    g1 = svg('L0 포함', f, 0, [a, b], ['c0', 'c1'], POP, pct)
    g2 = svg('L0 제외', f, b, [l1], ['c2'], POP, pct)
    g3 = svg('L0 · L1 제외', f, l1, [l2, l3, l4], ['c3', 'c5', 'c6'], POP, pct)
    leg = lambda items: '<div class="leg">' + ''.join(f'<span><span class="dot {c}"></span>{n}</span>' for c, n in items) + '</div>'
    H.append(f'<section><h2>그래프 1 — L0 포함, 전체 낱말로</h2><div class="fig">{g1}{leg([("c0", "L0A"), ("c1", "L0B"), ("c4", "그 뒤")])}</div>\n<p class="mut" style="margin-top:8px">세로는 전체 대사에서 차지하는 누적 몫입니다. 낱말 {b}개가 60%를 덮습니다.</p></section>')
    H.append(f'<section><h2>그래프 2 — L0 제외, {b + 1}위부터 남은 낱말로</h2><div class="fig">{g2}{leg([("c2", "L1"), ("c4", "그 뒤")])}</div>\n<p class="mut" style="margin-top:8px">L0가 덮는 60%를 빼고 남은 40%를 100%로 놓았습니다. 그 55%에 닿는 {n0(l1)}위가 L1의 끝입니다.</p></section>')
    H.append(f'<section><h2>그래프 3 — L0 · L1 제외, {n0(l1 + 1)}위부터 남은 낱말로</h2><div class="fig">{g3}{leg([("c3", "L2"), ("c5", "L3"), ("c6", "L4"), ("c4", "학습범위 밖")])}</div>\n<p class="mut" style="margin-top:8px">L0 · L1이 덮는 82%를 빼고 남은 18%를 100%로 놓았습니다. 60 · 70 · 80%에서 끊어 L2 · L3 · L4가 됩니다.</p></section>')
    # ⑤ 낱말 목록
    det, prev = '', 0
    for r, c in zip(rows, CLS):
        det += f'<details class="lv" data-from="{r[1]}" data-to="{r[2]}"><summary><span class="dot {c}"></span><b>{r[0]}</b><span class="sm">{n0(r[1])}~{n0(r[2])}위 · 학습 {n0(r[3])}개</span></summary></details>'
    out_n = len(full) - l4
    det += f'<details class="lv" data-from="{l4 + 1}" data-to="{l4 + 400}" data-x="1"><summary><span class="dot c4"></span><b>학습범위 밖</b><span class="sm">{n0(l4 + 1)}위~ · {n0(out_n)}개 · 지우지 않고 둠(앞 400개만 보임)</span></summary></details>'
    H.append(f'<section><h2>낱말 목록 — {n0(l4)}위가 기준</h2>\n<p class="mut">{n0(l4 + 1)}위부터는 「학습범위 밖」으로 두었습니다. 가르치지 않을 낱말을 고르는 일(○○로 제외)은 구간이 정해진 뒤에 합니다. 뜻이 비어 있는 낱말은 아직 뜻풀이를 만들지 않은 것입니다.</p>\n<div style="margin-top:14px" id="lists">{det}</div></section>')
    css = open(Path(__file__).with_name('progress_ru.css'), encoding='utf-8').read()
    js = """<script>
fetch('cliff_ru_words.json').then(r=>r.json()).then(ws=>{document.querySelectorAll('#lists details').forEach(d=>{d.addEventListener('toggle',()=>{if(!d.open||d.dataset.done)return;d.dataset.done=1;const a=+d.dataset.from,b=+d.dataset.to,x=d.dataset.x,u=document.createElement('ul');u.className='tiles';
u.innerHTML=ws.filter(w=>w[0]>=a&&w[0]<=b).map(w=>x?`<li class="x"><span class="rk">${w[0]}</span><span class="vi" lang="ru">${w[1]}</span></li>`:`<li><span class="rk">${w[0]}</span><span class="vi" lang="ru">${w[1]}</span><span class="rd"></span><span class="ko">${w[2]}</span></li>`).join('');d.appendChild(u)})})}).catch(()=>{document.getElementById('lists').insertAdjacentHTML('beforebegin','<p class="mut">낱말 목록을 불러오지 못했습니다. 페이지를 새로 고쳐 주세요.</p>')});
</script>"""
    out = Path(outdir); out.mkdir(parents=True, exist_ok=True)
    (out / 'index.html').write_text('<!DOCTYPE html>\n<html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">\n<title>러시아어 절벽구간과 진행률</title>\n<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400;500;700;900&family=Noto+Sans:wght@400;600&display=swap">\n<style>' + css + '</style></head><body><main>\n' + '\n'.join(H) + '\n</main>\n' + js + '\n</body></html>\n', encoding='utf-8')
    json.dump([[i + 1, w, ko.get(w, '')] for i, w in enumerate(full[:l4 + 400])], open(out / 'cliff_ru_words.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    if os.environ.get('MISSING_OUT'):   # 새 회화에 넣을 낱말: 그 레벨 학습 낱말 중 그 레벨까지 아직 안 나온 것(순위·뜻)
        json.dump({lv: [[rk[w], w, ko.get(w, '')] for w in lv_words[lv] if w not in seen_upto[lv]] for lv in (1, 2, 3)},
                  open(os.environ['MISSING_OUT'], 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    print('끝 순위', E, '회화 분류', cnt_lv, '아는 낱말 누적', known_cum)
    for lv in range(5):
        ws = lv_words[lv]; print(' L%d 학습 %d · 만나는 %d · 어디든 %d' % (lv, len(ws), sum(w in seen_upto[lv] for w in ws), sum(w in seen_any for w in ws)))


if __name__ == '__main__':
    main(*sys.argv[1:4])
