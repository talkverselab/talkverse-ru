import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/theme.dart';
import 'package:russian_universe/screens/dialogue_screen.dart';
import 'package:russian_universe/services/cliff_data.dart';
import 'package:russian_universe/services/dialogue_service.dart';
import 'package:russian_universe/services/entitlement.dart';
import 'package:russian_universe/services/episode_words.dart';
import 'package:russian_universe/widgets/cum_word_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 회화 앞 「새 단어」 → 「문법 한 장」 → 회화(VI_STANDARD 2-4·2-5), 「누적 단어 포함」(2-6), 편 말하기 길(2-7).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({'ru_migrated_v1': true});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), (_) async => 1);
    await DialogueService.instance.ensureLoaded();
  });

  Future<void> settle(WidgetTester t, Finder f) async {
    for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await t.pump();
    }
  }

  Widget app(Widget home) => MaterialApp(theme: AppTheme.light(), home: home);

  test('편별 낱말 표: 앱 안 회화 편이 모두 있고, 낱말은 학습범위 안 절벽 낱말 원형만', () {
    final j = jsonDecode(File('assets/data/cliff/episode_words_ru.json').readAsStringSync()) as Map<String, dynamic>;
    final eps = j['episodes'] as Map<String, dynamic>;
    final cliff = {
      for (final w in (jsonDecode(File('assets/data/cliff/words_ru.json').readAsStringSync())['words'] as List).cast<Map<String, dynamic>>())
        if (w['x'] == null) w['word'] as String,
    };
    for (final d in DialogueService.instance.all.where((d) => RegExp(r'^r[0-5]_').hasMatch(d.id))) {
      expect(eps.containsKey(d.id), isTrue, reason: '${d.id} — tools/build_episode_words_ru.py 를 다시 돌릴 것');
    }
    for (final ws in eps.values) {
      for (final w in (ws as List).cast<String>()) {
        expect(cliff, contains(w));
      }
    }
    for (final v in (j['forms'] as Map<String, dynamic>).values) {
      if (v != '') expect(cliff, contains(v)); // 빈 값 = 칩을 달지 않는 꼴(이름 등)
    }
  });

  test('새 단어: L0 낱말은 빼고 나오는 차례로, 굴절한 꼴도 원형으로 찾음', () async {
    final d = DialogueService.instance.byId('r1_love_a1')!;
    final l0End = (await CliffData.bands()).ends.first;
    final rank = {for (final w in await CliffData.words()) w.word: w.rank};
    final words = await EpisodeWords.newWordsOf(d);
    expect(words, isNotEmpty);
    expect(words.every((w) => rank[w.word]! > l0End), isTrue);
    expect(words.map((w) => w.word), contains('пропадать')); // 원문은 「пропада́л」
    expect(words.map((w) => w.word).toSet().length, words.length);
    final find = await EpisodeWords.lookup();
    expect(find('пропада́ла')?.word, 'пропадать');
    expect(find('Приве́т')?.word, 'привет');
    expect(find('Аня'), isNull);
    // 엉뚱한 낱말에 잇지 않는다(tools/data/chip_fix_ru.json) — 꼴 전체, 그 문장에서만 다른 것, 이름
    expect(find('стой')?.word, 'стоять');
    expect(find('Све́та'), isNull);
    expect(find('стои́т')?.word, 'стоить');
    expect(find('стои́т', 'А кто э́то там стои́т?')?.word, 'стоять');
    expect(find('то', 'Наве́рное, кто́-то тебя́ лю́бит.'), isNull);
  });

  test('새 단어: 편마다 12개까지(사용자 12-03), 넘치면 드문 낱말을 남김', () async {
    for (final d in DialogueService.instance.all.where((d) => d.id.startsWith('r4_') || d.id.startsWith('r5_'))) {
      final all = (await EpisodeWords.lemmasOf(d)).where((w) => w.rank > (CliffBands.fallback.ends.first)).toList();
      final got = await EpisodeWords.newWordsOf(d);
      expect(got.length, all.length > EpisodeWords.maxNew ? EpisodeWords.maxNew : all.length, reason: d.id);
    }
  });

  testWidgets('무료 편: 새 단어 → 문법 한 장(외우지 마세요) → 회화, 말하기 단추', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final d = DialogueService.instance.list(region: 'R1').firstWhere((d) => d.free);
    expect(Entitlement.dialogueLocked(d), isFalse);
    await t.pumpWidget(app(DialogueScreen(dialogue: d)));
    await settle(t, find.byKey(const ValueKey('word-intro-skip')));
    expect(find.byKey(const ValueKey('word-intro-count')), findsOneWidget);
    expect(find.byKey(const ValueKey('word-intro-sound')), findsOneWidget);
    expect(find.byKey(const ValueKey('dlg-speak')), findsNothing);
    await t.tap(find.byKey(const ValueKey('word-intro-skip')));
    await t.pump();
    await settle(t, find.byKey(const ValueKey('grammar-next')));
    expect(find.text('이 편의 문법'), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const ValueKey('grammar-note')), 300);
    expect(find.textContaining('외우지 마세요'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('grammar-next')));
    await t.pump();
    expect(find.text('모든 문장 듣기'), findsOneWidget);
    expect(find.byKey(const ValueKey('dlg-speak')), findsOneWidget); // 문장 말하기(건너뛰기 단추가 있는 화면)
    expect(find.byKey(const ValueKey('cum-words')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('「바로 회화」: 새 단어·문법을 한 번에 건너뜀', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final d = DialogueService.instance.list(region: 'R0').firstWhere((d) => d.free);
    await t.pumpWidget(app(DialogueScreen(dialogue: d)));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('dlg-intro-skip-all')));
    await t.pump();
    expect(find.text('모든 문장 듣기'), findsOneWidget);
  });

  testWidgets('잠긴 편: 새 단어·문법 한 장을 보이지 않고 자물쇠만', (t) async {
    final d = DialogueService.instance.all.firstWhere((d) => RegExp(r'^r[0-5]_').hasMatch(d.id) && !d.free);
    expect(Entitlement.dialogueLocked(d), isTrue);
    await t.pumpWidget(app(DialogueScreen(dialogue: d)));
    await t.pump();
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await t.pump();
    expect(find.byKey(const ValueKey('episode-lock-paywall')), findsOneWidget);
    expect(find.byKey(const ValueKey('word-intro-count')), findsNothing);
    expect(find.byKey(const ValueKey('dlg-intro-skip-all')), findsNothing);
  });

  testWidgets('누적 단어 포함: 켜면 절벽 낱말에 노란 줄, 누르면 단어 카드', (t) async {
    List<String> marked() => [
          for (final w in t.widgetList<Text>(find.byType(Text)))
            if (w.style?.decorationColor == kCumYellow) w.data!,
        ];
    CumWordPrefs.show.value = false;
    await t.pumpWidget(app(const Scaffold(body: Column(children: [CumWordChip(), CumWordText('Приве́т! Ты вчера́ где пропада́л, Аня?', style: TextStyle(fontSize: 16))]))));
    await t.pump();
    expect(marked(), isEmpty);
    await t.tap(find.byKey(const ValueKey('cum-words')));
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
    await t.pump();
    await t.pump();
    expect(CumWordPrefs.show.value, isTrue);
    expect(marked(), ['Приве́т', 'Ты', 'вчера́', 'где', 'пропада́л']);
    await t.tap(find.text('пропада́л'));
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('cum-word-sheet')), findsOneWidget);
    CumWordPrefs.show.value = false;
  });
}
