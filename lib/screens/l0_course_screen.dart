import '../services/achievements.dart';
import 'dart:convert';

import 'package:flutter/material.dart' hide Text;
import '../core/tr_text.dart';

import '../core/l10n.dart';
import '../core/pane.dart';
import '../core/platform.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../services/art_service.dart';
import '../services/cliff_data.dart';
import '../services/dialogue_audio.dart';
import '../services/ko_reading.dart';
import '../services/learner_prefs.dart';
import '../services/script_sync.dart';
import '../services/tts_service.dart';
import '../services/usage.dart';
import '../widgets/episode_grammar_intro.dart';
import '../widgets/episode_word_intro.dart';
import '../widgets/home_map.dart';
import 'speaking_practice_screen.dart';

/// 「L0 자주 쓰는 문장」 — 러시아 사람이 정말 많이 쓰는 문장 200개(사용자 2026-12-02, 베트남어앱 과정이 본보기).
/// 2026-12-03 사용자: 베트남어앱처럼 **상황 묶음(12문장 안팎)** 으로 나누고, 묶음마다 새 단어 → 문법 한 장 → 문장 → 플래시카드 → 문장 말하기.
/// 묶음은 동네 지도의 장소 핀에 걸린다. 둘째 묶음부터는 앞 묶음 문장 전부를 누적 복습(필수)한다. 달성률과 칭찬만 보여 준다(꾸짖는 말 없음).
/// 문장 원본 = tools/build_l0_sentences.py → `sentences/l0_sentences_ru.json`(id·글자 고정 — 녹음·기록이 걸림),
/// 묶음 표·지도·문법 = tools/build_l0_situations.py → `sentences/l0_situations.json`·`map_places.json`·`grammar/points_ru.json`. 모두 서버 원고(ScriptSync).
class L0Item {
  final String id, ru, rd, ko;
  final String? ruF, rdF; // 여성 학습자판(성별로 꼴이 바뀌는 문장만)
  const L0Item(this.id, this.ru, this.rd, this.ko, this.ruF, this.rdF);
  String get text => LearnerPrefs.isFemale && ruF != null ? ruF! : ru;
  String get reading => LearnerPrefs.isFemale && rdF != null ? rdF! : rd;
}

/// 상황 묶음 표의 한 줄 — [place] = 지도 장소 id, [words] = 이 묶음에서 처음 나오는 L0 낱말(원형).
class L0Sit {
  final String id, title, place;
  final List<String> ids, words;
  const L0Sit(this.id, this.title, this.place, this.ids, [this.words = const []]);
}

/// 배우는 차례의 묶음 하나(1부터).
class L0Bundle {
  final int n;
  final L0Sit sit;
  final List<L0Item> items;
  const L0Bundle(this.n, this.sit, this.items);
  String get title => sit.title;
}

/// 문장 전부 + 묶음. [all] 은 배우는 차례, [fileOrder] 는 원본 파일 차례(옛 일차 기록을 옮길 때 쓴다).
class L0Course {
  final List<L0Item> all, fileOrder;
  final List<L0Bundle> bundles;
  const L0Course(this.all, this.fileOrder, this.bundles);
  int get count => bundles.length;
  L0Bundle bundle(int n) => bundles[n - 1];

  /// [n] 번째 묶음 앞의 문장 전부(누적 복습).
  List<L0Item> reviewOf(int n) => [for (final b in bundles.take((n - 1).clamp(0, bundles.length))) ...b.items];
}

class L0Data {
  static const asset = 'sentences/l0_sentences_ru.json';
  static const sitAsset = 'sentences/l0_situations.json';

  /// 묶음 표를 못 읽을 때 나누는 크기.
  static const perBundle = 12;

  /// 옛 판(2026-12-02~03)의 하루 분량 — 옛 일차 기록을 문장 id 로 옮길 때만 쓴다.
  static const oldPerDay = 20;

  static Future<L0Course>? _f;
  static int _fRev = -1;

