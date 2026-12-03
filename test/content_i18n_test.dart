import 'package:flutter/material.dart' hide Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/tr_text.dart';
import 'package:russian_universe/screens/sense_course_screen.dart' show markedSpans;
import 'package:russian_universe/services/ko_reading.dart';
import 'package:russian_universe/services/learner_prefs.dart';

/// 학습 자료 뜻풀이 번역(서버 묶음 i18n_content) — 앱이 쓰는 자리마다 맞게 나오는지.
void main() {
  // pack_content.py 가 내는 모양: 화면 문구 묶음 뒤에 얹히는 {"s": …, "t": [[{name}→{0} 틀, 번역]]}
  const bundle = {
    's': {
      '이거 뭐야?': 'What is this?',
      '나': 'I, me',
      '비 오는 날 역{에서|2} 너만 우산{이 없었어|1}.': 'On a rainy day {at|2} the station only you {had no|1} umbrella.',
    },
    't': [
      ['나 {0}. 너는?', "I'm {0}. And you?"],
    ],
  };

  tearDown(() {
    UiLang.debugUse('ko', const {});
    LearnerPrefs.name.value = '';
    LearnerPrefs.gender.value = 'male';
  });

  test('뜻풀이는 고른 언어로, 묶음에 없으면 한국어 그대로', () {
    UiLang.debugUse('en', bundle);
    expect(UiLang.tr('이거 뭐야?'), 'What is this?');
    expect(UiLang.tr('묶음에 없는 뜻'), '묶음에 없는 뜻');
  });

  test('{name} 뜻풀이: 한국어 화면은 한글 이름, 번역 화면은 Alex·Stella 를 넣고 틀로 옮긴다', () {
    expect(LearnerPrefs.fill('나 {name}. 너는?', ko: true), '나 알렉스. 너는?');
    UiLang.debugUse('en', bundle);
    final filled = LearnerPrefs.fill('나 {name}. 너는?', ko: true);
    expect(filled, '나 Alex. 너는?');
    expect(UiLang.tr(filled), "I'm Alex. And you?");
    LearnerPrefs.gender.value = 'female';
    expect(UiLang.tr(LearnerPrefs.fill('나 {name}. 너는?', ko: true)), "I'm Stella. And you?");
    // 러시아어 칸은 그대로 키릴 이름
    expect(LearnerPrefs.fill('Я {name}.'), 'Я Сте́лла.');
  });

  test('언어감각 색칠 문장은 통째로 옮긴 뒤 색칠을 나눈다', () {
    UiLang.debugUse('en', bundle);
    final spans = markedSpans(UiLang.tr('비 오는 날 역{에서|2} 너만 우산{이 없었어|1}.'), const TextStyle());
    final text = spans.map((s) => (s as TextSpan).text).join();
    expect(text, 'On a rainy day at the station only you had no umbrella.');
    expect(spans.whereType<TextSpan>().where((s) => s.style?.decoration == TextDecoration.underline).map((s) => s.text), ['at', 'had no']);
  });

  testWidgets('화면 언어가 한국어가 아니면 한글 독음 줄·단추를 그리지 않는다(설정이 켜져 있어도)', (t) async {
    UiLang.debugUse('en', bundle);
    KoReadingPrefs.show.value = true;
    addTearDown(() => KoReadingPrefs.show.value = false);
    expect(KoReadingPrefs.visible, isFalse);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(appBar: AppBar(actions: const [KoReadingToggleAction()]), body: const Column(children: [KoReadingText('나'), Text('나')]))));
    expect(find.text('나'), findsNothing); // 독음은 숨김
    expect(find.text('I, me'), findsOneWidget); // 뜻풀이(그림자 Text)
    expect(find.byType(IconButton), findsNothing); // 「한」 단추도 없음
  });

  testWidgets('한국어 화면에서는 독음 줄이 설정대로 나온다', (t) async {
    UiLang.debugUse('ko', const {});
    KoReadingPrefs.show.value = true;
    addTearDown(() => KoReadingPrefs.show.value = false);
    expect(KoReadingPrefs.visible, isTrue);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(appBar: AppBar(actions: const [KoReadingToggleAction()]), body: const Column(children: [KoReadingText('시스뜨라')]))));
    expect(find.text('시스뜨라'), findsOneWidget);
    expect(find.byType(IconButton), findsOneWidget);
  });
}
