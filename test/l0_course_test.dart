import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/screens/l0_course_screen.dart';
import 'package:russian_universe/widgets/episode_grammar_intro.dart';
import 'package:russian_universe/widgets/home_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final all = L0Data.parse(File('assets/data/sentences/l0_sentences_ru.json').readAsStringSync());
  final sits = L0Data.parseSits(File('assets/data/sentences/l0_situations.json').readAsStringSync());
  final c = L0Data.arrange(all, sits);
  final places = MapPlace.parse(File('assets/data/map_places.json').readAsStringSync());
  final grammar = EpisodeGrammarIntro.parse(File('assets/data/grammar/points_ru.json').readAsStringSync());

  test('L0 문장: 200개, id 겹침 없음, 뜻·독음·여성판', () {
    expect(all.length, 200);
    expect({for (final e in all) e.id}.length, 200);
    expect(all.every((e) => e.ru.isNotEmpty && e.rd.isNotEmpty && e.ko.isNotEmpty), isTrue);
    expect(all.where((e) => e.ruF != null).every((e) => e.rdF != null), isTrue);
  });

  test('상황 묶음: 200문장을 한 번씩, 묶음 10~13문장, 배우는 차례 = 표 차례', () {
    final ids = [for (final s in sits) ...s.ids];
    expect(ids.length, 200);
    expect(ids.toSet(), {for (final e in all) e.id});
    expect(c.count, sits.length);
    expect(c.count, inInclusiveRange(15, 20));
    expect(c.bundles.every((b) => b.items.length >= 10 && b.items.length <= 13), isTrue, reason: '${[for (final b in c.bundles) b.items.length]}');
    expect([for (final e in c.all) e.id], ids);
    expect({for (final s in sits) s.id}.length, sits.length);
    expect(sits.every((s) => s.title.isNotEmpty), isTrue);
  });

  test('누적 복습 = 앞 묶음 전부', () {
    expect(c.reviewOf(1), isEmpty);
    expect(c.reviewOf(2).length, c.bundle(1).items.length);
    expect(c.reviewOf(3).length, c.bundle(1).items.length + c.bundle(2).items.length);
    expect(c.reviewOf(c.count).length + c.bundle(c.count).items.length, 200);
  });

  test('표가 없거나 모자라도 문장을 잃지 않는다', () {
    final none = L0Data.arrange(all, const []);
    expect(none.count, (200 / L0Data.perBundle).ceil());
    expect(none.bundle(1).items.length, 12);
    expect(none.all.length, 200);
    final part = L0Data.arrange(all, [const L0Sit('a', 'A', 'home', ['s001', 's002', 'zzz'])]);
    expect(part.count, 1);
    expect(part.bundle(1).items.length, 200);
    expect(part.bundle(1).items.take(2).map((e) => e.id), ['s001', 's002']);
  });

  test('지도: 장소 id 겹침 없음·자리 0~1, 묶음의 장소가 모두 지도에 있음', () {
    expect({for (final p in places) p.id}.length, places.length);
    expect(places.every((p) => p.x >= 0 && p.x <= 1 && p.y >= 0 && p.y <= 1 && p.name.isNotEmpty && p.emoji.isNotEmpty), isTrue);
    final ids = {for (final p in places) p.id};
    expect(sits.every((s) => ids.contains(s.place)), isTrue);
    expect(ids.every((id) => sits.any((s) => s.place == id)), isTrue, reason: '빈 장소 핀이 없게');
  });

  test('새 단어: 묶음마다 처음 나오는 L0 낱말, 겹침 없이 L0 전부', () {
    final cliff = json.decode(File('assets/data/cliff/words_ru.json').readAsStringSync())['words'] as List;
    final end = (json.decode(File('assets/data/cliff/levels_ru.json').readAsStringSync())['levels'] as List).first['to'] as int;
    final l0 = {for (final w in cliff.cast<Map<String, dynamic>>()) if ((w['rank'] as int) <= end && w['x'] == null) w['word'] as String};
    final words = [for (final s in sits) ...s.words];
    expect(words.toSet().length, words.length);
    expect(l0.containsAll(words), isTrue, reason: '${words.where((w) => !l0.contains(w))}');
    expect(words.toSet(), l0);
    expect(c.bundle(1).sit.words, isNotEmpty);
  });

  test('문법 한 장: 묶음마다 1~5개, 「외우지 마세요」 안내', () {
    expect(grammar.note, contains('외우지 마세요'));
    expect({for (final p in grammar.points) p.id}.length, grammar.points.length);
    for (final b in c.bundles) {
      final hits = EpisodeGrammarIntro.hitsOf([for (final e in b.items) GrammarLine(e.ru, e.ko)], grammar.points);
      expect(hits, isNotEmpty, reason: b.title);
      expect(hits.length, lessThanOrEqualTo(EpisodeGrammarIntro.max));
    }
    List<String> ids(String ru) => [for (final h in EpisodeGrammarIntro.hitsOf([GrammarLine(ru, '')], grammar.points, max: 99)) h.point.id];
    expect(ids('Ты мо́жешь?'), contains('yn'));
    expect(ids('Что э́то?'), allOf(contains('qwords'), isNot(contains('yn'))));
    expect(ids('У меня́ есть вре́мя.'), contains('u_est'));
    expect(ids('Я была́ до́ма.'), contains('past'));
    expect(ids('Я не зна́ю.'), containsAll(['ne', 'verbend']));
  });

  test('달성률과 칭찬', () {
    final b1 = c.bundle(1).items;
    expect(L0Data.rate({}, b1), 0);
    expect(L0Data.rate({for (final e in b1) e.id}, b1), 100);
    expect(L0Cheer.rate(0, 9), isNull);
    expect(L0Cheer.rate(0, 12), contains('10%'));
    expect(L0Cheer.rate(50, 55), isNull);
    expect(L0Cheer.gap(null, 1), contains('첫 복습'));
    expect(L0Cheer.gap(1, 3), contains('3일째'));
  });

  test('옛 일차 기록(하루 20문장)을 문장 id 로 옮긴다 — 아는 문장은 그대로', () async {
    SharedPreferences.setMockInitialValues({
      'ru_migrated_v1': true,
      'ru_${L0Progress.oldDaysKey}': ['1', '2'],
      'ru_${L0Progress.knownKey}': ['s003', 's150'],
    });
    await L0Progress.migrate(c);
    final seen = await L0Progress.seen();
    expect(seen, {for (final e in all.take(40)) e.id});
    expect(await L0Progress.known(), {'s003', 's150'});
    final rev = await L0Progress.reviewed();
    for (final b in c.bundles) {
      expect(rev.contains(b.sit.id), b.items.every((e) => seen.contains(e.id)), reason: b.title);
    }
    // 한 번만 옮긴다
    await L0Progress.markSeen(['s200']);
    await L0Progress.migrate(c);
    expect((await L0Progress.seen()).length, 41);
    // 끝낸 묶음 = 다 봤고 (둘째부터) 누적 복습까지
    final b1 = c.bundle(1);
    expect(L0Progress.done(b1, {for (final e in b1.items) e.id}, {}), isTrue);
    final b2 = c.bundle(2);
    expect(L0Progress.done(b2, {for (final e in b2.items) e.id}, {}), isFalse);
    expect(L0Progress.done(b2, {for (final e in b2.items) e.id}, {b2.sit.id}), isTrue);
  });
}
