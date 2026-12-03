import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/screens/opi_practice_screen.dart';
import 'package:russian_universe/services/purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// OPI·OPIc 실전연습(12-03, 베트남어앱 방식 + 고급 단계): 자료 꼴 · 채우기(격·성·조사) · 잠금 · 화면 흐름.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final topics = OpiPractice.parse(File('assets/data/opi/practice_ru.json').readAsStringSync());
  Map<String, dynamic> slotsOf(Map<String, dynamic> t) => {for (final s in t['slots'] as List) (s as Map)['id'] as String: s};

  test('자료: 주제 15개 이상, 세 단계 모두 있고 책·출처 표기 없음', () {
    expect(topics.length, greaterThanOrEqualTo(15));
    expect({for (final t in topics) t['id']}.length, topics.length);
    for (final t in topics) {
      for (final lv in OpiPractice.levels) {
        expect((t[lv] as List).length, greaterThanOrEqualTo(4), reason: '${t['id']} $lv');
      }
    }
    final raw = File('assets/data/opi/practice_ru.json').readAsStringSync();
    expect(raw.contains('`'), isFalse); // 강세 표시는 U+0301 로 바뀌어 있어야
    expect(raw.contains('́'), isTrue);
  });

  test('모든 보기·두 성으로 채워도 칸·<>·조사 표시가 남지 않는다', () {
    for (final t in topics) {
      final slots = slotsOf(t);
      for (var k = 0; k < 7; k++) {
        final ans = {
          for (final s in t['slots'] as List)
            (s as Map)['id'] as String: s['options'] == null ? 'Alex' : ((s['options'] as List)[k % (s['options'] as List).length] as Map)['ko'] as String,
        };
        for (final lv in OpiPractice.levels) {
          for (final l in t[lv] as List) {
            for (final f in [false, true]) {
              final ru = OpiPractice.fillRu((l as Map)['ru'] as String, slots, ans, female: f), ko = OpiPractice.fillKo(l['ko'] as String, slots, ans);
              expect(RegExp(r'[{}<>|\[\]]').hasMatch('$ru $ko'), false, reason: '$ru | $ko');
              expect(ru[0], ru[0].toUpperCase());
            }
          }
        }
      }
    }
  });

  test('격·성·조사가 고른 말에 맞는다', () {
    final intro = topics.firstWhere((t) => t['id'] == 'intro'), s = slotsOf(intro);
    final city = (intro['basic'] as List).cast<Map>().firstWhere((l) => (l['ru'] as String).contains('{city:в}'));
    expect(OpiPractice.speakable(OpiPractice.fillRu(city['ru'] as String, s, {'city': '모스크바'})), 'Я живу в Москве.');
    final job = (intro['basic'] as List).cast<Map>().firstWhere((l) => l['ru'] == 'Я {job}.');
    expect(OpiPractice.speakable(OpiPractice.fillRu(job['ru'] as String, s, {'job': '대학생'})), 'Я студент.');
    expect(OpiPractice.speakable(OpiPractice.fillRu(job['ru'] as String, s, {'job': '대학생'}, female: true)), 'Я студентка.');
    final trip = topics.firstWhere((t) => t['id'] == 'trip'), ts = slotsOf(trip);
    final first = (trip['basic'] as List).first as Map;
    expect(OpiPractice.speakable(OpiPractice.fillRu(first['ru'] as String, ts, {'when': '작년에', 'place': '모스크바'}, female: true)), 'В прошлом году я ездила в Москву.');
    final home = topics.firstWhere((t) => t['id'] == 'home'), hs = slotsOf(home);
    final near = (home['basic'] as List).cast<Map>().firstWhere((l) => (l['ko'] as String).contains('{near}'));
    expect(OpiPractice.fillKo(near['ko'] as String, hs, {'near': '공원'}), '집 근처에는 공원이 있습니다.');
    expect(OpiPractice.fillKo(near['ko'] as String, hs, {'near': '큰 마트'}), '집 근처에는 큰 마트가 있습니다.');
    expect(OpiPractice.batchim('서울'), 8);
  });

  testWidgets('화면: 고급 답안을 골라 질문에 답하면 답안이 만들어지고 외우기까지', (tester) async {
    SharedPreferences.setMockInitialValues({'ru_migrated_v1': true});
    Purchase.owned.value = const {};
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final t = topics.first;
    await tester.pumpWidget(MaterialApp(home: OpiPracticeScreen(topic: t)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('opi-level-advanced')));
    await tester.pumpAndSettle();
    // 성 → 이름(직접 입력) → 나머지는 첫 보기
    for (var i = 0; i < 12; i++) {
      if (find.byKey(const ValueKey('opi-memorize')).evaluate().isNotEmpty) break;
      final text = find.byKey(const ValueKey('opi-text'));
      if (text.evaluate().isNotEmpty) {
        await tester.enterText(text, 'Alex');
        await tester.tap(find.byKey(const ValueKey('opi-text-ok')));
      } else {
        final tiles = find.byType(ListTile);
        expect(tiles, findsWidgets, reason: 'step $i');
        await tester.tap(tiles.first);
      }
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const ValueKey('opi-memorize')), findsOneWidget);
    expect(find.textContaining('Alex'), findsWidgets);
    await tester.ensureVisible(find.byKey(const ValueKey('opi-memorize')));
    await tester.tap(find.byKey(const ValueKey('opi-memorize')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('opi-card')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('opi-card-ru')), findsOneWidget);
    final saved = (await SharedPreferences.getInstance()).getKeys().where((k) => k.contains('opi_practice_${t['id']}'));
    expect(saved, isNotEmpty);
    expect(jsonDecode((await SharedPreferences.getInstance()).getString(saved.first)!)['level'], 'advanced');
  });
}
