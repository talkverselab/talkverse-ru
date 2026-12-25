import 'package:flutter/material.dart' hide Text;
import '../services/content_sync.dart';
import '../core/tr_text.dart';

import '../core/l10n.dart';
import '../core/platform.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../services/ko_reading.dart';
import '../services/tts_service.dart';

/// 새 단어 한 칸 — [word] 는 표제어(강세 없음, 소리 낼 글자), [shown] 은 강세 표시를 붙인 꼴.
class WordArt {
  final String word, shown, reading, ko;
  final String? url;
  const WordArt(this.word, this.shown, this.reading, this.ko, [this.url]);
}

/// 「새 단어」 — 낱말을 한 칸씩 보여 주고 소리를 자동으로 들려준다(소리 끄기·건너뛰기, 베트남어앱 방식).
/// 낱말이 없으면 곧바로 [onDone].
class EpisodeWordIntro extends StatefulWidget {
  final Future<List<WordArt>> Function() words;
  final VoidCallback onDone;
  final String nextLabel;
  const EpisodeWordIntro({super.key, required this.words, required this.onDone, this.nextLabel = '다음 단계'});

  static const soundKey = 'word_intro_sound';

  @override
  State<EpisodeWordIntro> createState() => _EpisodeWordIntroState();
}

class _EpisodeWordIntroState extends State<EpisodeWordIntro> {
  List<WordArt>? _words;
  final _page = PageController();
  int _i = 0;
  bool _sound = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await Prefs.getInstance();
    List<WordArt> words;
    try {
      words = await widget.words();
    } catch (_) {
      words = const [];
    }
    if (!mounted) return;
    if (words.isEmpty) {
      widget.onDone();
      return;
    }
    setState(() {
      _sound = p.getBool(EpisodeWordIntro.soundKey) ?? true;
      _words = words;
    });
    _say(0);
  }

  void _say(int i) {
    final w = _words;
    if (_sound && w != null && i < w.length) _speak(w[i]);
  }

  void _speak(WordArt w) => TtsService.instance.speak(w.word);

  Future<void> _toggleSound() async {
    setState(() => _sound = !_sound);
    (await Prefs.getInstance()).setBool(EpisodeWordIntro.soundKey, _sound);
    _sound ? _say(_i) : TtsService.instance.stop();
  }

  void _next() {
    if (_i >= _words!.length - 1) {
      _finish();
    } else {
      _page.nextPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
    }
  }

  void _finish() {
    TtsService.instance.stop();
    widget.onDone();
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = _words;
    if (words == null) return const Center(child: CircularProgressIndicator());
    final last = _i >= words.length - 1;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 10, 0),
        child: Row(children: [
          Text(trf('새 단어 {0} / {1}', [_i + 1, words.length]),
              key: const ValueKey('word-intro-count'), style: const TextStyle(color: AppColors.sumi, fontSize: 14, fontWeight: FontWeight.w800)),
          const Spacer(),
          IconButton(
            key: const ValueKey('word-intro-sound'),
            tooltip: tr(_sound ? '소리 끄기' : '소리 켜기'),
            onPressed: _toggleSound,
            icon: Icon(_sound ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: _sound ? AppColors.beni : AppColors.muted),
          ),
          TextButton(
            key: const ValueKey('word-intro-skip'),
            onPressed: _finish,
            child: Text(tr('건너뛰기'), style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(value: (_i + 1) / words.length, minHeight: 5, backgroundColor: AppColors.line, color: AppColors.beni),
        ),
      ),
      Expanded(
        child: PageView.builder(
          controller: _page,
          itemCount: words.length,
          onPageChanged: (i) {
            setState(() => _i = i);
            _say(i);
          },
          itemBuilder: (context, i) => _WordCard(words[i], onTap: () => _speak(words[i])),
        ),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 16 + bottomInset(context)),
        child: SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            key: const ValueKey('word-intro-next'),
            onPressed: _next,
            style: FilledButton.styleFrom(backgroundColor: AppColors.sumi),
            child: Text(tr(last ? widget.nextLabel : '다음'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          ),
        ),
      ),
    ]);
  }
}

class _WordCard extends StatelessWidget {
  final WordArt w;
  final VoidCallback onTap;
  const _WordCard(this.w, {required this.onTap});

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
              decoration: BoxDecoration(color: AppColors.cal, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(18)),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (w.url != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image(image: artProvider(w.url!), height: 180, fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox.shrink()),
                  ),
                  const SizedBox(height: 16),
                ],
                Text(w.shown, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.sumi, fontSize: 34, fontWeight: FontWeight.w800, height: 1.2)),
                if (w.reading.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  KoReadingText(w.reading, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.gualdaDeep, fontSize: 16, fontWeight: FontWeight.w700)),
                ],
                const SizedBox(height: 12),
                Text(UiLang.trWord(w.ko), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.sumiLight, fontSize: 18, fontWeight: FontWeight.w700, height: 1.35)),
                const SizedBox(height: 14),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.touch_app_rounded, size: 14, color: AppColors.muted),
                  const SizedBox(width: 4),
                  Text(tr('누르면 다시 들려줘요'), style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
                ]),
              ]),
            ),
          ),
        ),
      );
}
