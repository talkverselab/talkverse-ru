import 'package:flutter/material.dart';
import '../core/prefs.dart';

import '../screens/paywall_screen.dart';
import 'account.dart';
import 'curriculum_service.dart';
import 'dialogue_service.dart';
import 'purchase.dart';

/// 무료/유료 구분(일본어앱 방식, 2026-11-09).
/// `premium` = 기기 제작용 스위치 OR Talkverse 계정 이용권(lang 'ru') OR 이 기기에서 산·복원한 이용권(스토어).
/// 잠금 범위 = ~/talkverse/PAYWALL_SPEC.md §2(2026-11-23, 회화는 2026-12-03 개정 — 전 언어 베트남어 방식):
/// 무료 = L0 자주 쓰는 문장 전부 · 회화 편 파일에 `free` 가 붙은 편(왕초보 R0 전부 · L1 8편 · L2~L4 다섯 편씩) · 커리큘럼 1단계 · 문법 1~2스텝 · 언어감각 S5 까지,
/// 그 밖은 이용권. 회화 편은 편 파일(서버 원고)의 `free`, 커리큘럼·문법·언어감각 한도는 커리큘럼 JSON(서버)의 단계 `free`·`freeSteps`·`freeSenseLevels`, 없으면 기본값.
/// 잠긴 곳은 숨기지 않고 자물쇠 → 결제 화면.
class Entitlement {
  Entitlement._();
  static const lang = 'ru';
  static bool _local = false;
  static bool get premium => _local || Account.has(lang) || Purchase.owns(lang);

  /// 말하기 시험(OPI·OPIc) 메뉴 권한(사용자 확정 2026-12-03, ~/talkverse/PRICING.md 「프로+시험」) — 「프로+OPI」(lang_ru_exam_*)·언어 1개 평생·종합 1년·종합 평생이 연다.
  /// 서버: 이용권 응답의 러시아어 항목 `exam: true`. 기기: 이 기기에서 산·복원한 시험 상품. 프로(1m·3m·1y)만으로는 안 열린다.
  static bool get exam => _local || Account.hasExam(lang) || Purchase.ownsExam(lang);

  /// OPI·OPIc 실전연습 주제(0부터)가 잠겼는가 — 첫 주제만 맛보기로 열린다(베트남어앱 Locks.opiUnit 과 같음).
  static bool opiLocked(int index) => !exam && index >= 1;

  static Future<void> load() async => _local = (await Prefs.getInstance()).getBool('premium') ?? false;
  static Future<void> set(bool v) async {
    _local = v;
    (await Prefs.getInstance()).setBool('premium', v);
  }

  static Future<void> showPaywall(BuildContext context, {bool examOnly = false}) => PaywallScreen.show(context, examOnly: examOnly);

  static CurriculumPlan? get _plan => CurriculumService.instance.plan;

  /// 커리큘럼 단계(1~5)가 무료인가.
  static bool stageFree(int n) => _plan?.stages.where((s) => s.n == n).firstOrNull?.free ?? n == 1;

  /// 커리큘럼 레벨 키('1'~'5' 또는 옛 R 레벨)가 무료인가.
  static bool levelFree(String key) {
    final n = int.tryParse(key);
    return n != null ? stageFree(n) : (key == 'R0' || key == 'R1');
  }

  /// 회화 편이 무료인가 — 편 파일의 `free` 만 본다(커리큘럼 단계와 따로, 베트남어 앱 Locks.episode 와 같음).
  static bool dialogueFree(Dialogue d) => d.free;

  /// 이 편을 여는 화면이 잠가야 하는가 — 회화 읽기·커리큘럼 편 연습 등 편을 여는 모든 화면이 이것으로 본문을 막는다.
  static bool dialogueLocked(Dialogue d) => !premium && !dialogueFree(d);

  /// 문법 스텝(1부터)·언어감각 급(1부터)이 무료인가.
  static bool grammarStepFree(int step) => step <= (_plan?.freeSteps ?? 2);
  static bool senseLevelFree(int level) => level <= (_plan?.freeSenseLevels ?? 5);

  /// 잠긴 것을 열 때: 무료거나 이용권이 있으면 true, 아니면 결제 화면을 띄우고 산 뒤의 상태를 돌려준다.
  static Future<bool> unlock(BuildContext context, bool free) async {
    if (free || premium) return true;
    await showPaywall(context);
    return premium;
  }
}
