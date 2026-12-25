import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:drift/drift.dart';
import 'package:flutter/services.dart' show rootBundle;
import '../../core/embed_env.dart';
import '../../core/prefs.dart';

import 'app_database.dart';
import '../../services/cliff_data.dart';

class SeedLoader {
  // v1: 초기 시드 (L1 샘플 대화 + 빈도 단어 + 핵심 동사)
  static const _kSeededKey = 'db_seeded_v2'; // v2: 독음(rd) + 회화 초안

  final AppDatabase db;
  SeedLoader(this.db);

  Future<void> seedIfNeeded() async {
    final prefs = await Prefs.getInstance();
    if (prefs.getBool(_kSeededKey) == true) return;

    await _seedWords();
    await _seedVerbs();
    await _seedTurns();

    await prefs.setBool(_kSeededKey, true);
  }

  static String? _s(dynamic v) {
    final t = '$v'.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _seedWords() async {
    final String raw;
    try {
      raw = await rootBundle.loadString(assetPath('assets/data/freq/lang_es_top.csv'));
    } catch (_) {
      return;
    }
    final rows = const CsvToListConverter(eol: '\n').convert(raw);
    final batch = <Insertable<WordRow>>[];
    // header: rank,word,pos,gender,ko,freq,cum_pct,region,cefr
    for (var i = 1; i < rows.length; i++) {
      final row = rows[i];
      if (row.length < 9 || CliffData.hidden.contains('${row[1]}')) continue;
      batch.add(WordsCompanion.insert(
        rank: Value(int.tryParse('${row[0]}') ?? 0),
        word: '${row[1]}',
        pos: Value(_s(row[2])),
        gender: Value(_s(row[3])),
        meaningKo: Value(_s(row[4])),
        freq: Value(double.tryParse('${row[5]}')),
        cumPct: Value(double.tryParse('${row[6]}')),
        region: Value(_s(row[7])),
        cefr: Value(_s(row[8])),
      ));
    }
    await db.batch((b) => b.insertAllOnConflictUpdate(db.words, batch));
  }

  Future<void> _seedVerbs() async {
    final Map<String, dynamic> data;
    try {
      final raw = await rootBundle.loadString(assetPath('assets/data/grammar/verbs_core.json'));
      data = json.decode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final verbs = (data['verbs'] as List?) ?? [];
    final batch = <Insertable<VerbRow>>[];
    for (final v in verbs.whereType<Map>()) {
      batch.add(VerbsCompanion.insert(
        infinitive: v['inf'] as String,
        group: v['group'] as String,
        meaningKo: Value(v['ko'] as String?),
        rank: Value(v['rank'] as int?),
        presentJson: Value(v['present'] != null ? json.encode(v['present']) : null),
        preteriteJson: Value(v['preterite'] != null ? json.encode(v['preterite']) : null),
      ));
    }
    await db.batch((b) => b.insertAllOnConflictUpdate(db.verbs, batch));
  }

  /// L1~L3 전체 턴 시딩. 'episodes' 또는 'dialogues' 키 사용.
  Future<void> _seedTurns() async {
    final batch = <TurnsCompanion>[];
    for (final level in ['L1', 'L2', 'L3']) {
      final Map<String, dynamic> data;
      try {
        final raw = await rootBundle.loadString(assetPath('assets/data/dialogues/$level.json'));
        data = json.decode(raw) as Map<String, dynamic>;
      } catch (_) {
        continue;
      }
      final variety = (data['variety'] as String?) ?? 'es_ES';
      final units = (data['episodes'] as List?) ?? (data['dialogues'] as List?) ?? [];
      for (final ep in units) {
        final epMap = ep as Map<String, dynamic>;
        final epId = epMap['id'] as String?;
        final turns = (epMap['turns'] as List?) ?? [];
        for (final t in turns) {
          final m = t as Map<String, dynamic>;
          batch.add(TurnsCompanion.insert(
            level: level,
            variety: Value(variety),
            episodeId: Value(epId),
            num: m['num'] as int,
            speaker: m['speaker'] as String,
            es: m['es'] as String,
            rd: Value(m['rd'] as String?),
            ko: Value(m['ko'] as String?),
            note: Value(m['note'] as String?),
            tagsJson: Value(m['tags'] != null ? json.encode(m['tags']) : null),
          ));
        }
      }
    }
    if (batch.isNotEmpty) await replaceTurns(batch);
  }

  /// 턴을 새 자료로 바꾼다. 같은 (단계·편·턴 번호)의 턴은 **옛 id 를 그대로** 물려받는다 —
  /// 학습 기록이 턴 id 에 묶여 있어서다(`user_progress` 와, Prefs 의 `speak_best_<턴 id>` 문장 말하기 기록).
  /// 없어진 턴의 기록만 버린다. 한 트랜잭션이라 중간에 앱이 꺼지면 옛 턴과 기록이 그대로 남는다(사용자 2026-12-26).
  Future<void> replaceTurns(List<TurnsCompanion> fresh) => db.transaction(() async {
        final old = {for (final t in await db.select(db.turns).get()) _turnKey(t.level, t.episodeId, t.num): t.id};
        final rows = [
          for (final t in fresh)
            switch (old.remove(_turnKey(t.level.value, t.episodeId.value, t.num.value))) {
              final int id => t.copyWith(id: Value(id)),
              null => t,
            },
        ];
        final gone = old.values.toSet();
        final lost = [for (final p in await db.select(db.userProgress).get()) if (gone.contains(p.turnId)) p.turnId];
        await db.batch((b) {
          for (final id in lost) {
            b.deleteWhere(db.userProgress, (p) => p.turnId.equals(id));
          }
          b.deleteAll(db.turns);
          // 옛 id 를 가진 줄을 먼저 — 새 줄의 id 는 그 뒤 번호로 매겨진다(없어진 턴의 id 를 다시 쓰지 않는다: autoIncrement).
          b.insertAll(db.turns, [...rows.where((t) => t.id.present), ...rows.where((t) => !t.id.present)]);
        });
      });

  static String _turnKey(String level, String? ep, int num) => '$level/$ep/$num';

  Future<int> turnCount() => db.turns.count().getSingle();
  Future<int> verbCount() => db.verbs.count().getSingle();
  Future<int> wordCount() => db.words.count().getSingle();
}
