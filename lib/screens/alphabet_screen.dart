import 'dart:async';

import '../services/achievements.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import '../core/tr_text.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/embed_env.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../services/cliff_data.dart';
import '../services/cyrillic_hangul.dart';
import '../services/cyrillic_phonetics.dart';
import '../services/tts_service.dart';
import '../widgets/cyrillic_sound_sheet.dart' show VowelCompareChart, ArticulationDiagram, speakLetter;

/// 키릴 문자와 발음 — 베트남어앱 「글자와 발음」 구조(2026-12-03 주간 점검 2-14).
/// ① 맨 위 단계 탭 ② 글자 띠(고르면 바로 소리) ③ 머리 칸(글자 · 이름 + IPA + 스피커) ④ 세 칸(큰 글자 · 작은 글자 · 한글로)
/// ⑤ 「이렇게 읽어요」 ⑥ 입 단면 조음도(소리 나는 곳에 빨간 점, 모음은 혀가 가장 높은 곳 + 러시아어·한국어 모음 위치)
/// ⑦ 예시 낱말 = 절벽 L0·L1 낱말(1~460위) 중 그 글자가 든 것 ⑧ 맨 아래 고정 한 줄.
/// 차례: 영어 글자와 같은 꼴·같은 소리 5 → 같은 꼴·다른 소리 7 → 새 글자 19 → 부호 2 + 읽기 규칙.
/// 조음도 = `assets/images/sagittal/`(CC0 공개 그림, 베트남어앱과 같은 판). 딱 맞는 그림이 없는 소리는 가장 가까운 그림을 쓰고 그렇게 적는다.
class AlphabetScreen extends StatefulWidget {
  const AlphabetScreen({super.key});

  /// 테스트에서 소리를 끈다.
  @visibleForTesting
  static bool muted = false;

  @override
  State<AlphabetScreen> createState() => _AlphabetScreenState();
}

/// 단계(번호, 이름, 글자들, 맨 아래 한 줄). 4단계 끝에 읽기 규칙([kRules])이 붙는다.
const kAlphaSteps = <(int, String, String, String)>[
  (1, '같은 꼴·같은 소리', 'АКМОТ', '영어 글자와 모양도 소리도 거의 같은 다섯 글자부터 시작해요.'),
  (2, '같은 꼴·다른 소리', 'ВЕНРСУХ', '영어 글자처럼 보이지만 소리가 달라요 — В [v] · Е [je] · Н [n] · Р [r] · С [s] · У [u] · Х [x].'),
  (3, '새 글자', 'БГДЁЖЗИЙЛПФЦЧШЩЫЭЮЯ', '처음 보는 모양의 글자예요. 모음 짝(а–я · э–е · о–ё · у–ю · ы–и)을 함께 익혀요.'),
  (4, '부호·읽기 규칙', 'ЪЬ', '소리 없는 부호 둘과 읽는 법을 바꾸는 규칙이에요. 강세 없는 о 는 「아」로 읽어요.'),
];

/// 단계의 칸들(글자 → 규칙 차례).
List<CyrLetter> alphaUnits(int step) {
  final s = kAlphaSteps.firstWhere((x) => x.$1 == step);
  final by = {for (final l in kLetters) l.upper: l};
  return [for (final c in s.$3.split('')) by[c]!, if (step == kAlphaSteps.last.$1) ...kRules];
}