  /// 서버 원고에 새 판이 있으면 그것, 없으면 앱 안 것(ScriptSync).
  static Future<L0Course> load() async {
    await ScriptSync.instance.init();
    if (_f == null || _fRev != ScriptSync.instance.shownRev) {
      _fRev = ScriptSync.instance.shownRev;
      _f = () async {
        final all = parse(await ScriptSync.instance.load(asset));
        List<L0Sit> sits;
        try {
          sits = parseSits(await ScriptSync.instance.load(sitAsset));
        } catch (_) {
          sits = const [];
        }
        return arrange(all, sits);
      }();
    }
    return _f!;
  }

  static List<L0Item> parse(String raw) => [
        for (final set in ((json.decode(raw) as Map<String, dynamic>)['sets'] as List).cast<Map<String, dynamic>>())
          for (final s in (set['sentences'] as List).cast<Map<String, dynamic>>())
            L0Item(s['id'] as String, s['ru'] as String, (s['rd'] as String?) ?? '', s['ko'] as String, s['ru_f'] as String?, s['rd_f'] as String?),
      ];

  static List<L0Sit> parseSits(String raw) => [
        for (final s in ((json.decode(raw) as Map<String, dynamic>)['sets'] as List).cast<Map<String, dynamic>>())
          L0Sit(s['id'] as String, s['title'] as String, (s['place'] as String?) ?? '', (s['ids'] as List).cast<String>(),
              ((s['words'] as List?) ?? const []).cast<String>()),
      ];

  /// 문장을 상황 차례로 다시 늘어놓는다. 표에 없는 문장은 맨 뒤 묶음에 붙이고, 표에만 있는 id 는 건너뛴다.
  /// 표가 비면 [perBundle] 개씩 「n묶음」.
  static L0Course arrange(List<L0Item> all, List<L0Sit> table) {
    final by = {for (final x in all) x.id: x};
    final bundles = <L0Bundle>[];
    for (final t in table) {
      final part = [for (final id in t.ids) ?by.remove(id)];
      if (part.isNotEmpty) bundles.add(L0Bundle(bundles.length + 1, t, part));
    }
    if (bundles.isEmpty) {
      for (var i = 0; i < all.length; i += perBundle) {
        final n = i ~/ perBundle + 1;
        final part = all.skip(i).take(perBundle).toList();
        bundles.add(L0Bundle(n, L0Sit('b$n', '$n묶음', '', [for (final x in part) x.id]), part));
      }
    } else if (by.isNotEmpty) {
      final last = bundles.removeLast();
      bundles.add(L0Bundle(last.n, last.sit, [...last.items, ...by.values]));
    }
    return L0Course([for (final b in bundles) ...b.items], all, bundles);
  }

  /// [n] 번째 묶음의 「새 단어」 — 표의 words(원형) 차례로, 뜻이 있는 절벽 낱말만. 그림이 있으면 붙인다.
  static Future<List<WordArt>> wordsOf(L0Course c, int n) async {
    final b = c.bundle(n);
    final cliff = {for (final w in await CliffData.words()) w.word: w};
    final out = <WordArt>[];
    for (final w in b.sit.words) {
      final cw = cliff[w];
      if (cw == null || cw.ko.isEmpty || cw.x != null) continue;
      String? url;
      try {
        url = await ArtService.instance.urlFor(cw.word, rank: cw.rank);
      } catch (_) {}
      out.add(WordArt(cw.word, cw.stressed.isNotEmpty ? cw.stressed : cw.word, cw.reading, UiLang.trWord(cw.ko), url));
    }
    return out;
  }

  /// 누적 복습 안내(베트남어앱 문구, 묶음 수 기준).
  static String message(int n) {
    if (n >= 15) return '놀랍지 않나요? 하루 10~20분이면 200문장을 80% 이상 말할 수 있어요.';
    if (n >= 9) return '계속 복습하면 80%가 돼요.';
    if (n >= 8) return '여덟 묶음을 채웠어요. 달성률이 50% 이상 올라갈 거예요.';
    return '달성률이 10%가 나와도 괜찮아요. 믿고 묶음마다 누적 복습해 보세요.';
  }

