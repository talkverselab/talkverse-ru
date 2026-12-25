import 'dart:convert';

import '../services/content_sync.dart';
import 'package:flutter/material.dart' hide Text;
import '../core/tr_text.dart';

import '../core/l10n.dart';
import '../core/pane.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../services/art_service.dart';
import '../services/cliff_data.dart';
import '../services/ko_reading.dart';
import '../services/script_sync.dart';
import '../services/tts_service.dart';
import 'keyboard_practice_screen.dart';
import 'word_flashcard_screen.dart';

/// 부록 — 정규과정 밖의 자료 모음(베트남어앱 2026-12-03 부록 구조, 주간 점검 2-13). 배우기 맨 아래 「부록」에서 연다.
/// ① 생활 낱말 그림 카드 — 이 앱이 고른 생활 주제의 이름씨(절벽 L0~L2, 그림이 있는 낱말) ② 키보드 연습(ЙЦУКЕН).
class AppendixScreen extends StatelessWidget {
  const AppendixScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.washiDeep,
        appBar: AppBar(title: Text(tr('부록'))),
        body: ListView(padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context)), children: [
          _tile(context, '🖼️', tr('생활 낱말 그림 카드'), tr('사람·몸·집·음식·도시·자연·시간·일·동물 · 주제별 그림 카드와 플래시카드'),
              const ValueKey('appendix-pictures'), (_) => const PictureWordsScreen()),
          const SizedBox(height: 10),
          _tile(context, '⌨️', tr('키보드 연습'), tr('러시아어 자판(ЙЦУКЕН) · L0 문장 따라 쓰기'),
              const ValueKey('appendix-keyboard'), (_) => const KeyboardPracticeScreen()),
        ]),
      );

  Widget _tile(BuildContext context, String emoji, String title, String sub, Key key, WidgetBuilder to) => Material(
        color: AppColors.washi,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.line)),
        child: ListTile(
          key: key,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          leading: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.beni.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
            child: Text(emoji, style: const TextStyle(fontSize: 22)),
          ),
          title: Text(title, style: const TextStyle(color: AppColors.sumi, fontSize: 15.5, fontWeight: FontWeight.w800)),
          subtitle: Text(sub, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
          trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
          onTap: () => openPane(context, to),
        ),
      );
}

/// 그림 카드 한 장의 낱말.
class PicWord {
  final int rank;
  final String word, stressed, reading, ko;
  const PicWord(this.rank, this.word, this.stressed, this.reading, this.ko);
  String get shown => stressed.isNotEmpty ? stressed : word;
}

/// 주제 하나 — 낱말 목록.
class PicUnit {
  final String id, emoji;
  final List<PicWord> words;
  const PicUnit(this.id, this.emoji, this.words);
}

/// 자료 `wordsets/picture_ru.json`(tools/picture_words_ru.py) — 낱말만 적혀 있고 뜻·독음·강세는 절벽 낱말에서 붙인다.
class PictureWords {
  static const asset = 'wordsets/picture_ru.json';

  /// 주제 이름(화면 문구).
  static const titles = {
    'people': '사람·가족',
    'body': '몸',
    'home': '집·물건',
    'food': '음식',
    'town': '도시·교통',
    'nature': '자연·날씨',
    'time': '시간·때',
    'work': '일·배움',
    'animals': '동물',
  };

  static List<PicUnit> parse(String raw, List<CliffWord> cliff) {
    final by = {for (final w in cliff) w.word: w};
    return [
      for (final u in ((jsonDecode(raw) as Map<String, dynamic>)['units'] as List).cast<Map<String, dynamic>>())
        PicUnit(u['id'] as String, u['emoji'] as String? ?? '', [
          for (final w in (u['words'] as List).cast<String>())
            if (by[w] case final c? when c.ko.isNotEmpty) PicWord(c.rank, c.word, c.stressed, c.reading, UiLang.trWord(c.ko)),
        ]),
    ];
  }

  static Future<List<PicUnit>> load() async => parse(await ScriptSync.instance.load(asset), await CliffData.words());
}

/// 생활 낱말 그림 카드 — 주제 목록. 20낱말이 넘는 주제는 나눈다.
class PictureWordsScreen extends StatefulWidget {
  const PictureWordsScreen({super.key});
  @override
  State<PictureWordsScreen> createState() => _PictureWordsScreenState();
}

class _PictureWordsScreenState extends State<PictureWordsScreen> {
  static const unit = 20;
  List<PicUnit>? _units;

  @override
  void initState() {
    super.initState();
    PictureWords.load().then((u) {
      if (mounted) setState(() => _units = u);
    }).catchError((_) {
      if (mounted) setState(() => _units = const []);
    });
  }

