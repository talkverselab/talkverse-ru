import 'widgets/cum_word_text.dart';
import 'package:flutter/material.dart';
import 'services/tts_service.dart';
import 'services/audio_service.dart';
import 'services/dialogue_audio.dart';
import 'services/speech_service.dart';
import 'core/display_feature_inset.dart';

import 'services/usage.dart';
import 'core/embed_env.dart';
import 'core/l10n.dart';
import 'screens/ui_lang_select_screen.dart';
import 'core/theme.dart';
import 'data/db/app_database.dart';
import 'data/db/seed_loader.dart';
import 'screens/main_screen.dart';
import 'screens/sync_screen.dart';
import 'services/content_sync.dart';
import 'services/script_sync.dart';
import 'services/account.dart';
import 'services/achievement_service.dart';
import 'services/entitlement.dart';
import 'services/ko_reading.dart';
import 'services/learner_prefs.dart';
import 'services/purchase.dart';

export 'core/embed_env.dart' show embedded;

/// 통합 앱(Talkverse) 연결점 — 2026-11-09 uk `~/talkverse/talkverse-app/EMBED_GUIDE.md`.
/// 단독 앱 `main()`: `await embedInit(standalone: true)` → `runApp(embedApp())`.
/// 통합 앱: `await embedInit()` → 이 언어 화면을 열 때 `embedApp(onSwitchLanguage: …)`.

late final AppDatabase appDb;
bool _inited = false;

/// 「다른 언어 배우기」 — 통합 앱이 넘긴 콜백(없으면 메뉴를 안 보인다).
VoidCallback? switchLanguage;

/// 시작 일(낱말 넣기·서버 원고·그림 목록)의 결과 — null 이면 아직 하는 중(시작 화면), 끝나면 내려받기 화면을 띄울지.
final ValueNotifier<bool?> _startup = ValueNotifier(null);

/// 초기화(화면 방향·runApp 제외). 여러 번 불러도 한 번만 한다.
/// 기기 안 설정만 읽고 바로 돌아온다 — 시간이 걸리는 일은 [startupWork] 가 시작 화면 뒤에서 한다(전 언어 공통, uk 12-25).
Future<void> embedInit({bool standalone = false}) async {
  if (_inited) return;
  _inited = true;
  embedded = !standalone;
  WidgetsFlutterBinding.ensureInitialized();
  appDb = AppDatabase();
  WidgetsBinding.instance.addObserver(_PauseMedia()); // 앱이 뒤로 가면 소리·마이크 멈춤(외부 리뷰 12-13)
  await KoReadingPrefs.load();
  await LearnerPrefs.load();
  await CumWordPrefs.load(); // 회화 「누적 단어 포함」(VI_STANDARD 2-6)
  await AchievementService.instance.load();
  await UiLang.init(); // 화면 언어(설명 언어) — 기기에 있는 묶음만 읽는다. 서버 판은 startupWork 에서
  // Talkverse ID 로그인(선택) + 스토어 결제 — 통합 앱이면 결제 스트림은 공용 결제가 넘겨준다(Purchase.ownStream)
  Account.load();
  await Entitlement.load();
  await Usage.init(); // 화면 열람 기록(VI_STANDARD §4)
  Purchase.ownStream = standalone;
  // 가격·상품 ID = Talkverse 공통(사용자 최종 확정 2026-11-09, ~/talkverse/PRICING.md 「앱 정가/앱 할인가」). 스토어 판매가 = 할인가.
  Purchase.configure('ru', const [
    Plan('lang_ru_1m', 1, 3900, listKrw: 5500),
    Plan('lang_ru_3m', 3, 9000, listKrw: 12900),
    Plan('lang_ru_1y', 12, 19900, listKrw: 28500),
    // 프로+OPI(사용자 확정 2026-12-03, PRICING.md 「프로+시험」) — OPI·OPIc 메뉴까지. 사이트 4,400 / 10,400 / 22,400
    Plan('lang_ru_exam_1m', 1, 5900, listKrw: 8400, exam: true),
    Plan('lang_ru_exam_3m', 3, 13500, listKrw: 19300, exam: true),
    Plan('lang_ru_exam_1y', 12, 29900, listKrw: 42700, exam: true),
    Plan('lang_ru_life', 0, 65000, listKrw: 92900), // 2026-11-28 인상(전 49,000 · 69,900), PRICING.md 앱 할인가·정가
    Plan('all_1y', 12, 79000, listKrw: 112900, bundle: true),
    Plan('all_life', 0, 329000, listKrw: 469000, bundle: true),
  ]);
  startupWork().then((v) => _startup.value = v); // 기다리지 않는다
}

/// 시간이 걸리는 시작 일 셋을 함께 한다. 하나가 실패하거나 늦어도 앱은 열린다. 돌려주는 값 = 내려받기 화면을 띄울지.
Future<bool> startupWork() async {
  Future<void> seed() async {
    try {
      await SeedLoader(appDb).seedIfNeeded();
    } catch (e) {
      debugPrint('seed failed $e'); // 기본 자료 넣기 실패로 첫 화면에서 멈추지 않게(외부 리뷰 12-13) — 다음 실행 때 다시 넣는다
    }
  }

  // 회화 원고 서버 판 — 켤 때마다 무조건 확인(일본어앱 빌드 114). startupWait 를 넘으면 앱을 열고 뒤에서 마저 받는다.
  Future<void> script() async {
    try {
      await ScriptSync.instance.refresh().then((changed) async {
        if (changed) await UiLang.reload(); // 새 화면 문구도 이번 실행부터
      }).timeout(ScriptSync.startupWait);
    } catch (_) {}
  }

  // 그림(장면 컷·단어 그림)·회화 음성 기기 내려받기 — 버전이 다르면 첫 화면에서 받고 시작(공통 순서: 내려받기 → 화면 언어 → 홈, 스페인어앱에서 옮김 12-25).
  // 목록 확인은 6초까지만 — 넘으면 묻지 않고 앱을 연다(다음 실행에 다시 확인).
  Future<bool> art() async {
    try {
      final v = WidgetsBinding.instance.platformDispatcher.views.first;
      final wide = v.physicalSize.shortestSide / v.devicePixelRatio >= 600;
      return await ContentSync.instance.init(large: wide, female: LearnerPrefs.isFemale).timeout(const Duration(seconds: 6), onTimeout: () => false);
    } catch (_) {
      return false;
    }
  }

  final (_, _, syncFirst) = await (seed(), script(), art()).wait;
  return syncFirst;
}