  static int rate(Set<String> known, List<L0Item> items) =>
      items.isEmpty ? 0 : (items.where((e) => known.contains(e.id)).length * 100 / items.length).round();
}

/// 문장 소리 — 녹음(서버 음성 목록의 l0_ 줄, 문장 글자로 찾음)이 있으면 녹음, 없으면 기기 TTS.
Future<void> speakL0(String text) async {
  if (await DialogueAudio.instance.playSentence(text)) return;
  await TtsService.instance.speak(text.replaceAll('́', ''));
}

/// 칭찬(베트남어앱 L0Cheer) — 달성률 10% 고지마다, 돌아올 때마다. 꾸짖는 말은 없다.
class L0Cheer {
  static int step(int pct) => pct ~/ 10 * 10;
  static String? rate(int best, int pct) {
    final s = step(pct);
    if (s <= best || s == 0) return null;
    if (s >= 100) return '🏆 달성률 100%! 전부 말했어요. 정말 대단해요!';
    if (s >= 80) return trf('🎉 달성률 {0}% 달성! 목표였던 80%를 넘었어요!', [s]);
    if (s >= 50) return trf('🎉 달성률 {0}% 달성! 절반을 넘었어요. 입에 붙기 시작했어요.', [s]);
    if (s >= 20) return trf('👏 달성률 {0}% 달성! 지난번보다 더 많이 말했어요.', [s]);
    return '👏 달성률 10% 달성! 첫 고지를 넘었어요. 이대로만 하면 돼요.';
  }

  /// 지난번 복습한 날과 오늘 사이([gap]일, 처음이면 null).
  static String gap(int? gap, int streak) {
    if (gap == null) return '🌱 첫 복습을 해냈어요. 시작이 제일 어려운 거예요!';
    if (gap <= 0) return '💪 오늘 또 했어요! 한 번 더 한 만큼 입에 더 붙어요.';
    if (gap == 1) return trf('🔥 {0}일째 매일 하고 있어요. 최고예요!', [streak]);
    if (gap <= 3) return '👍 3일 안에 돌아왔어요. 잊기 전에 딱 맞춰 왔어요!';
    if (gap <= 7) return '😊 일주일 안에 돌아왔어요. 다시 온 게 제일 잘한 거예요!';
    return '🤗 다시 돌아왔어요! 돌아온 것만으로 충분히 잘했어요.';
  }

  static String _day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 복습 한 번을 기록하고 칭찬 줄들을 돌려준다.
  static Future<List<String>> record(int pct, {DateTime? now}) async {
    final p = await Prefs.getInstance();
    final today = now ?? DateTime.now();
    final last = DateTime.tryParse(p.getString('l0_last_v1') ?? '');
    final g = last == null ? null : DateTime(today.year, today.month, today.day).difference(DateTime(last.year, last.month, last.day)).inDays;
    var streak = p.getInt('l0_streak_v1') ?? 0;
    streak = g == null
        ? 1
        : g == 0
            ? (streak < 1 ? 1 : streak)
            : g == 1
                ? streak + 1
                : 1;
    final best = p.getInt('l0_best_v1') ?? 0;
    final r = rate(best, pct);
    await p.setString('l0_last_v1', _day(today));
    await p.setInt('l0_streak_v1', streak);
    if (step(pct) > best) await p.setInt('l0_best_v1', step(pct));
    return [?r, gap(g, streak)];
  }
}

