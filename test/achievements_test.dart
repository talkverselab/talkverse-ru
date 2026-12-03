import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/theme.dart';
import 'package:russian_universe/screens/achievement_screen.dart';
import 'package:russian_universe/services/achievement_service.dart';
import 'package:russian_universe/services/achievements.dart';
import 'package:russian_universe/services/cyrillic_phonetics.dart';
import 'package:russian_universe/services/dialogue_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 달성률·배지(VI_STANDARD 2-8): 전체 % · 갈래별 막대 · 배지 20개 · 연속 일수.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({'ru_migrated_v1': true}));

  test('연속 일수: 오늘(없으면 어제)부터 거꾸로 이어진 날', () {
    final now = DateTime(2026, 12, 3, 10);
    expect(Achieve.streakOf({'2026-12-03', '2026-12-02', '2026-12-01', '2026-11-29'}, now), 3);
    expect(Achieve.streakOf({'2026-12-02', '2026-12-01'}, now), 2); // 오늘 아직 안 함
    expect(Achieve.streakOf({'2026-11-30'}, now), 0);
  });

  test('배지 20개 · 갈래(글자·언어감각·L0·회화 단계) · 기록이 쌓이면 오름', () async {
    var s = await Achieve.snapshot(now: DateTime(2026, 12, 3));
    expect(s.badges.length, 20);
    expect(s.badges.map((b) => b.id).toSet().length, 20);
    expect(s.area('alpha')!.total, kLetters.length + kRules.length);
    expect(s.area('l0')!.total, greaterThan(0));
    expect(s.area('dlg_R1'), isNotNull);
    expect(s.overall, 0);
    expect(s.earned, 0);

    for (final l in kLetters.where((l) => l.kind == LetterKind.vowelHard || l.kind == LetterKind.vowelSoft)) {
      await Achieve.mark('alpha', l.upper);
    }
    await AchievementService.instance.markEpisodeDone(DialogueService.instance.list(region: 'R1').first.id);
    await Achieve.touch(now: DateTime(2026, 12, 2));
    await Achieve.touch(now: DateTime(2026, 12, 1));
    s = await Achieve.snapshot(now: DateTime(2026, 12, 3));
    expect(s.area('alpha')!.done, 10);
    expect(s.badges.firstWhere((b) => b.id == 'alpha1').earned, isTrue);
    expect(s.badges.firstWhere((b) => b.id == 'dlg1').earned, isTrue);
    expect(s.area('dlg_R1')!.done, 1);
    expect(s.overall, greaterThan(0));
  });

  testWidgets('달성률 탭·홈 요약 띠가 그려짐', (t) async {
    await t.pumpWidget(MaterialApp(theme: AppTheme.light(), home: const Scaffold(body: Column(children: [AchSummaryCard(), Expanded(child: AchievementPane())]))));
    for (var i = 0; i < 40 && find.byKey(const ValueKey('ach-overall')).evaluate().isEmpty; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await t.pump();
    }
    expect(find.byKey(const ValueKey('ach-summary')), findsOneWidget);
    expect(find.byKey(const ValueKey('ach-overall')), findsOneWidget);
    expect(find.byKey(const ValueKey('ach-area-alpha')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