/// 글자 → 입 단면 그림(assets/images/sagittal/<이름>.svg) · 가장 가까운 소리의 그림이면 true.
const kSagittal = <String, (String, bool)>{
  'А': ('a_vowel', false), 'Я': ('a_vowel', false), 'Э': ('eh_vowel', false), 'Е': ('eh_vowel', false),
  'И': ('i_vowel', false), 'У': ('u', false), 'Ю': ('u', false),
  'Ы': ('ih_vowel', true), 'О': ('uh_vowel', true), 'Ё': ('uh_vowel', true),
  'Б': ('b', false), 'П': ('p', false), 'М': ('m', false), 'В': ('v', false), 'Ф': ('f', false),
  'Д': ('d', false), 'Т': ('t', false), 'Н': ('n', false), 'З': ('z_laminal', false), 'С': ('s_laminal', false),
  'Г': ('g', false), 'К': ('k', false), 'Х': ('x', false),
  'Л': ('d', true), 'Р': ('d', true), 'Ц': ('t', true), 'Ж': ('sh_apical', true), 'Ш': ('sh_apical', true),
  'Ч': ('c', true), 'Щ': ('j_fric', true), 'Й': ('j_fric', true), 'Ь': ('j_fric', true),
};

class _AlphabetScreenState extends State<AlphabetScreen> {
  int _step = 1;
  int _i = 0;
  bool _touched = false; // 사용자가 무언가 눌렀으면 자동 재생을 하지 않는다
  Timer? _auto;
  List<CliffWord> _words = const [];
  int _l1End = CliffBands.fallback.ends[1];

  @override
  void initState() {
    super.initState();
    _load();
    // 처음 열면 1초 뒤 첫 글자를 읽어 준다(베트남어앱과 같게)
    _auto = Timer(const Duration(seconds: 1), () {
      if (mounted && !_touched) _play(alphaUnits(_step).first, auto: true);
    });
  }

