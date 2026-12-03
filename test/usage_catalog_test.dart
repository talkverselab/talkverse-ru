import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/screens/l0_course_screen.dart';
import 'package:russian_universe/screens/opi_practice_screen.dart';
import 'package:russian_universe/services/curriculum_service.dart';
import 'package:russian_universe/services/dialogue_service.dart';
import 'package:russian_universe/services/entitlement.dart';
import 'package:russian_universe/services/usage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 화면 목록(tool/usage_catalog.json, USAGE_LOG.md §5) — 앱 잠금(Entitlement)과 같은 기준으로 만든다.
///   다시 내보내기: `USAGE_CATALOG_WRITE=1 flutter test test/usage_catalog_test.dart` → uk 에 알려 올림(tools/usage_catalog.sh ru <파일>).
///   그냥 돌리면 파일이 지금 앱과 같은지만 본다(내용·잠금이 바뀌었는데 안 내보냈으면 실패).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Map<String, dynamic>> build() async {
    SharedPreferences.setMockInitialValues({'ru_migrated_v1': true});
    await DialogueService.instance.ensureLoaded();
    final svc = CurriculumService.instance;
    svc.usePlan(CurriculumPlan.fromJson(await svc.debugAssetPlan()));
    final pages = <Map<String, String>>[];
    String tier(bool free) => free ? 'free' : 'pro';
    final ds = [...DialogueService.instance.all]..sort((a, b) => a.id.compareTo(b.id));
    for (final d in ds) {
      pages.add({'page': Usage.dialogueId(d), 'tier': tier(Entitlement.dialogueFree(d)), 'title': d.title});
    }
    final steps = Directory('assets/data/grammar').listSync().whereType<File>().where((f) => RegExp(r'lesson\d+\.json$').hasMatch(f.path))
        .map((f) => json.decode(f.readAsStringSync()) as Map<String, dynamic>).toList()
      ..sort((a, b) => (a['lesson'] as num).compareTo(b['lesson'] as num));
    for (final g in steps) {
      final n = (g['lesson'] as num).toInt();
      pages.add({'page': Usage.grammarId(n), 'tier': tier(Entitlement.grammarStepFree(n)), 'title': g['title'] as String});
    }
    final sense = json.decode(File('assets/data/grammar/sense_course.json').readAsStringSync()) as Map<String, dynamic>;
    final levels = (sense['levels'] as List).cast<Map<String, dynamic>>();
    for (var i = 0; i < levels.length; i++) {
      for (final ls in (levels[i]['lessons'] as List).cast<Map<String, dynamic>>()) {
        pages.add({'page': Usage.senseId(ls['id'] as String), 'tier': tier(Entitlement.senseLevelFree(i + 1)), 'title': ls['title'] as String});
      }
    }
    final l0 = L0Data.arrange(L0Data.parse(File('assets/data/sentences/l0_sentences_ru.json').readAsStringSync()),
        L0Data.parseSits(File('assets/data/sentences/l0_situations.json').readAsStringSync()));
    for (final b in l0.bundles) {
      pages.add({'page': Usage.l0Id(b.n), 'tier': 'free', 'title': 'L0 ${b.n}. ${b.title}'});
    }
    // OPI·OPIc 실전연습 — 첫 주제 free(맛보기), 나머지 exam(「프로+OPI」·언어 평생·종합)
    final opi = OpiPractice.parse(File('assets/data/opi/practice_ru.json').readAsStringSync());
    for (var i = 0; i < opi.length; i++) {
      pages.add({'page': Usage.opiId(opi[i]['id'] as String), 'tier': Entitlement.opiLocked(i) ? 'exam' : 'free', 'title': 'OPI·OPIc ${opi[i]['title']}'});
    }
    final ver = RegExp(r'^version:\s*\S+\+(\d+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync());
    return {'build': int.parse(ver!.group(1)!), 'pages': pages};
  }

  test('화면 목록 — 앱 잠금과 같고, ID 꼴·겹침 없음', () async {
    final now = await build();
    final f = File('tool/usage_catalog.json');
    if (Platform.environment['USAGE_CATALOG_WRITE'] == '1') {
      f.writeAsStringSync('${const JsonEncoder.withIndent(' ').convert(now)}\n');
    }
    final saved = json.decode(f.readAsStringSync()) as Map<String, dynamic>;
    expect(jsonEncode(saved['pages']), jsonEncode(now['pages']), reason: '내용·잠금이 바뀜 — USAGE_CATALOG_WRITE=1 로 다시 내보내고 uk 에 알릴 것');
    final pages = (saved['pages'] as List).cast<Map<String, dynamic>>();
    final re = RegExp(r'^[\w./:#-]{1,120}$');
    expect(pages.every((p) => re.hasMatch(p['page'] as String)), isTrue);
    expect({for (final p in pages) p['page']}.length, pages.length);
    expect(pages.where((p) => p['tier'] == 'pro'), isNotEmpty);
    expect(pages.any((p) => p['page'] == 'sense/L5-talk' && p['tier'] == 'free'), isTrue);
    expect(pages.any((p) => p['page'] == 'sense/L6-talk' && p['tier'] == 'pro'), isTrue);
    expect(pages.where((p) => p['page'].toString().startsWith('opi/')).map((p) => p['tier']).toSet(), {'free', 'exam'});
    expect(pages.where((p) => p['page'].toString().startsWith('opi/') && p['tier'] == 'free').length, 1);
  });

  test('환불 기준 문구 — 숫자는 한 곳', () {
    expect(Usage.refundLine(), contains('${Usage.refundCutPct}%'));
    expect(Usage.refundLine(40), contains('40%'));
  });
}
