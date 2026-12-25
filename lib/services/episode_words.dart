import 'dart:convert';

import '../widgets/episode_word_intro.dart' show WordArt;
import 'art_service.dart';
import 'cliff_data.dart';
import 'dialogue_service.dart';
import 'script_sync.dart';

/// 회화 편의 절벽 낱말(VI_STANDARD 2-4 「새 단어」 · 2-6 「누적 단어 포함」, 베트남어앱 방식).
/// 자료 = `cliff/episode_words_ru.json`(tools/build_episode_words_ru.py — 편마다 나오는 원형과 낱말꼴 → 원형 표), 서버 원고로도 받는다.
/// 표에 없는 편(맞춤 회화·나중에 받은 새 편)은 낱말꼴 표와 원형 그대로 찾기로 대신한다.
class EpisodeWords {
  EpisodeWords._();

  static const asset = 'cliff/episode_words_ru.json';
  static final _tok = RegExp(r'[А-Яа-яЁё]+');

  static Future<_Data>? _f;
  static int _rev = -1;

  static Future<_Data> _data() async {
    await ScriptSync.instance.init();
    if (_f == null || _rev != ScriptSync.instance.shownRev) {
      _rev = ScriptSync.instance.shownRev;
      _f = () async {
        final cliff = <String, CliffWord>{};
        try {
          for (final w in await CliffData.words()) {
            if (w.x == null && w.ko.isNotEmpty) cliff[_norm(w.word)] = w;
          }
        } catch (_) {}
        var episodes = <String, List<String>>{};
        var forms = <String, String>{};
        var lines = <String, Map<String, String>>{};
        try {
          final j = jsonDecode(await ScriptSync.instance.load(asset)) as Map<String, dynamic>;
          episodes = {for (final e in (j['episodes'] as Map<String, dynamic>).entries) e.key: (e.value as List).cast<String>()};
          forms = (j['forms'] as Map<String, dynamic>).cast<String, String>();
          lines = {for (final e in ((j['lines'] as Map<String, dynamic>?) ?? const {}).entries) e.key: (e.value as Map).cast<String, String>()};
        } catch (_) {}
        return _Data(cliff, episodes, forms, lines);
      }();
    }
    return _f!;
  }

  static String _norm(String w) => w.replaceAll('ё', 'е');

  /// 테스트용 — 다음 호출에서 다시 읽는다.
  static void reset() => _f = null;

  /// 낱말 하나(강세 부호가 있어도 됨)의 절벽 낱말. 없으면 null.
  static CliffWord? _lookup(_Data d, String token, [String line = '']) {
    final t = token.replaceAll('́', '').toLowerCase();
    return d.cliff[_norm(d.lines[line]?[t] ?? d.forms[t] ?? t)];
  }

  /// 문장 속 낱말꼴 → 절벽 낱말 표(「누적 단어 포함」이 줄을 긋는 데 쓴다). 문장을 함께 주면 그 문장에서만 다른 뜻인 꼴을 가린다.
  static Future<CliffWord? Function(String token, [String line])> lookup() async {
    final d = await _data();
    return (t, [line = '']) => _lookup(d, t, line);
  }

  /// 편에 나오는 절벽 낱말 원형(나오는 차례, 겹침 없이).
  static Future<List<CliffWord>> lemmasOf(Dialogue dlg) async {
    final d = await _data();
    final pre = d.episodes[dlg.id];
    final out = <CliffWord>[];
    final seen = <String>{};
    void add(CliffWord? w) {
      if (w != null && seen.add(w.word)) out.add(w);
    }

    if (pre != null) {
      for (final w in pre) {
        add(d.cliff[_norm(w)]);
      }
    } else {
      for (final t in dlg.turns) {
        for (final text in [t.tl, t.tlF ?? '']) {
          for (final m in _tok.allMatches(text.replaceAll('́', ''))) {
            add(_lookup(d, m.group(0)!, text));
          }
        }
      }
    }
    return out;
  }

  /// 편의 「새 단어」 — 편의 절벽 낱말 가운데 L0(자주 쓰는 문장으로 이미 배우는 낱말)가 아닌 것, 나오는 차례로(베트남어앱과 같은 기준), 편마다 12개까지.
  static const maxNew = 12;

  static Future<List<WordArt>> newWordsOf(Dialogue dlg) async {
    final l0End = (await CliffData.bands()).ends.first;
    final out = <WordArt>[];
    final ws = (await lemmasOf(dlg)).where((w) => w.rank > l0End).toList();
    // 편마다 12개까지(사용자 12-03) — 넘치면 드문 낱말(순위가 뒤)을 남기고, 보이는 차례는 나오는 차례 그대로.
    if (ws.length > maxNew) {
      final keep = ([...ws]..sort((a, b) => b.rank.compareTo(a.rank))).take(maxNew).toSet();
      ws.retainWhere(keep.contains);
    }
    for (final w in ws) {
      out.add(await art(w));
    }
    return out;
  }

  /// 단어 카드 한 칸(그림이 있으면 붙인다).
  static Future<WordArt> art(CliffWord w) async {
    String? url;
    try {
      url = await ArtService.instance.urlFor(w.word);
    } catch (_) {}
    return WordArt(w.word, w.stressed.isNotEmpty ? w.stressed : w.word, w.reading, w.ko, url);
  }
}

class _Data {
  final Map<String, CliffWord> cliff;
  final Map<String, List<String>> episodes;
  final Map<String, String> forms;
  /// 문장 → 그 문장에서만 다르게 잇는 꼴(빈 값 = 낱말 없음).
  final Map<String, Map<String, String>> lines;
  const _Data(this.cliff, this.episodes, this.forms, this.lines);
}
