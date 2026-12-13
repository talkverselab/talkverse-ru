import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/services/curriculum_service.dart';
import 'package:russian_universe/services/dialogue_service.dart';
import 'package:russian_universe/services/entitlement.dart';
import 'package:russian_universe/services/purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 이용권 잠금 경계(PAYWALL_SPEC, 2026-11-23 · 회화는 12-03 베트남어 방식): 1단계 열림 · 2단계 잠김 · 이용권 있으면 열림.
/// 회화 편은 편 파일의 `free` — 왕초보(R0) 전부 · L1(R1) 절반 · L2~L4(R2~R4) 다섯 편씩 · 최상급(R5) 다섯 편(사용자 12-03).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({'ru_migrated_v1': true});
    await DialogueService.instance.ensureLoaded();
    final svc = CurriculumService.instance;
    svc.usePlan(CurriculumPlan.fromJson(await svc.debugAssetPlan()));
  });
  tearDown(() => Purchase.owned.value = const {});

  test('이용권 없음: 1단계·무료 표시 편·문법 1~2·언어감각 S1~S5 만 열림(11-29 전 언어 S5 통일)', () {
    Purchase.owned.value = const {};
    expect(Entitlement.premium, isFalse);
    expect(Entitlement.levelFree('1'), isTrue);
    expect(Entitlement.levelFree('2'), isFalse);
    expect(Entitlement.levelFree('5'), isFalse);
    expect(Entitlement.dialogueFree(DialogueService.instance.list(region: 'R1').first), isTrue);
    expect(Entitlement.dialogueFree(DialogueService.instance.list(region: 'R2').first), isTrue);
    expect(Entitlement.dialogueFree(DialogueService.instance.list(region: 'R2').last), isFalse);
    expect(Entitlement.grammarStepFree(2), isTrue);
    expect(Entitlement.grammarStepFree(3), isFalse);
    expect(Entitlement.senseLevelFree(5), isTrue);
    expect(Entitlement.senseLevelFree(6), isFalse);
  });

  test('OPI·OPIc(프로+OPI, 12-03): 첫 주제만 무료 — 프로(1m·3m·1y)로는 안 열리고 exam·언어 평생·종합이 연다', () {
    Purchase.owned.value = const {};
    expect(Entitlement.opiLocked(0), isFalse);
    expect(Entitlement.opiLocked(1), isTrue);
    Purchase.owned.value = const {'lang_ru_1y': 9999999999999};
    expect(Entitlement.premium, isTrue);
    expect(Entitlement.exam, isFalse);
    expect(Entitlement.opiLocked(1), isTrue);
    for (final id in ['lang_ru_exam_1m', 'lang_ru_exam_3m', 'lang_ru_exam_1y', 'lang_ru_life', 'all_1y', 'all_life']) {
      Purchase.owned.value = {id: id.endsWith('life') ? 0 : 9999999999999};
      expect(Entitlement.exam, isTrue, reason: id);
      expect(Entitlement.premium, isTrue, reason: id);
      expect(Entitlement.opiLocked(5), isFalse, reason: id);
    }
    Purchase.owned.value = const {'lang_ru_exam_1m': 1}; // 만료
    expect(Entitlement.exam, isFalse);
    Purchase.owned.value = const {'lang_vi_exam_1y': 9999999999999}; // 다른 언어
    expect(Entitlement.exam, isFalse);
  });

  test('러시아어 이용권 또는 종합 이용권이 있으면 열림, 다른 언어 이용권·만료는 아님', () {
    Purchase.owned.value = const {'lang_ru_life': 0};
    expect(Entitlement.premium, isTrue);
    Purchase.owned.value = const {'all_1y': 9999999999999};
    expect(Entitlement.premium, isTrue);
    Purchase.owned.value = const {'lang_ja_life': 0};
    expect(Entitlement.premium, isFalse);
    Purchase.owned.value = const {'lang_ru_1m': 1};
    expect(Entitlement.premium, isFalse);
  });

  test('무료 편 수(12-03): 왕초보 전부 · L1 절반 · L2~L4 다섯 편씩 · 최상급 다섯 편, 앞쪽 편부터', () {
    final svc = DialogueService.instance;
    int free(String r) => svc.list(region: r).where(Entitlement.dialogueFree).length;
    expect(free('R0'), svc.count('R0'));
    // 처음 15편의 절반(사용자 12-03) — 뒤에 더한 새 편은 무료가 아님. 토크버스 필수 회화(series)는 따로 전부 무료(12-14)
    expect(svc.list(region: 'R1').where((d) => !d.essential).where(Entitlement.dialogueFree).length, 8);
    expect(svc.essentials.every(Entitlement.dialogueFree), isTrue);
    for (final r in ['R2', 'R3', 'R4']) {
      expect(free(r), 5, reason: r);
    }
    expect(free('R5'), 5);
    // 주제마다 첫 편은 무료(목록 앞쪽에서 주제가 고르게)
    for (final r in ['R1', 'R2', 'R3', 'R4']) {
      for (final isl in svc.islandsOf(r)) {
        expect(Entitlement.dialogueFree(svc.list(region: r, island: isl).first), isTrue, reason: '$r/$isl');
      }
    }
  });

  test('편 파일의 free 가 기준 — 서버 원고가 바꾸면 그대로', () {
    expect(Dialogue.fromJson({'id': 'x', 'free': true, 'turns': const []}).free, isTrue);
    expect(Dialogue.fromJson({'id': 'x', 'turns': const []}).free, isFalse);
    expect(Entitlement.dialogueFree(Dialogue.fromJson({'id': 'r5_x', 'region': 'R5', 'free': true, 'turns': const []})), isTrue);
  });

  test('서버 값이 바뀌면 그대로: 2단계를 무료로, 문법 3스텝까지(회화 편은 단계와 따로)', () {
    final svc = CurriculumService.instance;
    final r0 = DialogueService.instance.list(region: 'R0').first.id;
    final r2 = DialogueService.instance.list(region: 'R2').first.id;
    svc.usePlan(CurriculumPlan.fromJson({
      'rev': 3,
      'freeSteps': 3,
      'stages': [
        {'n': 1, 'dialogueIds': [r0]},
        {'n': 2, 'dialogueIds': [r2], 'free': true},
      ],
    }));
    expect(Entitlement.levelFree('2'), isTrue);
    expect(Entitlement.grammarStepFree(3), isTrue);
    expect(Entitlement.dialogueFree(DialogueService.instance.byId(r2)!), isTrue); // 첫 편은 편 파일에 free
    expect(Entitlement.dialogueFree(DialogueService.instance.list(region: 'R2').last), isFalse); // 단계가 무료여도 편 표시를 따름
  });
}