/// 기록 — 모두 **문장 id·묶음 id** 로 적는다(묶음 차례·크기가 바뀌어도 이어진다).
/// - `l0_known_v1` 말할 수 있는(아는) 문장 id — 옛 판과 같은 키.
/// - `l0_seen_v1` 본 문장 id · `l0_reviewed_v2` 누적 복습을 마친 묶음 id.
/// - 옛 판(하루 20문장)의 `l0_days_v1`(본 일차)은 [migrate] 가 한 번 문장 id 로 옮긴다.
class L0Progress {
  static const knownKey = 'l0_known_v1', oldDaysKey = 'l0_days_v1', seenKey = 'l0_seen_v1', reviewedKey = 'l0_reviewed_v2', migratedKey = 'l0_bundles_v1';
  static Future<Set<String>> _get(String k) async => ((await Prefs.getInstance()).getStringList(k) ?? const <String>[]).toSet();
  static Future<Set<String>> known() => _get(knownKey);
  static Future<Set<String>> seen() => _get(seenKey);
  static Future<Set<String>> reviewed() => _get(reviewedKey);

  static Future<void> _addAll(String k, Iterable<String> v) async {
    final p = await Prefs.getInstance();
    await p.setStringList(k, {...?p.getStringList(k), ...v}.toList());
    Achieve.touch(); // 공부한 날(달성률)
  }

  static Future<void> setKnown(String id, bool ok) async {
    final p = await Prefs.getInstance();
    final s = (p.getStringList(knownKey) ?? <String>[]).toSet();
    ok ? s.add(id) : s.remove(id);
    await p.setStringList(knownKey, s.toList());
    Achieve.touch();
  }

  static Future<void> markSeen(Iterable<String> ids) => _addAll(seenKey, ids);
  static Future<void> markReviewed(String sitId) => _addAll(reviewedKey, [sitId]);

  /// 끝낸 묶음 = 문장을 다 봤고, (둘째 묶음부터) 누적 복습을 마침.
  static bool done(L0Bundle b, Set<String> seen, Set<String> reviewed) =>
      b.items.every((e) => seen.contains(e.id)) && (b.n == 1 || reviewed.contains(b.sit.id));

  /// 옛 판 기록 옮기기(한 번만): 본 일차 d → 원본 차례 (d-1)*20 ~ d*20 번째 문장 id 를 「본 문장」으로.
  /// 옛 판은 하루 화면 안에서 누적 복습을 함께 했으므로, 옮긴 문장으로 다 채워지는 묶음은 누적 복습도 마친 것으로 둔다.
  /// 아는 문장(l0_known_v1)은 원래 문장 id 라 그대로 이어진다.
  static Future<void> migrate(L0Course c) async {
    final p = await Prefs.getInstance();
    if (p.getBool(migratedKey) == true) return;
    final days = p.getStringList(oldDaysKey) ?? const <String>[];
    final ids = <String>{
      for (final d in days.map(int.tryParse).whereType<int>())
        if (d >= 1) ...c.fileOrder.skip((d - 1) * L0Data.oldPerDay).take(L0Data.oldPerDay).map((e) => e.id),
    };
    if (ids.isNotEmpty) {
      await markSeen(ids);
      final s = await seen();
      await _addAll(reviewedKey, [for (final b in c.bundles) if (b.items.every((e) => s.contains(e.id))) b.sit.id]);
    }
    await p.setBool(migratedKey, true);
  }
}

class L0Meter extends StatelessWidget {
  final int pct;
  const L0Meter(this.pct, {super.key});
  @override
  Widget build(BuildContext context) => Row(children: [
        Text(tr('달성률'), style: const TextStyle(fontSize: 12.5, color: AppColors.muted, fontWeight: FontWeight.w700)),
        const SizedBox(width: 10),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(value: pct / 100, minHeight: 10, backgroundColor: AppColors.line, color: AppColors.matcha),
          ),
        ),
        const SizedBox(width: 10),
        Text('$pct%', key: const ValueKey('l0-rate'), style: const TextStyle(fontSize: 14, color: AppColors.sumi, fontWeight: FontWeight.w800)),
      ]);
}

const _greenBg = Color(0xFFE2F5EC);

/// 과정 첫 화면 — 달성률 · 동네 지도 · 묶음 목록.
class L0CourseScreen extends StatefulWidget {
  const L0CourseScreen({super.key});
  @override
  State<L0CourseScreen> createState() => _L0CourseScreenState();
}

