import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/level_label.dart';
import 'package:russian_universe/services/cliff_data.dart';
import 'package:russian_universe/services/memorized_store.dart';

void main() {
  final levels = jsonDecode(File('assets/data/cliff/levels_ru.json').readAsStringSync()) as Map<String, dynamic>;
  final words = (jsonDecode(File('assets/data/cliff/words_ru.json').readAsStringSync()) as Map<String, dynamic>)['words'] as List;

  test('절벽구간(12-03 확정): L0 1~86 · L1 ~460 · L2 ~1,195 · L3 ~1,423 · L4 ~1,706(사람 이름 뺌), L0A·L0B 나눔 없음', () {
    final b = CliffBands.fromLevels(levels);
    expect(b.ends, CliffBands.fallback.ends);
    expect([for (final l in levels['levels'] as List) l['key']], ['L0', 'L1', 'L2', 'L3', 'L4']);
    expect(levels.containsKey('sub'), isFalse);
    expect(levels['cap'], 1706);
    expect(b.ends, [86, 460, 1195, 1423, 1706]);
    expect([for (final r in [1, 86, 87, 460, 461, 1195, 1196, 1423, 1424, 1706, 1707]) cliffLabel(b.regionOf(r))],
        ['L0', 'L0', 'L1', 'L1', 'L2', 'L2', 'L3', 'L3', 'L4', 'L4', kCliffOut]);
    expect(b.rangeOf('R1'), (1, 86));
    expect(b.rangeOf('R2'), (1, 86)); // 옛 L0B 키도 L0 으로
    expect(b.rangeOf('R6'), (1424, 1706));
    expect(b.capLabel, '1,706');
  });

  test('낱말 목록: 1,706위까지 학습, 그 뒤는 2,500위까지 「학습범위 밖」, 강세 칸', () {
    // 뺀 낱말(12-26 tools/data/word_fix_ru.json: 거친 말·글자 토막·잘못 되돌린 꼴)은 줄만 없고, 남은 낱말의 순위는 그대로다.
    expect(words.length, 2465);
    var prev = 0;
    for (final w in words.cast<Map<String, dynamic>>()) {
      expect(w['rank'], greaterThan(prev));
      prev = w['rank'] as int;
      expect(w['x'], prev <= 1706 ? isNull : '학습범위 밖');
      expect(w['ko'], isNotEmpty, reason: '${w['word']}');
      expect(w['stressed'], isA<String>());
      final st = w['stressed'] as String;
      if (st.isNotEmpty) expect(st.replaceAll('\u0301', ''), w['word']);
    }
  });

  test('단어표 바로잡기(12-26): 거친 말·토막은 없고, 고친 철자로 옛 외운 표시가 이어진다', () {
    final fix = jsonDecode(File('tools/data/word_fix_ru.json').readAsStringSync()) as Map<String, dynamic>;
    final has = {for (final w in words) w['word'] as String};
    final drop = {for (final l in (fix['drop'] as Map).values) ...(l as List).cast<String>()};
    expect(has.map((w) => w.replaceAll('ё', 'е')).toSet().intersection(drop), isEmpty);
    expect(has.length, words.length, reason: '같은 낱말이 두 번 나오지 않는다');
    for (final e in (fix['rename'] as Map).entries) {
      final to = (e.value as List).first;
      expect(MemorizedStore.renamed[e.key], to);
      expect(has, contains(to));
      expect(has, isNot(contains(e.key)));
    }
    expect(MemorizedStore.carry(['деньга', 'мама']), {'деньги', 'мама'});
    String rd(String w) => words.firstWhere((x) => x['word'] == w)['reading'] as String;
    expect([for (final w in ['но', 'много', 'вещь', 'майор', 'сделать', 'долг']) rd(w)], ['노', '므노가', '볘시', '마요르', '즈젤라찌', '돌끄']);
  });
}
