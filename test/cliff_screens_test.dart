import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/screens/about_screen.dart';
import 'package:russian_universe/screens/word_freq_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 절벽 단어·앱 소개 화면이 확정 구간(L0~L4, L0A·L0B 없음)을 넘침 없이 그린다(12-03).
void main() {
  Future<void> settle(WidgetTester t, Finder f) async {
    for (var i = 0; i < 40 && f.evaluate().isEmpty; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await t.pump();
    }
  }

  setUp(() => SharedPreferences.setMockInitialValues({'ru_migrated_v1': true}));

  testWidgets('절벽 단어: 칩 L0~L4 · 학습범위 밖', (t) async {
    t.view.physicalSize = const Size(390, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: WordFreqScreen()));
    await settle(t, find.byKey(const ValueKey('cliff-band-L0')));
    expect(find.text('L0 · 1-86'), findsOneWidget);
    expect(find.text('L1 · 87-460'), findsOneWidget);
    expect(find.textContaining('L0A'), findsNothing);
    await t.drag(find.byKey(const ValueKey('cliff-chip-L0')), const Offset(-800, 0));
    await t.pump();
    expect(find.text('L4 · 1,424-1,706'), findsOneWidget);
    await t.ensureVisible(find.byKey(const ValueKey('cliff-chip-X')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('cliff-chip-X')));
    await t.pump();
    expect(find.textContaining('1,707~'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('절벽 단어: 강세 부호 기본 표시, 단추로 숨기고 Prefs 에 남김', (t) async {
    t.view.physicalSize = const Size(390, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    CliffStressPrefs.show.value = true;
    await t.pumpWidget(const MaterialApp(home: WordFreqScreen()));
    await settle(t, find.byKey(const ValueKey('cliff-band-L0')));
    // 타일(격자 안)만 본다 — 앱바 단추 글자에도 강세 부호가 있다.
    Finder tileStress() => find.descendant(of: find.byType(GridView), matching: find.textContaining('\u0301'));
    expect(tileStress(), findsWidgets);
    expect(find.descendant(of: find.byType(GridView), matching: find.text('я')), findsOneWidget); // stressed 가 빈 낱말은 그대로
    await t.tap(find.byKey(const ValueKey('cliff-stress-toggle')));
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await t.pump();
    expect(CliffStressPrefs.show.value, isFalse);
    expect(tileStress(), findsNothing);
    final p = await SharedPreferences.getInstance();
    expect(p.getBool('ru_cliff_show_stress'), isFalse);
    CliffStressPrefs.show.value = true;
    expect(t.takeException(), isNull);
  });

  testWidgets('앱 소개: 다섯 단계 카드와 구간표', (t) async {
    t.view.physicalSize = const Size(390, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: AboutScreen()));
    await settle(t, find.byKey(const ValueKey('about-level-L0')));
    expect(find.byKey(const ValueKey('about-level-L0')), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const ValueKey('about-cliff-table')), 300);
    expect(find.text('1,424-1,706위'), findsOneWidget);
    expect(find.textContaining('L0A'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