/// runApp 에 넘기는 위젯. [onSwitchLanguage] 가 있으면 설정 맨 위에 「다른 언어 배우기」.
Widget embedApp({VoidCallback? onSwitchLanguage}) {
  switchLanguage = onSwitchLanguage;
  return const RussianUniverseApp();
}

class RussianUniverseApp extends StatelessWidget {
  const RussianUniverseApp({super.key});

  /// 첫 실행 순서(공통, 12-08 사용자 확정): 내려받기 → 화면 언어 고르기 → 홈. 내려받기 화면은 한 실행에 한 번만.
  static Widget _home(bool? syncFirst) {
    if (syncFirst == null) return const StartingView();
    final next = UiLang.chosen ? const MainScreen() : const _FirstLang();
    return syncFirst && !SyncScreen.passed ? SyncScreen(next: next) : next;
  }

  @override
  Widget build(BuildContext context) {
    // 화면 언어가 바뀌면 key 가 바뀌어 앱 전체가 새로 그려진다 (홈으로 돌아감) — const 화면까지 새 언어로 나오게.
    return ValueListenableBuilder<String>(
      valueListenable: UiLang.notifier,
      builder: (context, lang, _) => RedrawOn(
        signal: UiLang.contentRev, // 뜻풀이가 늦게 와도 보던 화면은 그대로 두고 글자만
        child: MaterialApp(
          key: ValueKey('app-$lang'),
          title: tr('러시아어유니버스'),
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: TtsService.messenger,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.light,
          // 아이폰 Dynamic Type·갤럭시 글자 크기 설정이 커도 타일이 깨지지 않게 1.2배까지만
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            // 두 화면 기기(듀오)·좌우 시스템 여백 — 모든 화면 공통(외부 리뷰 12-13, vi 판)
            return MediaQuery(data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: 1.2)), child: DisplayFeatureInset(child: child ?? const SizedBox.shrink()));
          },
          // 처음 켤 때(화면 언어를 고른 적이 없으면) 언어부터 고른다(2026-12-03, 베트남어앱 방식)
          // 시작 일이 끝날 때까지는 시작 화면
          home: ValueListenableBuilder<bool?>(valueListenable: _startup, builder: (_, syncFirst, _) => _home(syncFirst)),
        ),
      ),
    );
  }
}

/// 준비하는 동안 바로 보이는 시작 화면. 화면 언어를 아직 모를 수 있어 글자는 언어 이름(러시아어)만.
class StartingView extends StatelessWidget {
  const StartingView({super.key});

  @override
  Widget build(BuildContext context) => const Directionality(
        textDirection: TextDirection.ltr,
        child: ColoredBox(
          color: AppColors.washi,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Русский', style: TextStyle(fontSize: 38, fontWeight: FontWeight.w800, color: AppColors.sumi, decoration: TextDecoration.none)),
              SizedBox(height: 24),
              SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.muted)),
            ]),
          ),
        ),
      );
}

/// [signal] 이 오르면 떠 있는 화면을 모두 다시 그린다. 상태·열린 화면은 그대로 둔다(일본어앱과 같은 구조, 12-25).
/// 홈의 key 를 바꾸면 태블릿 오른쪽 칸에 연 화면이 닫히고, 내려받기 화면은 처음으로 돌아간다.
class RedrawOn extends StatefulWidget {
  final Listenable signal;
  final Widget child;
  const RedrawOn({super.key, required this.signal, required this.child});

  @override
  State<RedrawOn> createState() => _RedrawOnState();
}

class _RedrawOnState extends State<RedrawOn> {
  @override
  void initState() {
    super.initState();
    widget.signal.addListener(_redraw);
  }

  @override
  void dispose() {
    widget.signal.removeListener(_redraw);
    super.dispose();
  }

  void _redraw() {
    if (!mounted) return;
    void mark(Element e) {
      e.markNeedsBuild();
      e.visitChildren(mark);
    }

    (context as Element).visitChildren(mark);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 첫 실행 — 화면 언어를 고르면 홈으로. 한국어가 아닌 말을 고르면 앱 전체가 새 key 로 다시 그려져 바로 홈이 된다.
class _FirstLang extends StatefulWidget {
  const _FirstLang();

  @override
  State<_FirstLang> createState() => _FirstLangState();
}

class _FirstLangState extends State<_FirstLang> {
  bool _done = false;

  @override
  Widget build(BuildContext context) =>
      _done ? const MainScreen() : UiLangSelectScreen(onDone: () => setState(() => _done = true));
}

/// 앱이 뒤로 갈 때(전화·홈 단추) 재생 중인 소리와 듣고 있는 마이크를 멈춘다(외부 리뷰 12-13).
class _PauseMedia with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused && state != AppLifecycleState.hidden) return;
    TtsService.instance.stop().ignore();
    AudioService.instance.stop().ignore();
    DialogueAudio.instance.stop().ignore();
    SpeechService.instance.cancel().ignore();
  }
}
