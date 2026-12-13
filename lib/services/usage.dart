import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../usage_log.dart';
import 'account.dart';
import 'dialogue_service.dart';

/// 화면 열람 기록(~/talkverse/_shared/talkverse_usage/USAGE_LOG.md, VI_STANDARD §4) — 학습 화면 한 단위를 열 때 한 줄.
/// 화면 ID 는 test/usage_catalog_test.dart 가 내보내는 목록(tool/usage_catalog.json)과 글자까지 같아야 한다.
///   회화 편 = 편 id(r1_life_a1) · 문법 스텝 = grammar/lesson<번호> · 언어감각 = sense/<회 id>(L1-talk) · 자주 쓰는 문장 = l0/day<묶음 번호>(12-03 상황 묶음으로 바뀜 — 번호 = 배우는 차례, 베트남어앱과 같은 꼴)
class Usage {
  Usage._();

  static const lang = 'ru';

  /// 환불 규정의 열람률 기준(%) — 숫자는 여기 한 곳. 서버가 rule 을 주면 그 값을 쓴다.
  static const refundCutPct = 30;
  static const refundUrl = 'https://talkverse.uk/refund/';
  static String refundLine([int? pct]) => '유료 화면의 ${pct ?? refundCutPct}% 이상을 열람하면 환불되지 않습니다';

  /// 이용권·환불 안내 한 줄 — 외부 리뷰 12-13: 앱이 「N% 열람하면 환불 안 됨」을 못 박지 않는다. 스토어 정책을 따른다고만 적는다.
  static const storeRefundLine = '환불은 구입한 스토어의 정책에 따릅니다.';

  static bool _on = false;

  /// 앱 시작 때 한 번. 실패해도 앱에는 영향이 없다.
  static Future<void> init() async {
    if (_on) return;
    _on = true;
    int? build;
    try {
      build = int.tryParse((await PackageInfo.fromPlatform()).buildNumber);
    } catch (_) {}
    UsageLog.init(lang: lang, token: () async => Account.signedIn ? await Account.accessToken() : null, appBuild: build);
    WidgetsBinding.instance.addObserver(_Flush());
  }

  static String dialogueId(Dialogue d) => d.id;
  static String grammarId(int lesson) => 'grammar/lesson$lesson';
  static String senseId(String lessonId) => 'sense/$lessonId';

  /// 맞춤 회화(사용자가 만든 편)는 목록에 없어 기록하지 않는다.
  static void dialogue(Dialogue d) {
    if (RegExp(r'^r[0-5]_').hasMatch(d.id)) UsageLog.view(dialogueId(d));
  }

  static void grammar(int lesson) => UsageLog.view(grammarId(lesson));
  static void sense(String lessonId) => UsageLog.view(senseId(lessonId));
  static String l0Id(int day) => 'l0/day$day';
  static void l0Day(int day) => UsageLog.view(l0Id(day));
  /// OPI·OPIc 실전연습 주제 = opi/<주제 id>(첫 주제 free, 나머지 exam).
  static String opiId(String topicId) => 'opi/$topicId';
  static void opi(String topicId) => UsageLog.view(opiId(topicId));

  /// 유료 화면 중 연 수·전체(로그인했고 서버가 답할 때만). 못 받으면 null.
  /// 유료 = pro, 시험 권한([exam])이 있으면 exam 도 합친다(서버 환불 계산과 같은 기준, 일본어앱 UsagePages.parse 와 같음).
  static Future<({int viewed, int total, int cut})?> summary({bool exam = false}) async {
    try {
      if (!Account.signedIn) return null;
      final at = await Account.accessToken();
      if (at == null || at.isEmpty) return null;
      await UsageLog.flush();
      final r = await http.get(Uri.parse('${Account.base}/v1/usage/summary?lang=$lang'), headers: {'Authorization': 'Bearer $at'}).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      final j = json.decode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      var viewed = 0, total = 0;
      for (final t in (j['tiers'] as List? ?? const [])) {
        if (t is! Map || !(t['tier'] == 'pro' || (exam && t['tier'] == 'exam'))) continue;
        viewed += (t['viewed'] as num?)?.toInt() ?? 0;
        total += (t['total'] as num?)?.toInt() ?? 0;
      }
      if (total <= 0) return null;
      final rule = j['rule'];
      final cut = rule is Map ? rule['none_from'] : null; // 비율(0~1)
      return (viewed: viewed, total: total, cut: cut is num && cut > 0 && cut <= 1 ? (cut * 100).round() : refundCutPct);
    } catch (_) {
      return null;
    }
  }
}

class _Flush with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) UsageLog.flush();
  }
}
