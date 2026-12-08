import 'dart:convert';

import '../core/level_label.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import '../core/tr_text.dart';

import '../core/l10n.dart';
import '../core/platform.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../services/cliff_data.dart';
import '../services/ko_reading.dart';
import '../services/tts_service.dart';
import '../core/pane.dart';
import 'word_quiz_screen.dart';
import '../services/script_sync.dart';

/// 절벽 단어 — 절벽구간(사용자 12-03 확정) L0~L4 낱말(끝 = levels_ru.json `cap`)을 **20어 안팎 단원**으로, 낱말은 **네모 타일**로 보인다.
/// L0 은 하나(옛 L0A·L0B 를 합침, 사용자 12-03). 학습 범위 뒤는 「학습범위 밖」 칩에서만 보이고 지우지 않는다.
/// 타일 낱말은 강세 부호(U+0301)를 붙여 보이고, 앱바 단추로 끈다([CliffStressPrefs], 기본 켬).
/// 자료 = `assets/data/cliff/words_ru.json`·`levels_ru.json`(tools/cliff_json_ru.py) — 서버 원고(ScriptSync)로도 받는다.
/// 내부 키 R1(L0)·R3~R6(L1~L4) · X(범위 밖) · C(회화 단어) — 옛 키 그대로, 화면 이름은 [cliffLabel].
/// 「회화 단어 포함」이면 assets/data/freq/conv_words_ru.json 의 단어가 「회화」 구간으로 뒤에 붙는다.
class WordFreqScreen extends StatefulWidget {
  const WordFreqScreen({super.key});

  @override
  State<WordFreqScreen> createState() => _WordFreqScreenState();
}

const int kUnit = 20;

/// 절벽 단어 타일의 강세 부호 표시/숨김 — Prefs(ru_ 접두) 에 둔다. 기본 표시.
class CliffStressPrefs {
  CliffStressPrefs._();

  static const _key = 'cliff_show_stress';
  static final ValueNotifier<bool> show = ValueNotifier<bool>(true);

  static Future<void> load() async {
    final p = await Prefs.getInstance();
    show.value = p.getBool(_key) ?? true;
  }

  static Future<void> toggle() async {
    show.value = !show.value;
    final p = await Prefs.getInstance();
    await p.setBool(_key, show.value);
  }
}

/// 앱바용 강세 부호 표시/숨김 단추 — 한글독음 단추([KoReadingToggleAction])와 같은 꼴.
class CliffStressToggleAction extends StatelessWidget {
  const CliffStressToggleAction({super.key});

  @override
  Widget build(BuildContext context) {
    final base = IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface;
    return ValueListenableBuilder<bool>(
      valueListenable: CliffStressPrefs.show,
      builder: (context, on, _) {
        final color = on ? base : base.withValues(alpha: 0.35);
        return IconButton(
          key: const ValueKey('cliff-stress-toggle'),
          tooltip: on ? tr('강세 부호 표시 — 탭하면 숨김') : tr('강세 부호 숨김 — 탭하면 표시'),
          onPressed: CliffStressPrefs.toggle,
          icon: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(border: Border.all(color: color, width: 1.2), borderRadius: BorderRadius.circular(6)),
            child: Text('а\u0301',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color, decoration: on ? null : TextDecoration.lineThrough)),
          ),
        );
      },
    );
  }
}

const _regionColors = {
  'R1': AppColors.beni,
  'R3': AppColors.kinDeep,
  'R4': AppColors.matcha,
  'R5': AppColors.oliva,
  'R6': AppColors.er,
  kCliffOut: AppColors.muted,
  'C': AppColors.ai,
};

/// 칩·묶음 머리의 단계(L0~L4·X·C).
String _bandOf(String region) => region.startsWith('R') ? cliffLabel(region) : region;

String _n(int v) => v.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

/// 단원 — 같은 단계의 낱말을 20개 안팎으로 고르게 나눈 것.
class CliffUnit {
  final String region;
  final List<WordEntry> words;
  const CliffUnit(this.region, this.words);
}

List<CliffUnit> cliffUnits(List<WordEntry> words) {
  final out = <CliffUnit>[];
  final by = <String, List<WordEntry>>{};
  for (final w in words) {
    (by[w.region] ??= []).add(w);
  }
  for (final e in by.entries) {
    final list = e.value;
    final n = (list.length / kUnit).ceil(), per = (list.length / n).ceil();
    for (var i = 0; i < n; i++) {
      final part = list.sublist(i * per, ((i + 1) * per).clamp(0, list.length));
      if (part.isNotEmpty) out.add(CliffUnit(e.key, part));
    }
  }
  return out;
}