class _L0CourseScreenState extends State<L0CourseScreen> {
  L0Course? _c;
  Set<String> _known = {}, _seen = {}, _rev = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await L0Data.load();
    await L0Progress.migrate(c);
    final k = await L0Progress.known(), s = await L0Progress.seen(), r = await L0Progress.reviewed();
    if (mounted) {
      setState(() {
        _c = c;
        _known = k;
        _seen = s;
        _rev = r;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return Scaffold(
      backgroundColor: AppColors.cal,
      appBar: AppBar(title: Text(tr('L0 자주 쓰는 문장')), actions: const [KoReadingToggleAction()]),
      body: c == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: EdgeInsets.fromLTRB(16, 12, 16, 32 + bottomInset(context)), children: [
              _header(c),
              const SizedBox(height: 14),
              _map(c),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                child: Text(tr('장소를 누르면 그곳의 상황이 펼쳐져요'), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
                child: Text(tr('상황 목록 · 위에서부터 차례로'), style: const TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
              for (final b in c.bundles) _row(c, b),
            ]),
    );
  }

  Widget _header(L0Course c) {
    final seen = [for (final e in c.all) if (_seen.contains(e.id)) e];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.calDeep, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(trf('하루 10~20분, {0}문장', [c.all.length]), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.sumi)),
        const SizedBox(height: 4),
        Text(
          tr('한 묶음 12문장 안팎. 새 단어 → 문법 한 장 → 문장 → 플래시카드 → 말하기 차례로 배워요. 둘째 묶음부터는 누적 복습이 맨 위에 옵니다. 처음엔 달성률이 10%여도 괜찮아요.'),
          style: const TextStyle(fontSize: 13.5, color: AppColors.sumiLight, height: 1.5),
        ),
        const SizedBox(height: 10),
        L0Meter(L0Data.rate(_known, c.all)),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            key: const ValueKey('l0-review-all'),
            onPressed: seen.isEmpty
                ? null
                : () async {
                    await openFull(context, (_) => L0ReviewScreen(title: tr('복습'), items: seen));
                    _load();
                  },
            icon: const Icon(Icons.style_rounded, size: 18),
            label: Text(seen.isEmpty ? tr('복습 — 첫 묶음을 먼저 열어 보세요') : trf('복습 · 플래시카드 {0}문장', [seen.length])),
          ),
        ),
      ]),
    );
  }

  /// 동네 지도 — 장소 핀 = 그곳에서 쓰는 상황 묶음들. 핀 위 숫자 = 끝낸 묶음 수.
  Widget _map(L0Course c) => FutureBuilder<List<MapPlace>>(
        future: MapPlace.load(),
        builder: (context, snap) {
          final at = <String, List<L0Bundle>>{};
          for (final b in c.bundles) {
            (at[b.sit.place] ??= []).add(b);
          }
          final places = [for (final p in snap.data ?? const <MapPlace>[]) if (at.containsKey(p.id)) p];
          if (places.isEmpty) return const SizedBox.shrink();
          return PlaceMap(
            key: const ValueKey('l0-map'),
            places: places,
            done: {for (final p in places) p.id: at[p.id]!.where((b) => L0Progress.done(b, _seen, _rev)).length},
            total: {for (final p in places) p.id: at[p.id]!.length},
            onTap: (p) => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              backgroundColor: AppColors.cal,
              builder: (sheet) => SafeArea(
                child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(children: [
                      Text(p.emoji, style: const TextStyle(fontSize: 26)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(trf('{0} · 상황 {1}개', [tr(p.name), at[p.id]!.length]),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.sumi)),
                      ),
                    ]),
                  ),
                  for (final b in at[p.id]!) _row(c, b, before: () => Navigator.pop(sheet)),
                ]),
              ),
            ),
          );
        },
      );

  Widget _row(L0Course c, L0Bundle b, {VoidCallback? before}) {
    final done = L0Progress.done(b, _seen, _rev);
    final review = c.reviewOf(b.n).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.cal,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.line)),
        child: InkWell(
          key: before == null ? ValueKey('l0-bundle-${b.n}') : ValueKey('l0-map-bundle-${b.n}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            before?.call();
            await openFull(context, (_) => L0BundleScreen(n: b.n));
            _load();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: done ? _greenBg : AppColors.calDeep, borderRadius: BorderRadius.circular(11)),
                child: done
                    ? const Icon(Icons.check_rounded, color: AppColors.matcha)
                    : Text('${b.n}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.sumi, fontSize: 16)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(b.title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AppColors.sumi)),
                  Text(
                    '${review == 0 ? trf('새 문장 {0}개', [b.items.length]) : trf('누적 복습 {0}문장 → 새 문장 {1}개', [review, b.items.length])} · ${L0Data.rate(_known, b.items)}%',
                    style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                  ),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ]),
          ),
        ),
      ),
    );
  }
}

