import 'package:flutter/foundation.dart';

import '../core/level_label.dart';
import '../core/prefs.dart';
import '../screens/l0_course_screen.dart' show L0Data, L0Progress;
import '../screens/sense_course_screen.dart' show SenseCourse;
import 'achievement_service.dart';
import 'cyrillic_phonetics.dart';
import 'dialogue_service.dart';

/// 한 갈래의 달성률 — 한 것 / 전체.
class AchArea {
  final String key, emoji, title, unit;
  final int done, total;
  const AchArea(this.key, this.emoji, this.title, this.done, this.total, this.unit);
  double get rate => total <= 0 ? 0 : (done / total).clamp(0, 1).toDouble();
  int get pct => (rate * 100).round();
  bool get complete => total > 0 && done >= total;
}

class AchBadge {
  final String id, emoji, title, how;
  final bool earned;
  const AchBadge(this.id, this.emoji, this.title, this.how, this.earned);
}

class AchSnapshot {
  final List<AchArea> areas;
  final List<AchBadge> badges;
  final int streak, studyDays;
  const AchSnapshot(this.areas, this.badges, this.streak, this.studyDays);

  AchArea? area(String key) => areas.where((a) => a.key == key).firstOrNull;

  int get earned => badges.where((b) => b.earned).length;

  /// 전체 달성률 — 갈래마다 같은 무게.
  int get overall => areas.isEmpty ? 0 : (areas.fold<double>(0, (s, a) => s + a.rate) / areas.length * 100).round();
}

/// 달성률·배지·연속 일수(VI_STANDARD 2-8, 베트남어앱 방식).
/// 기록은 저마다의 저장소(L0·회화 완주·문장 말하기·언어감각)를 그대로 읽고, 저장소가 없던 곳(키릴 문자와 발음)은 [mark] 로 적는다.
/// 공부한 날은 [touch] 로 적는다(어떤 연습이든 기록이 남을 때). 저장 키는 모두 새 이름(`ach_*`) — 옛 학습 기록 키는 건드리지 않는다.
class Achieve {
  Achieve._();

  /// 기록이 바뀔 때마다 오른다 — 화면이 이걸 듣고 다시 그린다.
  static final ValueNotifier<int> tick = ValueNotifier<int>(0);

  static String _k(String area) => 'ach_$area';
  static const _kDays = 'ach_days';

  static Future<Set<String>> marks(String area) async => {...?(await Prefs.getInstance()).getStringList(_k(area))};

  static Future<void> mark(String area, String id) async {
    final p = await Prefs.getInstance();
    final s = {...?p.getStringList(_k(area))};
    if (s.add(id)) await p.setStringList(_k(area), s.toList());
    await touch();
  }

  static String _day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 오늘 공부했음을 적는다.
  static Future<void> touch({DateTime? now}) async {
    final p = await Prefs.getInstance();
    final s = {...?p.getStringList(_kDays)};
    if (s.add(_day(now ?? DateTime.now()))) await p.setStringList(_kDays, s.toList());
    tick.value++;
  }

