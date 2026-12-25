import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:russian_universe/core/ui_lang.dart';

/// 첫 실행 — 언어를 고르기 전에 나오는 내려받기 화면이 기기 언어로(uk 12-25, vi 본보기).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final dir = Directory.systemTemp.createTempSync('ui_lang_first');
  setUpAll(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path));
  tearDownAll(() => dir.deleteSync(recursive: true));

  test('고른 값이 없으면 기기 언어로 짐작하고 고르기 화면은 그대로 나온다', () async {
    SharedPreferences.setMockInitialValues({});
    await UiLang.init();
    expect(UiLang.code, 'en'); // 시험 기기 = en_US
    expect(UiLang.chosen, isFalse);
    for (final s in ['러시아어유니버스', '그림 준비 중', '처음 한 번만 그림을 내려받습니다. 다음부터는 바로 열립니다.', '지금 받기', '나중에 — 그림 없이 먼저 열기']) {
      expect(UiLang.tr(s), isNot(matches(RegExp('[가-힣]'))), reason: s);
    }
  });

  test('고른 값이 있으면 그것을 쓴다', () async {
    await UiLang.set('ko'); // 한 번 고른 뒤 다시 켬
    await UiLang.init();
    expect(UiLang.code, 'ko');
    expect(UiLang.chosen, isTrue);
  });

  test('기기 언어 짐작', () {
    expect(UiLang.guess(const Locale('ko', 'KR')), 'ko');
    expect(UiLang.guess(const Locale('ja', 'JP')), 'ja');
    expect(UiLang.guess(const Locale('tl', 'PH')), 'fil');
    expect(UiLang.guess(const Locale('sv', 'SE')), 'en');
  });
}