  Future<void> _load() async {
    try {
      final b = await CliffData.bands();
      final w = await CliffData.words();
      if (mounted) {
        setState(() {
          _l1End = b.ends[1];
          _words = w;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _auto?.cancel();
    TtsService.instance.stop();
    super.dispose();
  }

  void _play(CyrLetter l, {bool auto = false}) {
    if (!auto) _touched = true;
    Achieve.mark('alpha', l.upper); // 들어 본 칸 — 달성률
    if (!AlphabetScreen.muted) speakLetter(l);
  }

  void _say(String word) {
    _touched = true;
    if (!AlphabetScreen.muted) TtsService.instance.speak(word.replaceAll('́', ''));
  }

  /// 그 글자가 든 L0·L1 낱말 — 그 글자로 시작하는 낱말 먼저, 다음은 순위 차례. 최대 12개.
  List<CliffWord> _examples(CyrLetter l) => alphaExamples(l, _words, _l1End);

  @override
  Widget build(BuildContext context) {
    final units = alphaUnits(_step);
    final l = units[_i.clamp(0, units.length - 1)];
    final step = kAlphaSteps.firstWhere((s) => s.$1 == _step);
    final isRule = l.kind == LetterKind.rule;
    return Scaffold(
      backgroundColor: AppColors.washiDeep,
      appBar: AppBar(title: Text(tr('키릴 문자와 발음'), style: const TextStyle(fontWeight: FontWeight.w800))),
      body: SafeArea(
        top: false,
        child: Column(children: [
          _stepTabs(),
          _letterBar(units),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
              children: [
                _header(l),
                const SizedBox(height: 12),
                if (!isRule) ...[_cells(l), const SizedBox(height: 12)],
                _usage(l),
                if (!isRule && (kSagittal[l.upper] != null || l.place != Place.none || l.ru != null)) ...[
                  const SizedBox(height: 12),
                  _picture(l),
                ],
                const SizedBox(height: 12),
                _exampleBox(l),
              ],
            ),
          ),
          _note(tr(step.$4)),
        ]),
      ),
    );
  }

  Widget _stepTabs() => Container(
        color: AppColors.washi,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
        child: Row(children: [
          for (final (id, label, _, _) in kAlphaSteps)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: InkWell(
                  key: ValueKey('alpha-step-$id'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() {
                    _step = id;
                    _i = 0;
                  }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 3),
                    decoration: BoxDecoration(
                      color: _step == id ? AppColors.beni.withValues(alpha: 0.1) : AppColors.washiDeep,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _step == id ? AppColors.beni : AppColors.line, width: _step == id ? 1.6 : 1),
                    ),
                    child: Column(children: [
                      Text(trf('{0}단계', [id]), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _step == id ? AppColors.beniDeep : AppColors.muted)),
                      Text(tr(label), maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _step == id ? AppColors.beniDeep : AppColors.sumiLight)),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      );

  Widget _letterBar(List<CyrLetter> units) => Container(
        height: 84,
        color: AppColors.washi,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          itemCount: units.length,
          // 부호와 규칙 사이는 띄운다
          separatorBuilder: (_, i) => SizedBox(width: units[i].kind != LetterKind.rule && units[i + 1].kind == LetterKind.rule ? 22 : 8),
          itemBuilder: (_, i) {
            final on = i == _i, u = units[i], rule = u.kind == LetterKind.rule;
            return GestureDetector(
              key: ValueKey('alpha-pick-${u.upper}'),
              onTap: () {
                setState(() => _i = i);
                _play(u);
              },
              child: Container(
                width: rule ? null : 56,
                constraints: const BoxConstraints(minWidth: 56),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? AppColors.beni : AppColors.washi,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.beni.withValues(alpha: on ? 1 : 0.35), width: on ? 2 : 1.2),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: FittedBox(
                    child: Text(rule ? u.upper : '${u.upper}${u.lower}',
                        style: TextStyle(fontSize: rule ? 16 : 26, fontWeight: FontWeight.bold, color: on ? Colors.white : AppColors.beni)),
                  ),
                ),
              ),
            );
          },
        ),
      );

  Widget _header(CyrLetter l) {
    final rule = l.kind == LetterKind.rule;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.beni.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.beni.withValues(alpha: 0.3), width: 1.2),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(rule ? '${l.upper} · ${l.example}' : '${l.upper} ${l.lower} · ${l.name} · ${l.lat}',
                key: const ValueKey('alpha-head'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.beniDeep)),
            const SizedBox(height: 2),
            Text('IPA [${l.ipa}]${!rule && l.pair.isNotEmpty ? ' · ${trf('짝: {0}', [l.pair])}' : ''}',
                style: const TextStyle(fontSize: 12.5, color: AppColors.sumiLight)),
          ]),
        ),
        IconButton(icon: const Icon(Icons.volume_up_rounded), color: AppColors.beni, tooltip: tr('발음 듣기'), onPressed: () => _play(l)),
      ]),
    );
  }

  Widget _cells(CyrLetter l) {
    const h = 100.0;
    final ko = kCyrHangul[l.upper] ?? '';
    return Row(children: [
      Expanded(child: _cell(tr('큰 글자'), l.upper, h)),
      const SizedBox(width: 8),
      Expanded(child: _cell(tr('작은 글자'), l.lower, h)),
      // 한글 독음 칸은 한국어 화면에서만(NOTICES 12-10 10:45)
      if (UiLang.code == 'ko') ...[
        const SizedBox(width: 8),
        Expanded(child: _cell(tr('한글로'), ko, h, small: ko.length > 2, raw: true)),
      ],
    ]);
  }

  Widget _cell(String label, String text, double height, {bool small = false, bool raw = false}) => Container(
        height: height,
        decoration: BoxDecoration(
          color: AppColors.washi,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.muted.withValues(alpha: 0.3), width: 1.2),
        ),
        child: Stack(children: [
          Positioned(top: 6, right: 8, child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.muted))),
          Center(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 4),
              child: FittedBox(
                  child: raw
                      ? m.Text(text, style: TextStyle(fontSize: small ? 24 : 40, fontWeight: FontWeight.bold, color: AppColors.sumi, height: 1.1))
                      : Text(text, style: TextStyle(fontSize: small ? 24 : 40, fontWeight: FontWeight.bold, color: AppColors.sumi, height: 1.1))),
            ),
          ),
        ]),
      );

  /// 「이렇게 읽어요」 — 입 모양 · 한국어와 비교(설명은 학습 내용, 앱이 자체 작성).
  Widget _usage(CyrLetter l) {
    final lines = [l.placeText, if (l.korSim.isNotEmpty && l.korSim != '없음' && (UiLang.code == 'ko' || !onlyHangul(l.korSim))) trf('비슷한 소리: {0}', [tr(l.korSim)]), l.korDiff];
    return _box(Icons.lightbulb_outline, tr('이렇게 읽어요'), [
      for (final s in lines)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('• ', style: TextStyle(fontSize: 13, color: AppColors.sumi)),
            Expanded(child: Text(s, style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.sumi, fontWeight: s == l.placeText ? FontWeight.w700 : FontWeight.w400))),
          ]),
        ),
    ]);
  }

  // 소리 나는 곳 — 그림 좌표(가로 173 × 세로 245, 뒤집기 전 = 오른쪽이 입술). 베트남어앱 좌표 + 러시아어의 이(齒) 뒤·잇몸 뒤.
  static const _spot = {
    Place.lips: Offset(159, 137),
    Place.labiodental: Offset(154, 140),
    Place.dental: Offset(148, 131),
    Place.alveolar: Offset(143, 127),
    Place.postalveolar: Offset(136, 122),
    Place.palatal: Offset(124, 119),
    Place.velar: Offset(104, 124),
  };

  // 모음 그림마다 혀가 가장 높이 올라간 곳
  static const _vowelTop = {
    'a_vowel': Offset(120, 135), 'eh_vowel': Offset(127, 130), 'i_vowel': Offset(131, 125), 'u': Offset(108, 126),
    'ih_vowel': Offset(128, 127), 'uh_vowel': Offset(112, 131), 'neutral': Offset(118, 131),
  };

  static const _placeKo = {
    Place.lips: '두 입술',
    Place.labiodental: '윗니 + 아랫입술',
    Place.dental: '혀끝 + 윗니 뒤',
    Place.alveolar: '혀끝 + 윗잇몸',
    Place.postalveolar: '혀끝 + 잇몸 뒤',
    Place.palatal: '혓바닥 + 센입천장',
    Place.velar: '혀 뒤 + 여린입천장',
  };

  /// 옆얼굴 그림 — 얼굴이 왼쪽을 보게 뒤집고, 분홍 = 혀, 빨간 점 = 소리 나는 곳(모음은 혀가 가장 높은 곳).
  Widget _face(String svg, Offset? spot) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 170),
        child: AspectRatio(
          aspectRatio: 173 / 245,
          child: Transform.flip(
            flipX: true,
            child: LayoutBuilder(
              builder: (context, c) => Stack(children: [
                Positioned.fill(child: SvgPicture.asset(assetPath('assets/images/sagittal/$svg.svg'), key: ValueKey('sagittal-$svg'), fit: BoxFit.contain)),
                if (spot != null)
                  Positioned(
                    left: spot.dx / 173 * c.maxWidth - 8,
                    top: spot.dy / 245 * c.maxHeight - 8,
                    child: Container(
                      key: const ValueKey('artic-spot'),
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFE5282D),
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: const [BoxShadow(color: Color(0x66E5282D), blurRadius: 6, spreadRadius: 2)],
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      );

  Widget _picture(CyrLetter l) {
    final vowel = l.isVowel;
    final sg = kSagittal[l.upper];
    final spot = sg == null ? null : (vowel ? _vowelTop[sg.$1] : _spot[l.place]);
    const cap = TextStyle(fontSize: 11.5, color: AppColors.muted);
    final where = _placeKo[l.place];
    return _box(Icons.place_outlined, vowel ? tr('입 모양과 혀의 자리') : (where == null ? tr('소리 나는 곳') : '${tr('소리 나는 곳')} · ${tr(where)}'), [
      if (sg != null) ...[
        Center(child: _face(sg.$1, spot)),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Center(
            child: Text(
              '${vowel ? tr('분홍 = 혀 · 빨간 점 = 혀가 가장 높은 곳') : tr('분홍 = 혀 · 빨간 점 = 소리 나는 곳')}${sg.$2 ? ' · ${tr('가장 가까운 소리의 그림')}' : ''}',
              key: const ValueKey('alpha-pic-cap'),
              textAlign: TextAlign.center,
              style: cap,
            ),
          ),
        ),
      ] else if (l.place != Place.none)
        Center(child: ArticulationDiagram(active: l.place, color: AppColors.beni)),
      if (l.ru != null) ...[
        const SizedBox(height: 10),
        Text(tr('모음 위치 — 러시아어 vs 한국어'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.sumiLight)),
        const SizedBox(height: 4),
        VowelCompareChart(ru: l.ru!, ko: l.ko),
      ],
    ]);
  }

  Widget _exampleBox(CyrLetter l) {
    final ex = l.kind == LetterKind.rule ? const <CliffWord>[] : _examples(l);
    // 절벽 낱말에 없으면(규칙·드문 글자) 그 칸의 예시 낱말
    final own = [for (final w in l.example.split(RegExp(r',\s*'))) if (w.trim().isNotEmpty) w.trim()];
    return _box(Icons.volume_up_outlined, ex.isEmpty ? tr('예시 낱말 · 누르면 읽어 줘요') : trf('예시 낱말 {0}개 · L0·L1 · 누르면 읽어 줘요', [ex.length]), [
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (ex.isEmpty)
          for (final w in own) _chip(w, w == own.first ? l.exampleKo : '', key: ValueKey('alpha-ex-$w'))
        else
          for (final w in ex) _chip(w.stressed.isNotEmpty ? w.stressed : w.word, UiLang.trWord(w.ko), key: ValueKey('alpha-ex-${w.word}')),
      ]),
    ]);
  }

  Widget _chip(String word, String ko, {Key? key}) => InkWell(
        key: key,
        borderRadius: BorderRadius.circular(10),
        onTap: () => _say(word),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 160),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: AppColors.washiDeep, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.line)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(word, maxLines: 1, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.sumi))),
            if (ko.isNotEmpty) Text(ko, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: AppColors.sumiLight)),
          ]),
        ),
      );

  Widget _box(IconData icon, String title, List<Widget> children) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.washi,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.beni.withValues(alpha: 0.25), width: 1.2),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 16, color: AppColors.beni),
            const SizedBox(width: 6),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.beniDeep))),
          ]),
          const SizedBox(height: 8),
          ...children,
        ]),
      );

  Widget _note(String text) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        color: AppColors.gualdaBright.withValues(alpha: 0.6),
        child: Text(text, key: const ValueKey('alpha-note'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: AppColors.sumi, fontWeight: FontWeight.w600, height: 1.4)),
      );
}

/// 그 글자가 든 L0·L1 낱말(순위 [cap] 까지, 제외 낱말 빼고) — 그 글자로 시작하는 낱말 먼저, 다음은 순위 차례. 최대 [max]개.
/// е 는 ё 와 따로 센다(낱말 목록은 ё 를 적는다).
List<CliffWord> alphaExamples(CyrLetter l, List<CliffWord> words, int cap, {int max = 12}) {
  final c = l.lower;
  if (c.isEmpty) return const [];
  final pool = [for (final w in words) if (w.rank <= cap && w.x == null && w.ko.isNotEmpty && w.word.toLowerCase().contains(c)) w];
  final first = [for (final w in pool) if (w.word.toLowerCase().startsWith(c)) w];
  final rest = [for (final w in pool) if (!w.word.toLowerCase().startsWith(c)) w];
  return [...first, ...rest].take(max).toList();
}
