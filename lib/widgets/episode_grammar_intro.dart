import 'dart:convert';

import 'package:flutter/material.dart' hide Text;
import '../core/tr_text.dart';

import '../core/l10n.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../services/script_sync.dart';

/// 문법 사항 하나 — `grammar/points_ru.json`(tools/build_l0_situations.py). [words] 는 강세 뗀 소문자 낱말(띄어 쓴 것은 이어진 낱말),
/// 「^」 로 시작하는 낱말은 문장 첫 낱말일 때만, [yn] 은 물음말 없이 「?」 로 끝나는 문장(억양 질문).
class GrammarPoint {
  final String id, title, ko;
  final List<String> words;
  final bool yn;
  const GrammarPoint(this.id, this.title, this.ko, this.words, {this.yn = false});
}

/// 예문 한 줄(러시아어·뜻).
class GrammarLine {
  final String text, ko;
  const GrammarLine(this.text, this.ko);
}

/// 그 묶음에서 뽑은 문법 사항 하나 + 그 말이 든 첫 예문.
class GrammarHit {
  final GrammarPoint point;
  final GrammarLine line;
  final String word;
  final int count;
  const GrammarHit(this.point, this.line, this.word, this.count);
}

/// 「문법 한 장」(베트남어앱 방식) — 이 묶음 문장에 나오는 문법 사항을 짧게 보여 주고 「외우지 마세요」 안내를 붙인다.
/// 많이 나오는 것부터 [max]개. 같은 사항이 묶음마다 되풀이해 나오는 것이 뜻한 바다.
class EpisodeGrammarIntro extends StatefulWidget {
  final List<GrammarLine> lines;
  final VoidCallback onDone;
  final void Function(GrammarLine line) speak;
  final String nextLabel;

  /// 머리 글자 — L0 묶음은 「이 묶음의 문법」, 회화 편은 「이 편의 문법」.
  final String title;
  const EpisodeGrammarIntro(
      {super.key, required this.lines, required this.onDone, required this.speak, this.nextLabel = '문장 보기', this.title = '이 묶음의 문법'});

  static const max = 5;
  static const asset = 'grammar/points_ru.json';

  /// 서버 원고가 새것이면 그것을.
  static Future<({List<GrammarPoint> points, String note})> load() async =>
      parse(await ScriptSync.instance.load(asset));

  static ({List<GrammarPoint> points, String note}) parse(String raw) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    return (
      note: j['note'] as String? ?? '',
      points: [
        for (final p in (j['points'] as List).cast<Map<String, dynamic>>())
          GrammarPoint(p['id'] as String, p['title'] as String, p['ko'] as String, (p['words'] as List).cast<String>(), yn: p['yn'] == true),
      ],
    );
  }

  static final _sentence = RegExp(r'[^.!?…]+[.!?…]*');
  static final _tok = RegExp(r'[a-zа-яё]+');
  static List<String> tokens(String s) => [for (final m in _tok.allMatches(s.replaceAll('́', '').toLowerCase())) m.group(0)!];

  /// 이 묶음의 문법 사항 — 나온 횟수가 많은 것부터, 같으면 표의 차례대로.
  static List<GrammarHit> hitsOf(List<GrammarLine> lines, List<GrammarPoint> points, {int max = max}) {
    final qwords = {for (final p in points) if (p.id == 'qwords') ...p.words};
    final hits = <GrammarHit>[];
    for (final p in points) {
      GrammarLine? first;
      var word = '';
      var n = 0;
      for (final line in lines) {
        for (final m in _sentence.allMatches(line.text)) {
          final s = m.group(0)!.trim();
          final t = tokens(s);
          if (t.isEmpty) continue;
          String? found;
          if (p.yn) {
            if (s.endsWith('?') && !t.any(qwords.contains)) found = '';
          } else {
            final joined = ' ${t.join(' ')} ';
            for (final w in p.words) {
              final head = w.startsWith('^');
              final bare = head ? w.substring(1) : w;
              if (head ? joined.startsWith(' $bare ') : joined.contains(' $bare ')) {
                found = bare;
                break;
              }
            }
          }
          if (found == null) continue;
          n++;
          if (first == null) {
            first = line;
            word = found;
          }
        }
      }
      if (first != null) hits.add(GrammarHit(p, first, word, n));
    }
    final order = {for (var i = 0; i < points.length; i++) points[i].id: i};
    hits.sort((a, b) => a.count != b.count ? b.count.compareTo(a.count) : order[a.point.id]!.compareTo(order[b.point.id]!));
    return hits.take(max).toList();
  }

  @override
  State<EpisodeGrammarIntro> createState() => _EpisodeGrammarIntroState();
}

class _EpisodeGrammarIntroState extends State<EpisodeGrammarIntro> {
  List<GrammarHit>? _hits;
  String _note = '';

  @override
  void initState() {
    super.initState();
    EpisodeGrammarIntro.load().then((g) {
      if (!mounted) return;
      final h = EpisodeGrammarIntro.hitsOf(widget.lines, g.points);
      if (h.isEmpty) return widget.onDone();
      setState(() {
        _hits = h;
        _note = g.note;
      });
    }).catchError((_) {
      if (mounted) widget.onDone();
    });
  }

  @override
  Widget build(BuildContext context) {
    final hits = _hits;
    if (hits == null) return const Center(child: CircularProgressIndicator());
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 8), children: [
          Text(tr(widget.title), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.sumi)),
          const SizedBox(height: 10),
          for (final h in hits)
            Container(
              key: ValueKey('grammar-${h.point.id}'),
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.cal, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(h.point.title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AppColors.rojoDeep)),
                const SizedBox(height: 4),
                Text(h.point.ko, style: const TextStyle(fontSize: 13.5, height: 1.5, color: AppColors.sumiLight)),
                const SizedBox(height: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => widget.speak(h.line),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(color: AppColors.calDeep, borderRadius: BorderRadius.circular(10)),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Padding(padding: EdgeInsets.only(top: 2, right: 6), child: Icon(Icons.volume_up, size: 16, color: AppColors.beni)),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _marked(h.line.text, h.word),
                          Text(h.line.ko, style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ]),
            ),
          if (_note.isNotEmpty)
            Container(
              key: const ValueKey('grammar-note'),
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFFFF3C4), borderRadius: BorderRadius.circular(12)),
              child: Text(_note, style: const TextStyle(fontSize: 13.5, height: 1.55, fontWeight: FontWeight.w700, color: AppColors.sumi)),
            ),
        ]),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(16, 6, 16, 12 + bottomInset(context)),
        child: SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            key: const ValueKey('grammar-next'),
            onPressed: widget.onDone,
            child: Text(tr(widget.nextLabel), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
        ),
      ),
    ]);
  }

  /// 예문에서 그 말만 굵게·색으로(강세 부호가 낀 글자도 찾는다).
  Widget _marked(String text, String word) {
    const base = TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.sumi, height: 1.4);
    if (word.isEmpty) return Text(text, style: base);
    final pat = [for (final ch in word.split(' ').first.split('')) RegExp.escape(ch)].join('́?');
    final m = RegExp('(?<![а-яёa-ź])$pat́?(?![а-яёa-ź])', caseSensitive: false, unicode: true).firstMatch(text);
    if (m == null) return Text(text, style: base);
    return Text.rich(TextSpan(style: base, children: [
      TextSpan(text: text.substring(0, m.start)),
      TextSpan(text: text.substring(m.start, m.end), style: const TextStyle(color: AppColors.rojo, fontWeight: FontWeight.w900, backgroundColor: Color(0x22635BFF))),
      TextSpan(text: text.substring(m.end)),
    ]));
  }
}
