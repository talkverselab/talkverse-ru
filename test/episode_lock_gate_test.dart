import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/theme.dart';
import 'package:russian_universe/screens/curriculum_screen.dart';
import 'package:russian_universe/screens/dialogue_screen.dart';
import 'package:russian_universe/services/curriculum_service.dart';
import 'package:russian_universe/services/dialogue_service.dart';
import 'package:russian_universe/services/entitlement.dart';
import 'package:russian_universe/services/purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 편을 여는 화면의 잠금(uk 공지 12-03): 목록만이 아니라 편을 여는 화면이 막는다.
/// 커리큘럼 1단계(free)에는 그 단계의 편이 전부 들어 있으므로, 코스 길(편 연습)로 들어와도 유료 편은 잠겨야 한다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({'ru_migrated_v1': true});
    await DialogueService.instance.ensureLoaded();
    final svc = CurriculumService.instance;
    svc.usePlan(CurriculumPlan.fromJson(await svc.debugAssetPlan()));
  });
  tearDown(() => Purchase.owned.value = const {});

  Widget app(Widget home) => MaterialApp(theme: AppTheme.light(), home: home);
  final lockButton = find.byKey(const ValueKey('episode-lock-paywall'));

  /// 커리큘럼 1단계(무료 단계)에 들어 있지만 편 파일에 free 가 없는 편.
  Dialogue paidInFreeStage() {
    final plan = CurriculumService.instance.plan!;
    final stage1 = plan.stages.firstWhere((s) => s.n == 1);
    expect(stage1.free, isTrue, reason: '서버 커리큘럼의 단계 free 값은 그대로 둔다');
    return stage1.dialogueIds.map(DialogueService.instance.byId).whereType<Dialogue>().firstWhere((d) => !d.free);
  }

  testWidgets('회화 읽기 화면: 유료 편은 본문 대신 자물쇠 · 이어서 읽기·열람 기록 없음', (tester) async {
    final d = paidInFreeStage();
    final before = DialogueService.instance.lastOpenedId;
    await tester.pumpWidget(app(DialogueScreen(dialogue: d)));
    await tester.pump();
    expect(Entitlement.dialogueLocked(d), isTrue);
    expect(lockButton, findsOneWidget);
    expect(find.text(d.turns.first.tl), findsNothing);
    expect(DialogueService.instance.lastOpenedId, before);
  });

  testWidgets('커리큘럼 편 연습(코스 길): 무료 단계 안의 유료 편도 잠김', (tester) async {
    final d = paidInFreeStage();
    await tester.pumpWidget(app(CurriculumPracticeScreen(dialogue: d)));
    await tester.pump();
    expect(lockButton, findsOneWidget);
    expect(find.text('① 전체 듣기 ② 줄을 눌러 따라 말하기 ③ 확인 문제'), findsNothing);
  });

  testWidgets('무료 편·이용권이 있으면 열림', (tester) async {
    final free = DialogueService.instance.list(region: 'R1').firstWhere((d) => d.free);
    await tester.pumpWidget(app(CurriculumPracticeScreen(dialogue: free)));
    await tester.pump();
    expect(lockButton, findsNothing);

    Purchase.owned.value = const {'lang_ru_life': 0};
    final paid = paidInFreeStage();
    expect(Entitlement.dialogueLocked(paid), isFalse);
    await tester.pumpWidget(app(CurriculumPracticeScreen(key: UniqueKey(), dialogue: paid)));
    await tester.pump();
    expect(lockButton, findsNothing);
  });

  test('정규과정(12-03 공지): 이용권이 없으면 레벨의 편 = 열 수 있는 편만, 이용권을 사면 전부', () {
    final svc = CurriculumService.instance;
    final all1 = svc.levelList('1', true);
    final open1 = svc.levelList('1');
    expect(open1.length, lessThan(all1.length));
    expect(open1.every((d) => d.free), isTrue);
    expect(svc.levels, contains('5'));
    expect(svc.levelList('5').length, lessThan(svc.levelList('5', true).length)); // 최상급도 다섯 편만(사용자 12-03)
    Purchase.owned.value = const {'lang_ru_life': 0};
    expect(svc.levelList('1').length, all1.length);
  });

  test('정규과정: 열 수 있는 편을 다 통과하면 레벨 완료 · 시험 통과가 잠긴 편을 통과로 치지 않음', () {
    final svc = CurriculumService.instance;
    final st = svc.state;
    final saved = st.passedDialogues.toList();
    final savedCourse = st.course;
    try {
      final all1 = svc.levelList('1', true);
      final paid = all1.firstWhere((d) => !d.free);
      final open = svc.levelList('1');
      st.course = Course('t', [...open.map((d) => d.id), paid.id], practiced: open.map((d) => d.id).toList());
      st.passedDialogues.clear();
      expect(st.recordExam(10, 10, const {}, '2026-12-03'), isTrue);
      expect(st.passedDialogues, isNot(contains(paid.id)));
      expect(svc.levelDone('1'), isTrue);
      Purchase.owned.value = const {'lang_ru_life': 0};
      expect(svc.levelDone('1'), isFalse); // 이용권을 사면 잠겼던 편이 다시 들어온다
    } finally {
      st.passedDialogues
        ..clear()
        ..addAll(saved);
      st.course = savedCourse;
    }
  });
}