/// 묶음 하나 — 새 단어 → 문법 한 장 → 문장(둘째 묶음부터 누적 복습 상자가 맨 위) → 플래시카드 → 문장 말하기.
class L0BundleScreen extends StatefulWidget {
  final int n;
  const L0BundleScreen({super.key, required this.n});
  @override
  State<L0BundleScreen> createState() => _L0BundleScreenState();
}

class _L0BundleScreenState extends State<L0BundleScreen> {
  L0Course? _c;
  Set<String> _known = {}, _rev = {};
  int _stage = 0; // 0 새 단어 → 1 문법 한 장 → 2 문장

  @override
  void initState() {
    super.initState();
    Usage.l0Day(widget.n);
    _load(first: true);
  }

  Future<void> _load({bool first = false}) async {
    final c = await L0Data.load();
    if (first && widget.n >= 1 && widget.n <= c.count) await L0Progress.markSeen(c.bundle(widget.n).items.map((e) => e.id));
    final k = await L0Progress.known(), r = await L0Progress.reviewed();
    if (mounted) {
      setState(() {
        _c = c;
        _known = k;
        _rev = r;
      });
    }
  }

  @override
  void dispose() {
    DialogueAudio.instance.stop();
    TtsService.instance.stop();
    super.dispose();
  }

