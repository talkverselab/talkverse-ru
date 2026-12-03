import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/level_label.dart';
import 'package:russian_universe/services/cliff_data.dart';

void main() {
  final levels = jsonDecode(File('assets/data/cliff/levels_ru.json').readAsStringSync()) as Map<String, dynamic>;
  final words = (jsonDecode(File('assets/data/cliff/words_ru.json').readAsStringSync()) as Map<String, dynamic>)['words'] as List;

  test('절벽구간(12-03 확정): L0 1~87 · L1 ~466 · L2 ~1,205 · L3 ~1,432 · L4 ~1,713, L0A·L0B 나눔 없음', () {
    final b = CliffBands.fromLevels(levels);
    expect(b.ends, CliffBands.fallback.ends);
    expect([for (final l in levels['levels'] as List) l['key']], ['L0', 'L1', 'L2', 'L3', 'L4']);
    expect(levels.containsKey('sub'), isFalse);
    expect(levels['cap'], 1713);
    expect([for (final r in [1, 87, 88, 466, 467, 1205, 1206, 1432, 1433, 1713, 1714]) cliffLabel(b.regionOf(r))],
        ['L0', 'L0', 'L1', 'L1', 'L2', 'L2', 'L3', 'L3', 'L4', 'L4', kCliffOut]);
    expect(b.rangeOf('R1'), (1, 87));
    expect(b.rangeOf('R2'), (1, 87)); // 옛 L0B 키도 L0 으로
    expect(b.rangeOf('R6'), (1433, 1713));
  });

  test('낱말 목록: 1,713위까지 학습, 그 뒤는 지우지 않고 「학습범위 밖」', () {
    expect(words.length, greaterThan(1713));
    for (var i = 0; i < words.length; i++) {
      final w = words[i] as Map<String, dynamic>;
      expect(w['rank'], i + 1);
      expect(w['x'], i < 1713 ? isNull : '학습범위 밖');
    }
  });
}
