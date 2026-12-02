import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/screens/l0_course_screen.dart';

void main() {
  final all = L0Data.parse(File('assets/data/sentences/l0_sentences_ru.json').readAsStringSync());

  test('L0 문장: 200개·10일, 하루 20개, 2일차부터 전날까지 누적 복습', () {
    expect(all.length, 200);
    expect({for (final e in all) e.id}.length, 200);
    expect(L0Data.dayCount(all), 10);
    expect(L0Data.newOf(all, 1).length, 20);
    expect(L0Data.reviewOf(all, 1), isEmpty);
    expect(L0Data.reviewOf(all, 3).length, 40);
    expect(L0Data.newOf(all, 10).last.id, all.last.id);
    expect(all.every((e) => e.ru.isNotEmpty && e.rd.isNotEmpty && e.ko.isNotEmpty), isTrue);
    expect(all.where((e) => e.ruF != null).every((e) => e.rdF != null), isTrue);
  });

  test('달성률과 칭찬', () {
    final day1 = L0Data.newOf(all, 1);
    expect(L0Data.rate({}, day1), 0);
    expect(L0Data.rate({day1.first.id}, day1), 5);
    expect(L0Data.rate({for (final e in day1) e.id}, day1), 100);
    expect(L0Data.cheer(100), contains('전부'));
  });
}
