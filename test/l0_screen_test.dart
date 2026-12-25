import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/ui_lang.dart';
import 'package:russian_universe/screens/l0_course_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// L0 화면: 지도 핀·상황 목록 → 묶음(새 단어 → 문법 한 장 → 문장) 차례가 넘침 없이 그려진다(12-03).
void main() {
  Future<void> settle(WidgetTester t, Finder f) async {
    for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await t.pump();
    }
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({'ru_migrated_v1': true});
    // 기기 TTS 는 시험에서 없음 — 부르면 그냥 성공
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), (_) async => 1);
  });

  testWidgets('과정 첫 화면: 지도 핀과 상황 목록, 핀을 누르면 그 장소의 묶음', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: L0CourseScreen()));
    await settle(t, find.byKey(const ValueKey('map-pin-park')));
    expect(find.byKey(const ValueKey('l0-map')), findsOneWidget);
    expect(find.text('첫 인사 · 안부'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('map-pin-cafe')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('l0-map-bundle-2')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('묶음: 새 단어 → 문법 한 장(외우지 마세요) → 문장', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: L0BundleScreen(n: 2)));
    await settle(t, find.byKey(const ValueKey('word-intro-skip')));
    expect(find.byKey(const ValueKey('word-intro-count')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('word-intro-skip')));
    await t.pump();
    await settle(t, find.byKey(const ValueKey('grammar-next')));
    expect(find.text('이 묶음의 문법'), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const ValueKey('grammar-note')), 300);
    expect(find.textContaining('외우지 마세요'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('grammar-next')));
    await t.pump();
    await settle(t, find.byKey(const ValueKey('l0-review-box')));
    expect(find.byKey(const ValueKey('l0-review-box')), findsOneWidget);
    expect(find.text('Да.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('묶음 제목: 외국어 화면에서 이어 붙인 제목에 한국어가 섞이지 않음', (t) async {
    UiLang.debugUse('en', {'s': {'짧은 대답': 'Short answers', '새 단어': 'New words'}});
    addTearDown(() => UiLang.debugUse('ko', const {}));
    await t.pumpWidget(const MaterialApp(home: L0BundleScreen(n: 2)));
    await settle(t, find.byKey(const ValueKey('word-intro-skip')));
    expect(find.text('Short answers · New words'), findsOneWidget);
  });
}
