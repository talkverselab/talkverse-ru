import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/ui_lang.dart';
import 'package:russian_universe/data/db/app_database.dart';
import 'package:russian_universe/embed.dart';
import 'package:russian_universe/services/chunk_index_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 문장 찾기: 화면에 보이는 뜻(고른 언어)으로도 찾는다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => UiLang.debugUse('ko', const {}));

  test('영어 화면에서 영어 뜻으로 찾는다', () async {
    SharedPreferences.setMockInitialValues({'ru_migrated_v1': true});
    appDb = AppDatabase.forTest(NativeDatabase.memory());
    addTearDown(appDb.close);
    final svc = ChunkIndexService.instance;
    await svc.ensureLoaded();
    expect(svc.search('엄마'), isNotEmpty);
    final ko = svc.all.firstWhere((s) => s.ko.contains('엄마')).ko;
    expect(svc.search('zebra mother'), isEmpty);
    UiLang.debugUse('en', {'s': {ko: 'My Zebra Mother'}});
    final hits = svc.search('zebra mother');
    expect(hits.single.sentences.map((s) => s.ko), contains(ko));
    expect(svc.search('ма́ма'), isNotEmpty); // 러시아어로 찾기는 그대로
  });
  test('메모(표현 = 뜻)의 표현이 그 회화에 있다', () {
    String low(Object? s) => '${s ?? ''}'.replaceAll('\u0301', '').toLowerCase();
    final turns = (json.decode(File('assets/data/dialogues/R5/life/r5_life_b3.json').readAsStringSync())['turns'] as List);
    for (final t in turns.where((t) => t['num'] == 3 || t['num'] == 9)) {
      expect(low(t['es']), contains(low(t['note']).split(' = ').first));
    }
  });
}
