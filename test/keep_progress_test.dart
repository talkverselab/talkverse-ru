import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/prefs.dart';
import 'package:russian_universe/data/db/app_database.dart';
import 'package:russian_universe/data/db/seed_loader.dart';
import 'package:russian_universe/screens/sentence_flashcard_screen.dart' show inScriptOrder;
import 'package:shared_preferences/shared_preferences.dart';

TurnsCompanion _t(String ep, int n, String text) =>
    TurnsCompanion.insert(level: 'L1', episodeId: Value(ep), num: n, speaker: 'A', es: text);

/// 자료를 새로 채워도 학습 기록이 남는다(사용자 2026-12-26).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTest(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  Future<void> learn(TurnRow t) => db.into(db.userProgress).insert(UserProgressCompanion.insert(
      turnId: Value(t.id), learned: const Value(true), favorite: const Value(true), reviewCount: const Value(3), lastReviewed: Value(DateTime(2026, 12, 1))));

  test('앱에 든 자료로 다시 채워도 기록·턴 id 가 그대로다', () async {
    await SeedLoader(db).seedIfNeeded();
    final before = await db.select(db.turns).get();
    expect(before, isNotEmpty);
    await learn(before.first);
    await learn(before.last);
    final saved = await db.select(db.userProgress).get();

    await (await Prefs.getInstance()).remove('db_seeded_v2'); // 채웠다는 표시가 없는 상태 = 자료 번호를 올린 것과 같다
    await (db.update(db.turns)..where((t) => t.id.equals(before.first.id))).write(const TurnsCompanion(es: Value('옛 글')));
    await SeedLoader(db).seedIfNeeded();

    expect(await db.select(db.turns).get(), before, reason: '글은 새 자료로, id 는 그대로');
    expect(await db.select(db.userProgress).get(), saved);
  });

  test('턴이 끼고 빠져도 남은 턴의 기록은 그대로, 없어진 턴의 기록만 버린다', () async {
    final s = SeedLoader(db);
    await s.replaceTurns([_t('a', 1, 'a1'), _t('a', 2, 'a2'), _t('b', 1, 'b1'), _t('b', 2, 'b2')]);
    final old = {for (final t in await db.select(db.turns).get()) t.es: t};
    for (final t in old.values) {
      await learn(t);
    }
    await s.replaceTurns([_t('c', 1, 'c1'), _t('a', 1, 'a1 새 글'), _t('a', 2, 'a2'), _t('a', 3, 'a3'), _t('b', 1, 'b1')]);
    final now = {for (final t in await db.select(db.turns).get()) t.es: t.id};
    expect(now['a1 새 글'], old['a1']!.id);
    expect(now['a2'], old['a2']!.id);
    expect(now['b1'], old['b1']!.id);
    expect({now['c1'], now['a3']}.intersection({for (final t in old.values) t.id}), isEmpty, reason: '없어진 턴의 id 를 새 턴이 쓰면 말하기 기록이 옮겨 붙는다');
    expect({for (final p in await db.select(db.userProgress).get()) p.turnId}, {now['a1 새 글'], now['a2'], now['b1']});
    expect([for (final t in inScriptOrder(await db.select(db.turns).get())) t.es], ['a1 새 글', 'a2', 'a3', 'b1', 'c1']);
  });

  test('넣다가 실패하면 옛 턴과 기록이 그대로 남는다', () async {
    final s = SeedLoader(db);
    await s.replaceTurns([_t('a', 1, 'a1'), _t('a', 2, 'a2')]);
    final before = await db.select(db.turns).get();
    await learn(before.last);
    await db.customStatement("CREATE TRIGGER boom BEFORE INSERT ON turns WHEN NEW.es = 'boom' BEGIN SELECT RAISE(ABORT, 'boom'); END");
    await expectLater(s.replaceTurns([_t('a', 1, 'x'), _t('z', 1, 'boom')]), throwsA(anything));
    expect(await db.select(db.turns).get(), before);
    expect((await db.select(db.userProgress).get()).single.turnId, before.last.id);
  });
}