  @override
  Widget build(BuildContext context) {
    final units = _units;
    final total = units?.fold<int>(0, (s, u) => s + u.words.length) ?? 0;
    return Scaffold(
      backgroundColor: AppColors.washiDeep,
      appBar: AppBar(title: Text(tr('생활 낱말 그림 카드'))),
      body: units == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset(context)), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
                child: Text(trf('자주 쓰는 낱말(절벽 L0~L2) 가운데 그림으로 익히기 좋은 생활 낱말 {0}개를 주제로 묶었어요. 카드를 누르면 읽어 줘요.', [total]),
                    style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.5)),
              ),
              for (final u in units)
                for (var i = 0; i * unit < u.words.length; i++) _row(u, i, (u.words.length / unit).ceil()),
            ]),
    );
  }

  Widget _row(PicUnit u, int part, int parts) {
    final words = u.words.sublist(part * unit, ((part + 1) * unit).clamp(0, u.words.length));
    final name = tr(PictureWords.titles[u.id] ?? u.id);
    final title = parts == 1 ? name : '$name ${part + 1}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.washi,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.line)),
        child: ListTile(
          key: ValueKey('pic-unit-${u.id}-${part + 1}'),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          leading: Text(u.emoji, style: const TextStyle(fontSize: 24)),
          title: Text(title, style: const TextStyle(color: AppColors.sumi, fontSize: 14.5, fontWeight: FontWeight.w800)),
          subtitle: Text('${words.take(3).map((w) => w.word).join(' · ')} …  ${trf('{0}낱말', [words.length])}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
          trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
          onTap: () => openPane(context, (_) => PicUnitScreen(title: title, words: words)),
        ),
      ),
    );
  }
}

/// 낱말 묶음 하나 — 그림 단어 카드 + 플래시카드.
class PicUnitScreen extends StatelessWidget {
  final String title;
  final List<PicWord> words;
  const PicUnitScreen({super.key, required this.title, required this.words});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.washiDeep,
        appBar: AppBar(title: Text(title), actions: const [KoReadingToggleAction()]),
        body: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 16), children: [PicCardGrid(key: const ValueKey('pic-cards'), words: words)]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: SizedBox(
              height: 50,
              child: FilledButton.icon(
                key: const ValueKey('pic-flash'),
                style: FilledButton.styleFrom(backgroundColor: AppColors.beni),
                icon: const Icon(Icons.style, size: 18),
                label: Text(trf('플래시카드 {0}낱말', [words.length])),
                onPressed: () => openPane(
                  context,
                  (_) => WordFlashcardScreen(title: title, cards: [for (final w in words) (w.word, w.reading, w.ko)]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// 그림 카드 격자(베트남어앱 단어 카드 꼴) — 그림 있는 낱말은 큰 그림 카드, 없는 낱말은 그 아래 낮은 카드. 탭하면 발음.
class PicCardGrid extends StatefulWidget {
  final List<PicWord> words;
  const PicCardGrid({super.key, required this.words});

  @override
  State<PicCardGrid> createState() => _PicCardGridState();
}

class _PicCardGridState extends State<PicCardGrid> {
  static const picGrid = SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 210, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.74);
  static const plainGrid = SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 210, mainAxisSpacing: 8, crossAxisSpacing: 10, mainAxisExtent: 80);
  List<String?>? _urls;

  @override
  void initState() {
    super.initState();
    Future.wait(widget.words.map((w) => ArtService.instance.urlFor(w.word).catchError((_) => null))).then((u) {
      if (mounted) setState(() => _urls = u);
    });
  }

  @override
  Widget build(BuildContext context) {
    final urls = _urls, words = widget.words;
    if (urls == null) return const SizedBox(height: 74, child: Center(child: CircularProgressIndicator()));
    final pic = [for (var i = 0; i < words.length; i++) if (urls[i] != null) i];
    final plain = [for (var i = 0; i < words.length; i++) if (urls[i] == null) i];
    Widget grid(List<int> idx, SliverGridDelegate d) => GridView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: d,
          itemCount: idx.length,
          itemBuilder: (context, i) => _PicTile(w: words[idx[i]], url: urls[idx[i]]),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (pic.isNotEmpty) grid(pic, picGrid),
      if (pic.isNotEmpty && plain.isNotEmpty) const SizedBox(height: 10),
      if (plain.isNotEmpty) grid(plain, plainGrid),
    ]);
  }
}

class _PicTile extends StatelessWidget {
  final PicWord w;
  final String? url;
  const _PicTile({required this.w, required this.url});

  @override
  Widget build(BuildContext context) {
    Widget word(double size) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(w.shown, style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: AppColors.sumi)),
        );
    final reading = w.reading.isEmpty
        ? const SizedBox.shrink()
        : KoReadingText(w.reading, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.beniDeep));
    final gloss = Text(UiLang.trWord(w.ko), maxLines: url == null ? 1 : 2, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.sumiLight, height: 1.3));
    return Container(
      key: ValueKey('pic-card-${w.word}'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: AppColors.washi, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(14)),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => TtsService.instance.speak(w.word),
          child: url == null
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [word(19), reading, gloss]),
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(
                    child: Image(image: artProvider(url!), fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(color: AppColors.washiDeep, alignment: Alignment.center, child: word(30))),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [word(19), reading, const SizedBox(height: 2), gloss]),
                  ),
                ]),
        ),
      ),
    );
  }
}
