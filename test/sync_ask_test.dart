import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:russian_universe/core/embed_env.dart' as env;
import 'package:russian_universe/core/ui_lang.dart';
import 'package:russian_universe/screens/sync_screen.dart';
import 'package:russian_universe/services/content_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RealHttp extends HttpOverrides {}

/// 앱의 서버 주소를 이 시험의 로컬 서버로 돌린다.
class _ToLocal extends HttpOverrides {
  final int port;
  _ToLocal(this.port);
  @override
  HttpClient createHttpClient(SecurityContext? context) => _Client(super.createHttpClient(context), port);
}

class _Client implements HttpClient {
  final HttpClient real;
  final int port;
  _Client(this.real, this.port);
  @override
  Future<HttpClientRequest> getUrl(Uri url) => real.getUrl(Uri(scheme: 'http', host: '127.0.0.1', port: port, path: url.path));
  @override
  void close({bool force = false}) => real.close(force: force);
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

/// 그림·소리는 묻고 나서만 받고, 「나중에」·멈추기는 정말 멈추며, 켤 때마다 다시 묻지 않는다(사용자 12-25).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sync = ContentSync.instance;
  late Directory dir;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('ru_sync_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    UiLang.debugUse('ko', const {});
  });
  tearDown(() => dir.deleteSync(recursive: true));

  testWidgets('누르기 전에는 받지 않고, 「나중에」는 받지 않은 채 앱을 연다', (t) async {
    sync.setForTest(dir: dir, base: 'http://127.0.0.1:1', wanted: {'scene/a.webp': '1', 'ru/512/b.webp': '1', 'audio/c.mp4': '1'});
    await t.pumpWidget(const MaterialApp(home: SyncScreen(next: Text('홈'))));
    await t.pump(const Duration(seconds: 5));
    expect(sync.progress.value.running, isFalse);
    expect(find.text('그림 2장 · 소리 1개 · 약 1MB'), findsOneWidget);
    await t.tap(find.text('나중에'));
    await t.pumpAndSettle();
    expect(find.text('홈'), findsOneWidget);
    expect(sync.progress.value.running, isFalse);
    expect(syncSummary(), '남음: 그림 2장 · 소리 1개 · 약 1MB');
  });

  testWidgets('설정에서 열어 목록을 못 불러오면 알리고, 닫으면 돌아간다', (t) async {
    sync.setForTest(dir: dir, base: 'http://127.0.0.1:1', wanted: {'scene/a.webp': '1'});
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(navigatorKey: nav, home: const Text('설정')));
    unawaited(nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const SyncScreen())));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('다시 시도'), findsOneWidget); // 시험 환경의 서버는 늘 실패
    expect(sync.progress.value.running, isFalse);
    await t.tap(find.text('닫기'));
    await t.pumpAndSettle();
    expect(find.text('설정'), findsOneWidget);
  });

  testWidgets('작은 화면(320×568)·모든 화면 언어에서 넘치지 않고 한국어가 남지 않는다', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(() => UiLang.debugUse('ko', const {}));
    final files = Directory('assets/data/i18n').listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList();
    expect(files.length, 21);
    for (final f in files) {
      UiLang.debugUse(f.uri.pathSegments.last.replaceAll('.json', ''), json.decode(f.readAsStringSync()) as Map<String, dynamic>);
      sync.setForTest(dir: dir, base: 'http://127.0.0.1:1', wanted: {'scene/a.webp': '1', 'audio/c.mp4': '1'});
      await t.pumpWidget(MaterialApp(key: UniqueKey(), home: const SyncScreen(next: Text('HOME'))));
      expect(t.takeException(), isNull, reason: f.path);
      final texts = t.widgetList<RichText>(find.byType(RichText)).map((w) => w.text.toPlainText()).toList();
      expect(texts.length, greaterThan(6), reason: f.path);
      expect(texts.where((s) => s.contains(RegExp('[가-힣]'))), isEmpty, reason: f.path);
      expect(syncSummary(), isNot(contains(RegExp('[가-힣]'))), reason: f.path);
      // 안내 글 속 「나중에」 = 단추 글자
      final later = UiLang.tr('나중에');
      expect(texts.where((s) => s.contains(later)).length, greaterThanOrEqualTo(2), reason: f.path);
    }
  });

  test('「나중에」 뒤에는 같은 목록이면 묻지 않고, 목록이 바뀌면 다시 묻는다(통합 앱 방식)', () async {
    env.embedded = true;
    addTearDown(() => env.embedded = false);
    var v = 'a';
    final srv = await HttpOverrides.runWithHttpOverrides(() => HttpServer.bind(InternetAddress.loopbackIPv4, 0), _RealHttp());
    srv.listen((q) async {
      final p = q.uri.path;
      q.response.write(p.endsWith('/art/ru/manifest') ? '{"items":[{"key_512":"ru/512/1.webp?v=$v"}]}' : p.endsWith('manifest') ? '{"items":[]}' : 'x');
      await q.response.close();
    });
    await HttpOverrides.runWithHttpOverrides(() async {
      expect(await sync.init(), isTrue);
      await sync.later();
      expect(await sync.init(), isFalse);
      expect(sync.missing, 1);
      expect(await sync.check(female: false), isTrue);
      v = 'b';
      expect(await sync.init(), isTrue);
      await sync.download();
      expect(sync.missing, 0);
      expect(await sync.init(), isFalse);
    }, _ToLocal(srv.port));
    await srv.close(force: true);
  });

  test('받는 중에 멈추면 곧바로 멈추고, 바로 다시 눌러도 남은 것만 이어 받는다', () async {
    await HttpOverrides.runWithHttpOverrides(() async {
      final gate = Completer<void>();
      final hits = <String>[];
      final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      srv.listen((q) async {
        hits.add(q.uri.path);
        if (hits.length > 6) await gate.future; // 처음 여섯 개 뒤로는 답을 미룬다
        try {
          q.response.write('x');
          await q.response.close();
        } catch (_) {}
      });
      sync.setForTest(dir: dir, base: 'http://127.0.0.1:${srv.port}', wanted: {for (var i = 0; i < 40; i++) 'ru/512/$i.webp': '1'});
      final run = sync.download();
      while (hits.length < 12) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      // 멈춤 → 다시 받기 → 또 멈춤 = 받지 않는다
      sync.cancel();
      final again = sync.download();
      sync.cancel();
      await Future.wait([run, again]).timeout(const Duration(seconds: 5));
      expect(hits.length, 12);
      expect(sync.progress.value.running, isFalse);
      expect(sync.remaining.pics, 34);
      gate.complete();
      // 받다가 멈춘 직후 다시 누름 = 새로 받는다
      final r1 = sync.download();
      sync.cancel();
      await sync.download().timeout(const Duration(seconds: 10));
      await r1;
      expect(sync.remaining.pics, 0);
      await srv.close(force: true);
    }, _RealHttp());
  });
}
