// 토크버스 필수 회화(12-14) 확인 컷 — 회화 목록 맨 위 「★ 필수」 줄(한국어·영어 화면).
// 실행: scratchpad shots.sh(드라이버 takeScreenshot → $SHOT_DIR).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:russian_universe/core/l10n.dart';
import 'package:russian_universe/embed.dart';
import 'package:russian_universe/screens/dialogue_screen.dart';
import 'package:russian_universe/screens/main_screen.dart';
import 'package:russian_universe/services/dialogue_service.dart';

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
    await binding.takeScreenshot(name);
    await wait(t, 1000);
  }

  testWidgets('tv essential shots', timeout: const Timeout(Duration(minutes: 8)), (t) async {
    await embedInit(standalone: true);
    await t.pumpWidget(const RussianUniverseApp());
    await wait(t, 6000);
    final ctx = t.element(find.byType(MainScreen, skipOffstage: false).first);
    Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const DialogueHomeScreen()));
    await wait(t, 5000);
    expect(DialogueService.instance.essentials.map((d) => d.id), List.generate(10, (i) => 'tv_${(i + 1).toString().padLeft(2, '0')}'));
    expect(find.byKey(const ValueKey('essential-header')), findsOneWidget);
    await shot(t, 'tv_list_ko');
    await UiLang.set('en');
    await wait(t, 3000);
    await shot(t, 'tv_list_en');
  });
}
