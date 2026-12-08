// 아이패드 두 화면 + 만화책 읽기형 회화 확인용 스크린샷 흐름 — 2026-11-03(일본어앱 dialogue_pane_test 를 옮김, 인도네시아어앱 경유).
// 실행: python3 tools/pane_shots.py <아이패드 UDID> <출력폴더> integration_test/dialogue_pane_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/l10n.dart';
import 'package:russian_universe/data/db/app_database.dart';
import 'package:russian_universe/data/db/seed_loader.dart';
import 'package:russian_universe/embed.dart';
import 'package:russian_universe/services/achievement_service.dart';
import 'package:russian_universe/services/ko_reading.dart';
import 'package:russian_universe/screens/paywall_screen.dart';
import 'package:russian_universe/screens/main_screen.dart';
import 'package:russian_universe/screens/word_freq_screen.dart';
import 'package:russian_universe/services/learner_prefs.dart';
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

  Finder rail(String label) => find.descendant(of: find.byType(NavigationRail), matching: find.text(label));

  testWidgets('dialogue pane', timeout: const Timeout(Duration(minutes: 10)), (t) async {
    appDb = AppDatabase();
    await SeedLoader(appDb).seedIfNeeded();
    await KoReadingPrefs.load();
    await UiLang.set('en');
    await LearnerPrefs.load();
    await AchievementService.instance.load();
    await t.pumpWidget(const RussianUniverseApp());
    await wait(t, 9000);
    await shot(t, 'ios_home_en');
    final ctx = t.element(find.byType(MainScreen, skipOffstage: false).first);
    PaywallScreen.show(ctx);
    await wait(t, 4000);
    await shot(t, 'ios_pass_top_en');
    await t.drag(find.byType(PaywallScreen), const Offset(0, -900), warnIfMissed: false);
    await wait(t, 1500);
    await shot(t, 'ios_pass_bottom_en');
    Navigator.of(t.element(find.byType(PaywallScreen))).pop();
    await wait(t, 1200);
    Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => const WordFreqScreen()));
    await wait(t, 5000);
    await shot(t, 'ios_words_en');
  });
}
