import 'package:flutter/material.dart' hide Text;
import '../services/content_sync.dart';
import '../core/tr_text.dart';

import '../core/l10n.dart';
import '../core/platform.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../services/cliff_data.dart';
import '../services/episode_words.dart';
import '../services/ko_reading.dart';
import '../services/tts_service.dart';
import 'episode_word_intro.dart' show WordArt;

/// 「누적 단어 포함」(VI_STANDARD 2-6, 베트남어앱 방식) — 켜면 회화 문장 속 절벽 낱말(앞 단계에서 배운 것으로 치는 말)에
/// 노란 줄을 긋고, 누르면 단어 카드가 뜬다. 자주 쓰는 문장(L0)을 건너뛰고 회화부터 보는 사람을 위한 것.
class CumWordPrefs {
  CumWordPrefs._();
  static const _key = 'show_cum_words';
  static final ValueNotifier<bool> show = ValueNotifier<bool>(false);

  static Future<void> load() async => show.value = (await Prefs.getInstance()).getBool(_key) ?? false;

  static Future<void> toggle() async {
    show.value = !show.value;
    await (await Prefs.getInstance()).setBool(_key, show.value);
  }
}

const kCumYellow = Color(0xFFF5B800);

/// 회화 문장 — 「누적 단어 포함」이 꺼져 있으면 보통 글자, 켜져 있으면 절벽 낱말에 노란 줄.
class CumWordText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final int? maxLines;
  const CumWordText(this.text, {super.key, required this.style, this.maxLines});

  static final _word = RegExp(r'[А-Яа-яЁё́]+');

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: CumWordPrefs.show,
        builder: (context, on, _) => !on
            ? Text(text, style: style, maxLines: maxLines, overflow: maxLines == null ? null : TextOverflow.ellipsis)
            : FutureBuilder<CliffWord? Function(String, [String])>(
                future: EpisodeWords.lookup(),
                builder: (context, s) => _rich(context, s.data),
              ),
      );

  Widget _rich(BuildContext context, CliffWord? Function(String, [String])? find) {
    if (find == null) return Text(text, style: style, maxLines: maxLines);
    final spans = <InlineSpan>[];
    var at = 0;
    for (final m in _word.allMatches(text)) {
      final w = find(m.group(0)!, text);
      if (w == null) continue;
      if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () async {
            final a = await EpisodeWords.art(w);
            if (context.mounted) showCliffWordSheet(context, a);
          },
          child: Text(m.group(0)!,
              style: style.copyWith(decoration: TextDecoration.underline, decorationColor: kCumYellow, decorationThickness: 2.6)),
        ),
      ));
      at = m.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return Text.rich(TextSpan(style: style, children: spans), maxLines: maxLines);
  }
}

/// 「누적 단어 포함」 켜고 끄는 단추(회화 자막 줄).
class CumWordChip extends StatelessWidget {
  const CumWordChip({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: CumWordPrefs.show,
        builder: (context, on, _) => Padding(
          padding: const EdgeInsets.only(left: 6),
          child: InkWell(
            key: const ValueKey('cum-words'),
            borderRadius: BorderRadius.circular(999),
            onTap: CumWordPrefs.toggle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: on ? const Color(0xFFFFF3C4) : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: on ? kCumYellow : AppColors.line, width: on ? 1.6 : 1),
              ),
              child: Text(tr('누적 단어 포함'), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: on ? AppColors.sumi : AppColors.muted)),
            ),
          ),
        ),
      );
}

/// 단어 카드 창 — 그림(있으면) · 강세 표시 꼴 · 독음 · 뜻. 열면 한 번 읽어 준다.
Future<void> showCliffWordSheet(BuildContext context, WordArt w) {
  TtsService.instance.speak(w.word);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.washi,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (c) => Padding(
      key: const ValueKey('cum-word-sheet'),
      padding: EdgeInsets.fromLTRB(24, 20, 24, 24 + bottomInset(c)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (w.url != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image(image: artProvider(w.url!), height: 150, fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox.shrink()),
          ),
          const SizedBox(height: 12),
        ],
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Flexible(child: Text(w.shown, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: AppColors.sumi))),
          IconButton(onPressed: () => TtsService.instance.speak(w.word), icon: const Icon(Icons.volume_up_rounded, color: AppColors.beni)),
        ]),
        if (w.reading.isNotEmpty) KoReadingText(w.reading, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.gualdaDeep)),
        const SizedBox(height: 8),
        Text(UiLang.trWord(w.ko), textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.sumiLight, height: 1.35)),
      ]),
    ),
  );
}