  /// 오늘(오늘 아직 안 했으면 어제)까지 이어진 날 수.
  static int streakOf(Set<String> days, DateTime now) {
    var d = DateTime(now.year, now.month, now.day);
    if (!days.contains(_day(d))) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (days.contains(_day(d))) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  static Future<T> _safe<T>(Future<T> Function() f, T fallback) async {
    try {
      return await f();
    } catch (_) {
      return fallback;
    }
  }

  static (String, Future<AchSnapshot>)? _cache;

  /// 같은 기록 상태에서는 한 번만 계산한다(줄마다 동그라미가 같은 것을 읽는다).
  static Future<AchSnapshot> cached() {
    final k = '${tick.value}:${AchievementService.instance.changes.value}:${DialogueService.instance.revision.value}';
    if (_cache?.$1 == k) return _cache!.$2;
    final f = snapshot();
    _cache = (k, f);
    return f;
  }

  /// 회화 단계 이름 — L1~L4, 번호 없는 단계는 한국어 이름(왕초보·최상급).
  static String dialogueTitle(String region) {
    final l = dialogueLabel(region);
    return l.isNotEmpty ? '$l 회화' : '${DialogueService.levelKo[region] ?? region} 회화';
  }

  static Future<AchSnapshot> snapshot({DateTime? now}) async {
    final p = await Prefs.getInstance();

    // 키릴 문자와 발음 — 열어 본 칸(글자 33 + 강세·약화 규칙)
    final alphaAll = {for (final l in [...kLetters, ...kRules]) l.upper};
    final vowels = {for (final l in kLetters) if (l.kind == LetterKind.vowelHard || l.kind == LetterKind.vowelSoft) l.upper};
    final alphaSeen = (await marks('alpha')).intersection(alphaAll);

    // 언어감각 — 끝낸 회차
    final senseIds = await _safe(() async => [for (final x in SenseCourse.flat(await SenseCourse.load())) if (x.$2['kind'] != 'ref') x.$2['id'] as String], const <String>[]);
    final senseDone = (await _safe(() => SenseCourse.done(), <String>{})).intersection(senseIds.toSet()).length;

    // L0 — 끝낸 묶음, 말할 수 있는 문장
    final l0 = await _safe(() async => (await L0Data.load()).bundles, const []);
    final seen = await L0Progress.seen(), reviewed = await L0Progress.reviewed();
    final l0Done = l0.where((b) => L0Progress.done(b, seen, reviewed)).length;
    final l0Known = (await L0Progress.known()).length;

    // 회화 — 끝까지 들은 편(단계별). 맞춤 회화는 세지 않는다.
    final ach = AchievementService.instance;
    await ach.load();
    await _safe(() => DialogueService.instance.ensureLoaded(), null);
    final byLv = <String, List<bool>>{};
    for (final d in DialogueService.instance.all) {
      if (!RegExp(r'^r[0-5]_').hasMatch(d.id)) continue;
      byLv.putIfAbsent(d.region, () => []).add(ach.isDone(d.id));
    }
    final dlgDone = byLv.values.fold<int>(0, (s, l) => s + l.where((x) => x).length);
    final dlgAll = byLv.values.fold<int>(0, (s, l) => s + l.length);

    // 문장 말하기 — 한 번이라도 통과한 문장(단계 무관)
    final spoken = p.getKeys().where((k) => k.startsWith('speak_best_') && (p.getInt(k) ?? 0) >= 1).length;

    final days = {...?p.getStringList(_kDays)};
    final streak = streakOf(days, now ?? DateTime.now());

    final areas = [
      AchArea('alpha', '🔤', '키릴 문자와 발음', alphaSeen.length, alphaAll.length, '칸'),
      AchArea('sense', '🧠', '언어감각 익히기', senseDone, senseIds.length, '회'),
      AchArea('l0', '🗣️', 'L0 자주 쓰는 문장', l0Done, l0.length, '묶음'),
      for (final lv in const ['R0', 'R1', 'R2', 'R3', 'R4', 'R5'])
        if ((byLv[lv]?.length ?? 0) > 0)
          AchArea('dlg_$lv', '💬', dialogueTitle(lv), byLv[lv]!.where((x) => x).length, byLv[lv]!.length, '편'),
    ];
    bool has(String k) => areas.any((a) => a.key == k && a.complete);
    final badges = [
      AchBadge('alpha1', '🔡', '모음 10개', '키릴 문자에서 모음 10개를 모두 열어 보기', alphaSeen.containsAll(vowels)),
      AchBadge('alpha', '🔤', '글자 박사', '키릴 문자와 발음을 모두 열어 보기', has('alpha')),
      AchBadge('sense1', '🧠', '감각의 시작', '언어감각 한 회 끝내기', senseDone >= 1),
      AchBadge('sense', '🎓', '언어감각 완주', '언어감각을 모두 끝내기', has('sense')),
      AchBadge('l0b1', '🌱', 'L0 첫 묶음', 'L0 첫 묶음 끝내기', l0Done >= 1),
      AchBadge('l0half', '🌿', 'L0 절반', 'L0 묶음을 절반 끝내기', l0.isNotEmpty && l0Done * 2 >= l0.length),
      AchBadge('l0', '🌳', 'L0 완주', 'L0 묶음을 모두 끝내기', has('l0')),
      AchBadge('l0k100', '💯', '문장 100개', '말할 수 있는 L0 문장 100개', l0Known >= 100),
      AchBadge('dlg1', '💬', '첫 회화', '회화 한 편 끝까지 듣기', dlgDone >= 1),
      AchBadge('dlg10', '🗨️', '회화 10편', '회화 10편 끝까지 듣기', dlgDone >= 10),
      AchBadge('dlg30', '📚', '회화 30편', '회화 30편 끝까지 듣기', dlgDone >= 30),
      AchBadge('dlgL1', '🥉', 'L1 정복', 'L1 회화를 모두 듣기', has('dlg_R1')),
      AchBadge('dlgAll', '🏆', '회화 정복', '회화를 모두 듣기', dlgAll > 0 && dlgDone >= dlgAll),
      AchBadge('speak1', '🎉', '첫 말하기', '문장 말하기에서 한 문장 통과하기', spoken >= 1),
      AchBadge('speak30', '🏅', '말하기 30문장', '문장 말하기 30문장 통과하기', spoken >= 30),
      AchBadge('speak100', '🎖️', '말하기 100문장', '문장 말하기 100문장 통과하기', spoken >= 100),
      AchBadge('streak3', '✨', '3일 연속', '3일 이어서 공부하기', streak >= 3),
      AchBadge('streak7', '🔥', '7일 연속', '7일 이어서 공부하기', streak >= 7),
      AchBadge('streak30', '🌟', '30일 연속', '30일 이어서 공부하기', streak >= 30),
      AchBadge('all', '👑', '러시아어 유니버스', '모든 갈래를 100% 채우기', areas.every((a) => a.complete)),
    ];
    return AchSnapshot(areas, badges, streak, days.length);
  }
}
