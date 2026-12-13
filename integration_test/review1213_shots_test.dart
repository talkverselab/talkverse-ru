// 외부 리뷰 12-13 확인 컷 — L0 동네 그림 지도(영어 화면) · 결제창 닫기 단추.
// 실행: tools/pane_shots.py 사본(--display=1)으로 SHOT: 줄마다 찍는다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:russian_universe/core/l10n.dart';
import 'package:russian_universe/embed.dart';
import 'package:russian_universe/screens/l0_course_screen.dart';
import 'package:russian_universe/screens/main_screen.dart';
import 'package:russian_universe/screens/paywall_screen.dart';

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
    await binding.takeScreenshot(name);
    await wait(t, 1000);
  }

  testWidgets('review 12-13 shots', timeout: const Timeout(Duration(minutes: 8)), (t) async {
    await embedInit(standalone: true);
    await t.pumpWidget(const RussianUniverseApp());
    await wait(t, 1500);
    await UiLang.set('en');
    await wait(t, 6000);
    final ctx = t.element(find.byType(MainScreen, skipOffstage: false).first);
    Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const L0CourseScreen()));
    await wait(t, 4000);
    await shot(t, 'l0_map_en');
    await t.drag(find.byKey(const ValueKey('l0-map')), const Offset(-300, 0), warnIfMissed: false);
    await wait(t, 800);
    await shot(t, 'l0_map_en_right');
    Navigator.of(t.element(find.byType(L0CourseScreen))).pop();
    await wait(t, 1200);
    if (const bool.fromEnvironment('PAYWALL_SHOT', defaultValue: true)) {
      PaywallScreen.show(t.element(find.byType(MainScreen, skipOffstage: false).first), examOnly: true);
      await wait(t, 17000);
      await shot(t, 'pass_opi_en');
    }
  });
}