class _WordFreqScreenState extends State<WordFreqScreen> {
  List<WordEntry> _words = [];
  List<WordEntry> _conv = [];
  CliffBands _bands = CliffBands.fallback;
  bool _loading = true;
  bool _withConv = false;
  String _filter = 'ALL';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await CliffStressPrefs.load();
    final bands = await CliffData.bands();
    final entries = <WordEntry>[];
    try {
      for (final w in await CliffData.words()) {
        entries.add(WordEntry(rank: w.rank, word: w.word, region: w.x != null ? kCliffOut : bands.regionOf(w.rank), ko: w.ko, reading: w.reading, stressed: w.stressed));
      }
    } catch (_) {}
    final conv = <WordEntry>[];
    try {
      final j = json.decode(await ScriptSync.instance.loadAsset('assets/data/freq/conv_words_ru.json')) as Map<String, dynamic>;
      var n = 0;
      for (final w in (j['words'] as List).cast<Map<String, dynamic>>()) {
        n++;
        conv.add(WordEntry(rank: n, word: w['word'] as String, region: 'C', ko: (w['ko'] as String?) ?? ''));
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _bands = bands;
      _words = entries;
      _conv = conv;
      _loading = false;
    });
  }

  /// 칩: 전체(L0~L4) · L0 · L1 · L2 · L3 · L4 · 학습범위 밖 · (회화).
  Map<String, (String, Color)> get _chips {
    final m = <String, (String, Color)>{'ALL': (tr('전체'), AppColors.sumi)};
    for (final r in CliffBands.keys) {
      final (a, b) = _bands.rangeOf(r);
      m[_bandOf(r)] = ('${cliffLabel(r)} · ${_n(a)}-${_n(b)}', _regionColors[r]!);
    }
    m[kCliffOut] = (trf('{0} · {1}위~', [tr('학습범위 밖'), _n(_bands.cap + 1)]), _regionColors[kCliffOut]!);
    if (_withConv) m['C'] = (tr('회화'), _regionColors['C']!);
    return m;
  }

  List<WordEntry> get _shown {
    final pool = _withConv ? [..._words, ..._conv] : _words;
    if (_filter == 'ALL') return pool.where((w) => w.region != kCliffOut).toList();
    return pool.where((w) => _bandOf(w.region) == _filter).toList();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    final units = cliffUnits(shown);
    final chips = _chips;
    final teach = [for (final w in _words) if (w.region != kCliffOut && w.ko.isNotEmpty) w];

    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr('절벽 단어'), style: const TextStyle(color: AppColors.sumi, fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(trf('빈도 {0}위 · {1}어 단원 · 탭하면 발음', [_n(_bands.cap), kUnit]),
                style: const TextStyle(color: AppColors.sumiLight, fontSize: 10, letterSpacing: 1)),
          ],
        ),
        actions: const [CliffStressToggleAction(), KoReadingToggleAction()],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.beni))
          : Column(
              children: [
                Container(
                  color: AppColors.washiDeep,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          _ModeButton(
                              label: tr('절벽구간 단어만'),
                              selected: !_withConv,
                              onTap: () => setState(() {
                                    _withConv = false;
                                    if (_filter == 'C') _filter = 'ALL';
                                  })),
                          const SizedBox(width: 8),
                          _ModeButton(label: trf('회화 단어 포함 (+{0})', [_conv.length]), selected: _withConv, onTap: () => setState(() => _withConv = true)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (final st in wordQuizStages(_bands)) ...[
                            if (st.$2 != _bands.ends.first) const SizedBox(width: 6),
                            Expanded(
                              child: OutlinedButton(
                                key: ValueKey('wq-stage-${st.$2}'),
                                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 6), visualDensity: VisualDensity.compact),
                                onPressed: () => openPane(
                                    context,
                                    (_) => WordQuizScreen(
                                        title: tr(st.$1.split(' · ').first),
                                        words: [for (final w in teach) if (w.rank <= st.$2) WQWord(w.word, w.ko, w.rank)])),
                                child: Text('📝 ${tr(st.$1.split(' · ').first)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 32,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: chips.entries.map((e) {
                            final selected = _filter == e.key;
                            final (label, color) = e.value;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: GestureDetector(
                                key: ValueKey('cliff-chip-${e.key}'),
                                onTap: () => setState(() => _filter = e.key),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: selected ? color : AppColors.washi,
                                    border: Border.all(color: color, width: selected ? 1.5 : 0.8),
                                  ),
                                  child: Text(label,
                                      style: TextStyle(color: selected ? AppColors.washi : color, fontWeight: FontWeight.w700, fontSize: 12)),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: units.isEmpty
                      ? Center(child: Text(tr('단어 목록 준비 중'), style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)))
                      : ListView.builder(
                          padding: EdgeInsets.fromLTRB(12, 8, 12, 16 + bottomInset(context)),
                          itemCount: units.length,
                          itemBuilder: (context, i) {
                            final u = units[i];
                            final block = _UnitBlock(index: i + 1, unit: u);
                            if (i > 0 && _bandOf(units[i - 1].region) == _bandOf(u.region)) return block;
                            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_BandHead(region: u.region, shown: shown), block]);
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

/// 단계 머리줄 — 「L0 · 1~86위 · 86낱말」, 범위 밖은 지우지 않고 둔다는 말.
class _BandHead extends StatelessWidget {
  final String region;
  final List<WordEntry> shown;
  const _BandHead({required this.region, required this.shown});

  @override
  Widget build(BuildContext context) {
    final band = _bandOf(region);
    final inB = shown.where((w) => _bandOf(w.region) == band).toList();
    final color = _regionColors[region] ?? AppColors.sumi;
    final name = region == 'C' ? tr('회화') : (region == kCliffOut ? tr('학습범위 밖') : band);
    final range = region == 'C'
        ? trf('{0}낱말', [inB.length])
        : trf('{0}~{1}위 · {2}낱말', [_n(inB.first.rank), _n(inB.last.rank), _n(inB.length)]);
    String? note;
    if (region == kCliffOut) {
      note = tr('가르치지 않지만 지우지 않고 둔 낱말');
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 10, 2, 6),
      child: Row(children: [
        Container(
          key: ValueKey('cliff-band-$band'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
          child: Text(name, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w900)),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(note == null ? range : '$range · $note',
              maxLines: 2, style: const TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}

class _ModeButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _ModeButton({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? AppColors.sumi : AppColors.washi,
              border: Border.all(color: selected ? AppColors.sumi : AppColors.line),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(label, style: TextStyle(color: selected ? AppColors.washi : AppColors.sumi, fontWeight: FontWeight.w700, fontSize: 12)),
          ),
        ),
      );
}

/// 한 단원 = 20어 안팎. 머리줄(단원 번호·순위 범위·구간) + 네모 타일 격자.
class _UnitBlock extends StatelessWidget {
  final int index;
  final CliffUnit unit;
  const _UnitBlock({required this.index, required this.unit});

  @override
  Widget build(BuildContext context) {
    final words = unit.words;
    final first = words.first;
    final last = words.last;
    final color = _regionColors[unit.region] ?? AppColors.sumi;
    final conv = unit.region == 'C';
    final range = conv ? trf('회화 {0}-{1}', [first.rank, last.rank]) : '#${first.rank}-${last.rank}';
    final badge = conv ? tr('회화') : (unit.region == kCliffOut ? tr('학습범위 밖') : CliffData.label(unit.region));
    final cols = (MediaQuery.sizeOf(context).width / 112).floor().clamp(3, 8);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
            child: Row(
              children: [
                Text(trf('{0}단원', [index]), style: const TextStyle(color: AppColors.sumi, fontSize: 14, fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
                Text(range, style: const TextStyle(color: AppColors.sumiLight, fontSize: 11)),
                const Spacer(),
                Container(
                  key: ValueKey('cliff-unit-badge-$index'),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
                  child: Text(badge, style: const TextStyle(color: AppColors.washi, fontSize: 10, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, mainAxisSpacing: 6, crossAxisSpacing: 6),
            itemCount: words.length,
            itemBuilder: (context, i) => _WordTile(w: words[i], color: color),
          ),
        ],
      ),
    );
  }
}

/// 네모 타일 — 순위 · 단어 · 뜻. 탭하면 발음.
class _WordTile extends StatelessWidget {
  final WordEntry w;
  final Color color;
  const _WordTile({required this.w, required this.color});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => TtsService.instance.speak(w.word),
      child: Container(
        decoration: BoxDecoration(color: AppColors.washi, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.all(6),
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(w.region == 'C' ? tr('회화') : '#${w.rank}', style: TextStyle(fontSize: 9, color: color, fontWeight: FontWeight.w800)),
            ),
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: CliffStressPrefs.show,
                    builder: (context, stress, _) => Text(stress && w.stressed.isNotEmpty ? w.stressed : w.word,
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: w.region == kCliffOut ? AppColors.muted : AppColors.sumi)),
                  ),
                ),
              ),
            ),
            if (w.reading.isNotEmpty)
              ValueListenableBuilder<bool>(
                valueListenable: KoReadingPrefs.show,
                builder: (context, on, _) => on && KoReadingPrefs.available
                    ? m.Text(w.reading, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.beniDeep))
                    : const SizedBox.shrink(),
              ),
            if (w.ko.isNotEmpty)
              Text(UiLang.trWord(w.ko), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 10, color: AppColors.sumiLight)),
          ],
        ),
      ),
    );
  }
}

class WordEntry {
  final int rank;
  final String word;
  final String region; // R1(L0)·R3~R6(L1~L4) · X(학습범위 밖) · C(회화 단어)
  final String ko;
  final String reading; // 한글 독음(강세를 아는 낱말만, 없으면 빈 글자)
  final String stressed; // 강세 부호 붙인 꼴(한 음절·ё 낱말은 빈 글자)
  WordEntry({required this.rank, required this.word, required this.region, required this.ko, this.reading = '', this.stressed = ''});
}
