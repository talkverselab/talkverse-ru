// 아이패드 두 화면 + 만화책 읽기형 회화 확인용 스크린샷 흐름 — 2026-11-03(일본어앱 dialogue_pane_test 를 옮김, 인도네시아어앱 경유).
// 실행: python3 tools/pane_shots.py <아이패드 UDID> <출력폴더> integration_test/dialogue_pane_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/l10n.dart';
import 'package:russian_universe/embed.dart';
import 'package:russian_universe/screens/paywall_screen.dart';
import 'package:russian_universe/screens/main_screen.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  Future<void> wait(WidgetTester t, int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  Future<void> shot(WidgetTester t, String name) async {
    await wait(t, 2000);
    // ignore: avoid_print
    print('SHOT:$name');
    await wait(t, 3000);
  }


  testWidgets('review shots', timeout: const Timeout(Duration(minutes: 10)), (t) async {
    // 새 설치(앱을 지우고 돌린다) — 앱과 같은 초기화, 영어를 고른 뒤 홈이 뜻풀이를 받아 다시 그려지는지 본다
    await embedInit(standalone: true);
    await t.pumpWidget(const RussianUniverseApp());
    await wait(t, 1500);
    await shot(t, 'first_run');
    await UiLang.set('en');
    await wait(t, 12000);
    await shot(t, 'home_en');
    await t.tap(find.text('Study').last);
    await wait(t, 2500);
    await shot(t, 'study_en');
    await t.tap(find.text('Home').last);
    await wait(t, 1000);
    for (final c in ['en', 'ko']) {
      if (c == 'ko') {
        await UiLang.set('ko');
        await wait(t, 2500);
      }
      PaywallScreen.show(t.element(find.byType(MainScreen, skipOffstage: false).first));
      await wait(t, 17000); // 상품 받기 15초 제한 뒤 실패 안내
      await shot(t, 'pass_top_$c');
      await t.drag(find.byType(PaywallScreen), const Offset(0, -900), warnIfMissed: false);
      await wait(t, 1200);
      await shot(t, 'pass_bottom_$c');
      Navigator.of(t.element(find.byType(PaywallScreen))).pop();
      await wait(t, 1200);
    }
  });
}
