import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/screens/alphabet_screen.dart';
import 'package:russian_universe/screens/appendix_screen.dart';
import 'package:russian_universe/screens/keyboard_practice_screen.dart';
import 'package:russian_universe/screens/l0_course_screen.dart';
import 'package:russian_universe/screens/paywall_screen.dart';
import 'package:russian_universe/services/cliff_data.dart';
import 'package:russian_universe/services/cyrillic_phonetics.dart';
import 'package:russian_universe/services/purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 주간 점검 2-10 결제 문구 · 2-13 부록(그림 낱말 카드 · 키보드 연습) · 2-14 글자와 발음(글자 띠 · 조음도 · L0·L1 예시).
void main() {
  Future<void> settle(WidgetTester t, Finder f) async {
    for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await t.pump();
    }
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({'ru_migrated_v1': true});
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), (_) async => 1);
    AlphabetScreen.muted = true;
    TypingScreen.muted = true;
  });

  List<CliffWord> cliff() => [
        for (final w in (jsonDecode(File('assets/data/cliff/words_ru.json').readAsStringSync())['words'] as List).cast<Map<String, dynamic>>())
          CliffWord(w['rank'] as int, w['word'] as String, w['reading'] as String? ?? '', w['ko'] as String? ?? '', w['x'] as String?,
              stressed: w['stressed'] as String? ?? ''),
      ];

  group('2-10 결제 화면', () {
    test('평생 이용권은 규격 문구 그대로(덧붙이지 않음) · 프로+OPI 만 OPI·OPIc 포함', () {
      expect(PaywallScreen.title(const Plan('lang_ru_life', 0, 65000, listKrw: 92900)), '평생 이용권(서비스 운영 기간 동안)');
      expect(PaywallScreen.title(const Plan('lang_ru_exam_1m', 1, 5900, listKrw: 8400, exam: true)), '프로+OPI 1개월 · OPI·OPIc 포함');
      expect(PaywallScreen.title(const Plan('all_life', 0, 329000, listKrw: 469000, bundle: true)), '종합 패키지 평생 — 모든 언어(서비스 운영 기간 동안)');
    });

    testWidgets('환불 한 줄이 보인다', (t) async {
      t.view.physicalSize = const Size(390, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Purchase.plans = const [Plan('lang_ru_1m', 1, 3900, listKrw: 5500), Plan('lang_ru_life', 0, 65000, listKrw: 92900)];
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: PaywallScreen())));
      await t.pump();
      expect(find.text('환불 심사 때 이용 기록이 스토어에 제공될 수 있습니다.'), findsOneWidget);
      expect(find.text('평생 이용권(서비스 운영 기간 동안)'), findsOneWidget);
    });
  });

  group('2-14 글자와 발음', () {
    test('네 단계가 33자를 한 번씩 담고, 끝 단계에 읽기 규칙', () {
      final all = [for (final s in kAlphaSteps) ...alphaUnits(s.$1)];
      final letters = [for (final l in all) if (l.kind != LetterKind.rule) l.upper];
      expect(letters.toSet().length, 33);
      expect(letters.length, 33);
      expect(alphaUnits(4).where((l) => l.kind == LetterKind.rule).length, kRules.length);
    });

    test('소리 있는 글자는 모두 조음도가 있고 그림 파일이 있다(CC0 판)', () {
      for (final l in kLetters.where((l) => l.kind != LetterKind.sign || l.upper == 'Ь')) {
        final sg = kSagittal[l.upper];
        expect(sg, isNotNull, reason: l.upper);
        expect(File('assets/images/sagittal/${sg!.$1}.svg').existsSync(), isTrue, reason: sg.$1);
      }
      expect(File('assets/images/sagittal/README.md').readAsStringSync(), contains('CC0'));
    });

    test('예시 낱말은 L0·L1(460위까지) 중 그 글자가 든 낱말, 그 글자로 시작하는 것 먼저', () {
      final w = cliff();
      final d = kLetters.firstWhere((l) => l.upper == 'Д');
      final ex = alphaExamples(d, w, 460);
      expect(ex, isNotEmpty);
      expect(ex.length, lessThanOrEqualTo(12));
      expect(ex.every((x) => x.rank <= 460 && x.x == null && x.word.toLowerCase().contains('д')), isTrue);
      expect(ex.first.word.startsWith('д'), isTrue);
      // 모음·자음 33자 중 부호를 뺀 31자는 L0·L1 예시가 하나 이상
      for (final l in kLetters.where((l) => l.kind != LetterKind.sign)) {
        expect(alphaExamples(l, w, 460), isNotEmpty, reason: l.upper);
      }
    });

    testWidgets('글자 띠에서 고르면 아래(머리 칸·조음도·예시)가 바뀐다', (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: AlphabetScreen()));
      await settle(t, find.byKey(const ValueKey('alpha-ex-мама')));
      expect(find.textContaining('А а · а'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('alpha-step-3')));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('alpha-pick-Ж')));
      await t.pump();
      expect(find.textContaining('Ж ж · жэ'), findsOneWidget);
      await t.scrollUntilVisible(find.byKey(const ValueKey('sagittal-sh_apical')), 200, scrollable: find.byType(Scrollable).last);
      expect(find.byKey(const ValueKey('artic-spot')), findsOneWidget);
      expect(find.textContaining('가장 가까운 소리의 그림'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('alpha-step-4')));
      await t.pump();
      expect(find.byKey(const ValueKey('alpha-pick-о→а')), findsOneWidget);
      await t.pump(const Duration(seconds: 2));
      expect(t.takeException(), isNull);
    });
  });

  group('2-13 부록', () {
    test('그림 낱말 묶음: 모두 절벽 L0~L2(1,195위까지) 학습 낱말이고 겹치지 않음', () {
      final by = {for (final w in cliff()) w.word: w};
      final units = (jsonDecode(File('assets/data/wordsets/picture_ru.json').readAsStringSync())['units'] as List).cast<Map<String, dynamic>>();
      final all = [for (final u in units) ...(u['words'] as List).cast<String>()];
      expect(all.length, greaterThanOrEqualTo(150));
      expect(all.toSet().length, all.length);
      for (final w in all) {
        expect(by[w], isNotNull, reason: w);
        expect(by[w]!.rank <= 1195 && by[w]!.x == null && by[w]!.ko.isNotEmpty, isTrue, reason: w);
      }
      for (final u in units) {
        expect(PictureWords.titles[u['id']], isNotNull, reason: u['id'] as String);
      }
    });

    test('키보드 견주기: 대소문자·강세·문장부호·ё 를 보지 않는다', () {
      expect(kbdSame('спасибо', 'Спаси́бо.'), isTrue);
      expect(kbdSame('еще раз', 'Ещё раз!'), isTrue);
      expect(kbdSame('спасиба', 'Спаси́бо.'), isFalse);
    });

    testWidgets('부록 → 그림 카드 묶음 → 카드·플래시카드', (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: AppendixScreen()));
      expect(find.byKey(const ValueKey('appendix-keyboard')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('appendix-pictures')));
      await t.pumpAndSettle();
      await settle(t, find.byKey(const ValueKey('pic-unit-food-1')));
      await t.tap(find.byKey(const ValueKey('pic-unit-food-1')));
      await t.pumpAndSettle();
      await settle(t, find.byKey(const ValueKey('pic-card-хлеб')));
      expect(find.byKey(const ValueKey('pic-flash')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('pic-flash')));
      await t.pump();
      await settle(t, find.text('외웠어요'));
      expect(find.text('외웠어요'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('키보드 연습: 자판 · 묶음 → 문장을 맞게 치면 다음으로', (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: KeyboardPracticeScreen()));
      await settle(t, find.byKey(const ValueKey('kbd-b1')));
      expect(find.byKey(const ValueKey('kbd-layout')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('kbd-b1')));
      await t.pumpAndSettle();
      final title = find.textContaining('1/');
      expect(title, findsOneWidget);
      final first = (await t.runAsync(() => L0Data.load()))!.bundles.first.items.first.text;
      await t.enterText(find.byKey(const ValueKey('kbd-input')), first.toLowerCase().replaceAll('\u0301', ''));
      await t.pump();
      expect(find.text('다음'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('kbd-next')));
      await t.pump();
      expect(find.textContaining('2/'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
