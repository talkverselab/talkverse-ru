import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/ui_lang.dart';
import 'package:russian_universe/embed.dart';
import 'package:russian_universe/screens/ui_lang_select_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _word = '뜻';

class _Word extends StatelessWidget {
  const _Word();
  @override
  Widget build(BuildContext context) => Text(_word);
}

/// 답이 오지 않는 인터넷.
class _Dead extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _DeadClient();
}

class _DeadClient implements HttpClient {
  @override
  Future<HttpClientRequest> getUrl(Uri url) => Completer<HttpClientRequest>().future;
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) => Completer<HttpClientRequest>().future;
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

/// 켤 때 — 서버가 답하지 않아도 시작 화면이 바로 나오고, 몇 초 안에 다음 화면으로 간다(uk 12-25). 통합 앱(embedded) 방식으로 부른다.
void main() {
  final dir = Directory.systemTemp.createTempSync('startup');
  tearDownAll(() => dir.deleteSync(recursive: true));

  testWidgets('시작 화면은 아무 준비 없이 그려진다', (t) async {
    await t.pumpWidget(const StartingView());
    expect(find.text('Русский'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('앱 안 그림·자료 경로에 assetPath 가 빠지지 않았다(통합 앱에서만 비는 것 막기)', () {
    final bad = RegExp(r'''(?:Image\.asset|SvgPicture\.asset|AssetImage|rootBundle\.load(?:String)?)\(\s*['"]''');
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      expect(bad.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
    }
  });

  test('번역 묶음을 다시 읽는 동안에도 지금 번역이 그대로 나온다', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    UiLang.debugUse('en', {'s': {'지금 받기': 'OLD'}});
    final f = UiLang.reload();
    expect(UiLang.tr('지금 받기'), 'OLD');
    await f;
    expect(UiLang.tr('지금 받기'), isNot(anyOf('OLD', '지금 받기')));
  });

  testWidgets('뜻풀이가 늦게 와도 태블릿 오른쪽 칸에 연 화면·쓰던 글은 그대로, 글자만 바뀐다', (t) async {
    final rev = ValueNotifier(0);
    final pane = GlobalKey<NavigatorState>();
    await t.pumpWidget(RedrawOn(
      signal: rev,
      child: MaterialApp(
        home: Scaffold(
          body: Row(children: [
            const Expanded(child: _Word()),
            Expanded(child: Navigator(key: pane, onGenerateInitialRoutes: (_, _) => [MaterialPageRoute<void>(builder: (_) => const Text('빈 칸'))])),
          ]),
        ),
      ),
    ));
    pane.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Column(children: [_Word(), TextField()]))));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'abc');
    _word = 'meaning';
    rev.value++;
    await t.pump();
    expect(find.text('meaning'), findsNWidgets(2)); // const 위젯도 다시 그려진다
    expect(find.text('abc'), findsOneWidget);
    expect(pane.currentState!.canPop(), isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('통합 앱: 서버가 답하지 않아도 embedInit 은 바로 끝나고 시작 화면 → 언어 고르기', (t) async {
    final m = t.binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    SharedPreferences.setMockInitialValues({});
    HttpOverrides.global = _Dead();
    addTearDown(() => HttpOverrides.global = null);

    final sw = Stopwatch()..start();
    await t.runAsync(() => embedInit());
    expect(embedded, isTrue);
    expect(sw.elapsed, lessThan(const Duration(seconds: 2)));

    await t.pumpWidget(embedApp());
    expect(find.byType(StartingView), findsOneWidget);
    expect(find.byType(UiLangSelectScreen), findsNothing);

    // 떠 있는 동안 뜻풀이 묶음이 와도 그대로
    UiLang.contentRev.value++;
    await t.pump();
    expect(find.byType(StartingView), findsOneWidget);

    while (find.byType(StartingView).evaluate().isNotEmpty && sw.elapsed < const Duration(seconds: 12)) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(UiLangSelectScreen), findsOneWidget); // 처음이라 언어 고르기
    expect(sw.elapsed, lessThan(const Duration(seconds: 9)));
    debugPrint('다음 화면까지 ${sw.elapsedMilliseconds}ms');
  });
}