  Future<void> _toggle(L0Item e) async {
    final ok = !_known.contains(e.id);
    setState(() => ok ? _known.add(e.id) : _known.remove(e.id));
    await L0Progress.setKnown(e.id, ok);
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (widget.n < 1 || widget.n > c.count) return Scaffold(appBar: AppBar());
    final b = c.bundle(widget.n);
    if (_stage < 2) {
      return Scaffold(
        backgroundColor: AppColors.cal,
        appBar: AppBar(title: Text('${b.title} · ${tr(_stage == 0 ? '새 단어' : '문법')}'), actions: const [KoReadingToggleAction()]),
        body: _stage == 0
            ? EpisodeWordIntro(
                key: const ValueKey('l0-words'),
                words: () => L0Data.wordsOf(c, widget.n),
                nextLabel: '문법 보기',
                onDone: () => setState(() => _stage = 1))
            : EpisodeGrammarIntro(
                key: const ValueKey('l0-grammar'),
                lines: [for (final e in b.items) GrammarLine(e.text, e.ko)],
                speak: (l) => speakL0(l.text),
                onDone: () => setState(() => _stage = 2)),
      );
    }
    final prev = c.reviewOf(widget.n);
    return Scaffold(
      backgroundColor: AppColors.cal,
      appBar: AppBar(title: Text(b.title), actions: const [KoReadingToggleAction()]),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context)), children: [
        if (prev.isNotEmpty) _reviewBox(b, prev),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
          child: Text(trf('새 문장 {0}개 · 누르면 들려요', [b.items.length]),
              style: const TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
        ),
        for (final (i, e) in b.items.indexed) _card(e, prev.length + i + 1),
        const SizedBox(height: 10),
        FilledButton.icon(
          key: const ValueKey('l0-flashcards'),
          style: FilledButton.styleFrom(backgroundColor: AppColors.beni, minimumSize: const Size.fromHeight(50)),
          icon: const Icon(Icons.style_rounded, size: 18),
          label: Text(tr('플래시카드로 확인 → 문장 말하기')),
          onPressed: () async {
            await openFull(context, (_) => L0ReviewScreen(title: b.title, items: b.items, speakKey: 'l0_${b.sit.id}'));
            _load();
          },
        ),
      ]),
    );
  }

  Widget _reviewBox(L0Bundle b, List<L0Item> prev) => Container(
        key: const ValueKey('l0-review-box'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: _greenBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.matcha)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(tr('누적 복습'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.sumi)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              decoration: BoxDecoration(color: AppColors.matcha, borderRadius: BorderRadius.circular(99)),
              child: Text(tr('필수'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
            const Spacer(),
            if (_rev.contains(b.sit.id)) const Icon(Icons.check_circle_rounded, color: AppColors.matcha, size: 20),
          ]),
          const SizedBox(height: 6),
          Text(tr(L0Data.message(b.n)), style: const TextStyle(fontSize: 13.5, color: AppColors.sumi, height: 1.5)),
          const SizedBox(height: 10),
          L0Meter(L0Data.rate(_known, prev)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const ValueKey('l0-review-start'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.matcha),
              onPressed: () async {
                await openFull(context, (_) => L0ReviewScreen(title: tr('누적 복습'), items: prev, reviewOf: b.sit.id));
                _load();
              },
              child: Text(trf('지금까지 배운 {0}문장 다시 말해 보기', [prev.length])),
            ),
          ),
        ]),
      );

  Widget _card(L0Item e, int no) {
    final ok = _known.contains(e.id);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      color: ok ? AppColors.calDeep : AppColors.cal,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => speakL0(e.text),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
          child: Row(children: [
            const Icon(Icons.volume_up_rounded, size: 18, color: AppColors.beni),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.sumi, height: 1.35)),
                if (e.reading.isNotEmpty) KoReadingText(e.reading, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                Text(e.ko, style: const TextStyle(fontSize: 13.5, color: AppColors.sumiLight, height: 1.4)),
              ]),
            ),
            Column(children: [
              IconButton(
                tooltip: tr(ok ? '아는 문장' : '아는 문장이면 누르기'),
                icon: Icon(ok ? Icons.check_circle : Icons.radio_button_unchecked, color: ok ? AppColors.matcha : AppColors.muted),
                onPressed: () => _toggle(e),
              ),
              Text('$no', style: TextStyle(fontSize: 10, color: AppColors.muted.withValues(alpha: 0.7))),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// 플래시카드 — 한국어 뜻을 보고 말해 본 뒤 카드를 뒤집고 **아는 문장만 체크**한다. 끝나면 달성률·칭찬 → 문장 말하기.
/// [reviewOf] = 누적 복습일 때 그 묶음 id(끝내면 누적 복습을 마친 것으로 적는다).
class L0ReviewScreen extends StatefulWidget {
  final String title;
  final List<L0Item> items;
  final String? reviewOf;
  final String? speakKey;
  const L0ReviewScreen({super.key, required this.title, required this.items, this.reviewOf, this.speakKey});
  @override
  State<L0ReviewScreen> createState() => _L0ReviewScreenState();
}

class _L0ReviewScreenState extends State<L0ReviewScreen> {
  late final List<L0Item> _q = [...widget.items]..shuffle();
  int _i = 0, _ok = 0;
  List<String> _cheer = const [];
  bool _open = false, _know = false;

  Future<void> _next({bool finish = false}) async {
    await L0Progress.setKnown(_q[_i].id, _know);
    if (_know) _ok++;
    final end = finish || _i + 1 >= _q.length;
    if (end) {
      if (widget.reviewOf != null) await L0Progress.markReviewed(widget.reviewOf!);
      _cheer = await L0Cheer.record((_ok * 100 / (_i + 1)).round());
    }
    if (!mounted) return;
    setState(() {
      if (end) _done = _i + 1;
      _i = end ? _q.length : _i + 1;
      _open = false;
      _know = false;
    });
  }

  int _done = 0; // 끝낸 카드 수(중간에 달성률 보기를 누르면 그때까지)

  @override
  void dispose() {
    DialogueAudio.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final done = _i >= _q.length;
    return Scaffold(
      backgroundColor: AppColors.cal,
      appBar: AppBar(
        title: Text(done ? trf('{0} 끝', [widget.title]) : '${widget.title} ${_i + 1} / ${_q.length}'),
        actions: const [KoReadingToggleAction()],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: done ? _result() : _card(_q[_i]),
        ),
      ),
    );
  }

  Widget _result() {
    final pct = _done == 0 ? 0 : (_ok * 100 / _done).round();
    return ListView(children: [
      const SizedBox(height: 24),
      Text(trf('{0}문장 중 {1}문장을 알아요', [_done, _ok]),
          textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.sumi)),
      const SizedBox(height: 16),
      L0Meter(pct),
      const SizedBox(height: 14),
      for (final c in _cheer)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: _greenBg, borderRadius: BorderRadius.circular(12)),
          child: Text(tr(c), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.sumi, height: 1.4)),
        ),
      const SizedBox(height: 24),
      FilledButton.icon(
        key: const ValueKey('l0-review-speak'),
        style: FilledButton.styleFrom(backgroundColor: AppColors.beni, minimumSize: const Size.fromHeight(48)),
        icon: const Icon(Icons.mic, size: 18),
        label: Text(tr('다음: 문장 말하기')),
        onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(
          builder: (_) => SpeakingTestScreen.lines(
            title: widget.title,
            keyId: widget.speakKey ?? 'l0',
            lines: [for (final e in widget.items) SpeakLine(e.id, e.text, e.ko, e.reading, say: () => speakL0(e.text))],
          ),
        )),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        key: const ValueKey('l0-review-done'),
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
        onPressed: () => Navigator.of(context).pop(),
        child: Text(tr(widget.reviewOf != null ? '새 문장 보러 가기' : '닫기')),
      ),
    ]);
  }

  Widget _card(L0Item x) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LinearProgressIndicator(value: _i / _q.length, minHeight: 4, color: AppColors.matcha, backgroundColor: AppColors.line),
        const SizedBox(height: 16),
        Expanded(
          child: Material(
            key: const ValueKey('l0-flashcard'),
            color: AppColors.calDeep,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: AppColors.line)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                setState(() => _open = !_open);
                if (_open) speakL0(x.text);
              },
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(x.ko,
                        key: const ValueKey('l0-q-ko'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.sumi)),
                    const SizedBox(height: 6),
                    Text(tr('러시아어로 말해 보세요'), style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                    const SizedBox(height: 18),
                    if (_open) ...[
                      Text(x.text,
                          key: const ValueKey('l0-q-ru'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.matcha)),
                      if (x.reading.isNotEmpty)
                        KoReadingText(x.reading, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.gualdaDeep)),
                      IconButton(onPressed: () => speakL0(x.text), icon: const Icon(Icons.volume_up_rounded), tooltip: tr('다시 듣기')),
                    ] else
                      Text(tr('카드를 누르면 뒤집혀요'), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  ]),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              key: const ValueKey('l0-know'),
              style: FilledButton.styleFrom(
                backgroundColor: _know ? AppColors.matcha : AppColors.calDeep,
                foregroundColor: _know ? Colors.white : AppColors.sumi,
              ),
              onPressed: () => setState(() => _know = !_know),
              icon: Icon(_know ? Icons.check_circle_rounded : Icons.circle_outlined, size: 20),
              label: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(tr('아는 문장'))),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton(
              key: const ValueKey('l0-next'),
              onPressed: () => _next(),
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(tr(_i + 1 >= _q.length ? '달성률 보기' : '다음'))),
            ),
          ),
        ]),
        if (_i + 1 < _q.length)
          TextButton(
            key: const ValueKey('l0-rate-now'),
            onPressed: () => _next(finish: true),
            child: Text(tr('여기까지 하고 달성률 보기')),
          ),
      ]);
}
