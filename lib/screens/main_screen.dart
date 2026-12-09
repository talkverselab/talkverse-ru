import 'achievement_screen.dart';
import 'curriculum_screen.dart';
import 'l0_course_screen.dart';
import 'custom_script_screen.dart';
import 'alphabet_screen.dart';
import 'appendix_screen.dart';
import 'keyboard_practice_screen.dart';
import 'package:flutter/material.dart' hide Text;
import '../core/tr_text.dart';

import '../core/pane.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../embed.dart';
import '../widgets/spanish_decor.dart';
import 'about_screen.dart';
import 'chunk_search_screen.dart';
import 'conversation_screen.dart';
import 'dialogue_screen.dart';
import 'episode_screen.dart';
import 'grammar_lesson_screen.dart';
import 'profile_screen.dart';
import 'sense_course_screen.dart';
import 'sentence_flashcard_screen.dart';
import 'speaking_practice_screen.dart';
import 'progress_screen.dart';
import 'opi_practice_screen.dart';
import 'topic_vocab_screen.dart';
import 'word_flashcard_screen.dart';
import 'word_freq_screen.dart';
import '../core/l10n.dart';
import '../services/cliff_data.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  /// 아래 탭(0 홈 · 1 학습 · 2 달성률 · 3 프로필) — 홈 요약 띠가 달성률 탭으로 넘길 때 쓴다.
  static final ValueNotifier<int> tab = ValueNotifier<int>(0);
  static const achTab = 2;

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int get _index => MainScreen.tab.value;
  set _index(int i) => MainScreen.tab.value = i;

  @override
  void initState() {
    super.initState();
    MainScreen.tab.addListener(_onTab);
  }

  void _onTab() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    MainScreen.tab.removeListener(_onTab);
    super.dispose();
  }

  static const List<Widget> _screens = [
    HomeScreen(),
    ConversationScreen(),
    ProgressScreen(),
    ProfileScreen(),
  ];

  static List<NavigationDestination> get _tabs => [
    NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: tr('홈')),
    NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: tr('학습')),
    NavigationDestination(icon: Icon(Icons.emoji_events_outlined), selectedIcon: Icon(Icons.emoji_events), label: tr('달성률')),
    NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: tr('프로필')),
  ];

  final _pane = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    final stack = IndexedStack(index: _index, children: _screens);
    // 폰(한 화면): 하단 탭 + 내용 전체 화면
    if (!isWide(context)) {
      return Scaffold(
        body: stack,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: _tabs,
        ),
      );
    }
    // 넓은 화면(아이패드·태블릿·폴드 펼침): 레일 + 왼쪽 칸(탭 화면) | 오른쪽 칸(연 화면) — 일본어앱 main_screen 과 같은 구조(2026-11-03).
    // 회화 재생·카드 같은 학습은 openFull 로 전체 화면.
    final w = MediaQuery.sizeOf(context).width;
    final left = (w * 0.34).clamp(300.0, 440.0);
    return Pane(
      navKey: _pane,
      child: NavigatorPopHandler(
        onPopWithResult: (_) => _pane.currentState?.maybePop(),
        child: Scaffold(
          body: SafeArea(
            bottom: false,
            child: Row(
              children: [
                NavigationRail(
                  selectedIndex: _index,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  labelType: w >= 900 ? NavigationRailLabelType.all : NavigationRailLabelType.selected,
                  backgroundColor: AppColors.washiDeep,
                  indicatorColor: AppColors.beni.withValues(alpha: 0.12),
                  selectedIconTheme: const IconThemeData(color: AppColors.beniDeep),
                  unselectedIconTheme: const IconThemeData(color: AppColors.muted),
                  selectedLabelTextStyle: const TextStyle(color: AppColors.beni, fontSize: 11, fontWeight: FontWeight.w600),
                  unselectedLabelTextStyle: const TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w600),
                  destinations: [
                    for (final t in _tabs)
                      NavigationRailDestination(icon: t.icon, selectedIcon: t.selectedIcon, label: Text(t.label)),
                  ],
                  // 맨 아래 「앱 소개」 — 절벽구간 설명(일본어앱 2026-11-07)
                  trailing: Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Builder(
                          builder: (context) => InkWell(
                            onTap: () => openPane(context, (_) => const AboutScreen()),
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.info_outline, color: AppColors.muted, size: 22),
                                  const SizedBox(height: 4),
                                  Text(tr('앱 소개'), style: const TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const VerticalDivider(width: 1, thickness: 1, color: AppColors.line),
                SizedBox(width: left, child: stack),
                const VerticalDivider(width: 1, thickness: 1, color: AppColors.line),
                Expanded(
                  child: ClipRect(
                    child: Navigator(
                      key: _pane,
                      onGenerateInitialRoutes: (_, _) => [MaterialPageRoute(builder: (_) => const _PanePlaceholder())],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 오른쪽 칸이 비어 있을 때.
class _PanePlaceholder extends StatelessWidget {
  const _PanePlaceholder();

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.washi,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const TileBadge(text: 'Ж', size: 56, color: AppColors.beni),
              const SizedBox(height: 14),
              Text(
                tr('왼쪽에서 고르면 여기에 열립니다 · 회화 재생·카드는 전체 화면'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cal,
      body: Stack(
        children: [
          const Positioned(top: 0, left: 0, right: 0, height: 280, child: MeshBackdrop()),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: const [
                              Text(
                                'Приве́т!',
                                style: TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.tinta,
                                  letterSpacing: -1,
                                ),
                              ),
                              SizedBox(width: 6),
                              Text('👋', style: TextStyle(fontSize: 22)),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            tr('오늘도 시작해요'),
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.tintaLight,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AchBuilder(builder: (context, s) => StreakChip(days: s?.streak ?? 0)),
                    const SizedBox(width: 8),
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.cal,
                        border: Border.all(color: AppColors.gualda),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.person, color: AppColors.rojo, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // 달성률 요약(VI_STANDARD 2-8) — 누르면 달성률 탭
                AchSummaryCard(onTap: () => MainScreen.tab.value = MainScreen.achTab),
                const SizedBox(height: 14),
                Text(
                  tr('오늘의 학습'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.rojo,
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(height: 8),
                const _TodayMission(),
                const SizedBox(height: 22),
                Row(
                  children: [
                    SolMark(size: 22),
                    SizedBox(width: 8),
                    Text(
                      tr('메인 메뉴'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.tinta,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _MenuGrid(),
                const SizedBox(height: 28),
                const BandDivider(),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    tr('러시아어유니버스 · 2026'),
                    style: TextStyle(
                      color: AppColors.tintaLight,
                      fontSize: 11,
                      letterSpacing: 4,
                    ),
                  ),
                ),
                const SizedBox(height: 120),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 홈 '오늘의 학습' — 첫 미완료 에피소드와 실제 진행도 연결.
class _TodayMission extends StatefulWidget {
  const _TodayMission();

  @override
  State<_TodayMission> createState() => _TodayMissionState();
}

class _TodayMissionState extends State<_TodayMission> {
  EpisodeMeta? _meta;
  int _learned = 0;
  int _total = 40;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await EpisodeCatalog.instance.ensureLoaded();
    final all = EpisodeCatalog.instance.all;
    if (all.isEmpty) return;
    final turns = await appDb.select(appDb.turns).get();
    final progress = await appDb.select(appDb.userProgress).get();
    final learnedIds = progress.where((p) => p.learned).map((p) => p.turnId).toSet();
    for (final meta in all) {
      final epTurns = turns
          .where((t) => t.level == meta.level && t.episodeId == meta.id)
          .toList();
      final total = epTurns.length;
      final learned = epTurns.where((t) => learnedIds.contains(t.id)).length;
      if (total == 0 || learned < total || meta == all.last) {
        if (mounted) {
          setState(() {
            _meta = meta;
            _learned = learned;
            _total = total == 0 ? 40 : total;
          });
        }
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final meta = _meta;
    if (meta == null) return const SizedBox(height: 120);
    final ratio = _total == 0 ? 0.0 : _learned / _total;
    return InkWell(
      onTap: () async {
        await openPane(context, (_) => EpisodeScreen(meta: meta));
        _load();
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppColors.rojoDeep, AppColors.rojo],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.gualda, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              meta.level == 'L1' && UiLang.code == 'ko' ? 'НАЧАЛО · L1' : meta.level,
              style: const TextStyle(
                color: AppColors.gualdaBright,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${meta.level} · ${tr(meta.title)}',
              style: const TextStyle(
                color: AppColors.cal,
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              trf('채팅앱에서 만난 현지인 {0}', [meta.emoji]),
              style: TextStyle(color: AppColors.cal.withValues(alpha: 0.85), fontSize: 12),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 6,
                backgroundColor: AppColors.rojoDeep,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$_learned / ${trf('{0}턴', [_total])}',
              style: const TextStyle(color: AppColors.cal, fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuGrid extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // 메뉴 순서(일본어앱 2026-11-07): 기초 → 문법 → 회화 → 단어 → 참고.
    final sections = <(String, List<_MenuItem>)>[
      (tr('기초'), [
        _MenuItem(label: tr('키릴 문자와 발음'), sub: 'Алфави́т', badge: 'Ё', color: AppColors.er, ach: 'alpha',
          builder: (_) => const AlphabetScreen()),
        // 키보드 연습은 기초 칸에도(사용자 12-03) — 부록 안의 것과 같은 화면.
        _MenuItem(label: tr('키보드 연습'), sub: tr('러시아어 자판(ЙЦУКЕН) · L0 문장 따라 쓰기'), badge: '⌨', color: AppColors.kinDeep,
          builder: (_) => const KeyboardPracticeScreen()),
      ]),
      (tr('문법'), [
        _MenuItem(label: tr('문법'), sub: 'Грамматика', badge: 'G', color: AppColors.rojoDeep,
          builder: (_) => const GrammarHubScreen()),
        _MenuItem(label: tr('언어감각 익히기'), sub: tr('통째로 외워 격 감각 익히기'), badge: '感', color: AppColors.ai, ach: 'sense',
          builder: (_) => const SenseCourseScreen()),
      ]),
      (tr('회화'), [
        _MenuItem(label: tr('L0 자주 쓰는 문장'), sub: tr('상황 묶음 · 동네 지도'), badge: 'L0', color: AppColors.matcha, ach: 'l0',
          builder: (_) => const L0CourseScreen()),
        _MenuItem(label: tr('회화'), sub: 'Разговор', badge: 'Ch', color: AppColors.beni,
          builder: (_) => const DialogueHomeScreen()),
        _MenuItem(label: tr('문장 카드'), sub: 'Фразы', badge: 'S', color: AppColors.tinta,
          builder: (_) => const SentenceFlashcardScreen()),
        _MenuItem(label: tr('문장 말하기'), sub: tr('한글 보고 러시아어로'), badge: '🎙', color: AppColors.rojo,
          builder: (_) => const SpeakingPracticeScreen()),
        // AI 회화 작성(일본어앱 맞춤 회화와 같게) — 사용자 결정 2026-11-29 「보이기」
        if (kCustomScriptLive)
          _MenuItem(label: tr('맞춤 회화'), sub: tr('AI 가 내 상황으로 써 줌'), badge: 'AI', color: AppColors.kinDeep,
            builder: (_) => const CustomScriptScreen()),
      ]),
      (tr('단어'), [
        _MenuItem(label: tr('절벽 단어'), sub: trf('L0~L4 · 빈도 {0}', [CliffBands.fallback.capLabel]), badge: 'F', color: AppColors.mar,
          builder: (_) => const WordFreqScreen()),
        _MenuItem(label: tr('단어 카드'), sub: 'Карточки', badge: 'R', color: AppColors.gualdaDeep,
          builder: (_) => const WordFlashcardScreen()),
      ]),
      // 말하기 시험(사용자 결정 2026-12-03) — 첫 주제는 무료, 나머지는 「프로+OPI」
      (tr('시험'), [
        _MenuItem(label: 'OPI · OPIc', sub: tr('실전연습 · 내 답안 만들기'), badge: '🎤', color: AppColors.ai,
          builder: (_) => const OpiScreen()),
      ]),
      (tr('참고'), [
        _MenuItem(label: tr('표현'), sub: 'Выражения', badge: 'E', color: AppColors.rojoLight,
          builder: (_) => TopicVocabScreen(
              title: tr('주제별 표현'),
              asset: 'assets/data/vocab/travel_expressions.json')),
        _MenuItem(label: tr('청크 검색'), sub: 'Поиск', badge: '🔍', color: AppColors.gualdaDeep,
          builder: (_) => const ChunkSearchScreen()),
      ]),
      // 부록(베트남어앱 2026-12-03, 주간 점검 2-13) — 배우기 맨 아래: 생활 낱말 그림 카드 · 키보드 연습
      (tr('부록'), [
        _MenuItem(label: tr('부록'), sub: tr('그림 낱말 카드 · 키보드'), badge: '+', color: AppColors.kinDeep,
          builder: (_) => const AppendixScreen()),
      ]),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CurriculumHomeCard(), // 토크버스 커리큘럼(홈 첫 자리, 2026-11-22 CURRICULUM_SPEC)
        for (final (title, items) in sections) ...[
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.tintaLight)),
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: 150, // 고정 높이 — 아이패드 왼쪽 좁은 칸(300~440)에서 비율로 잡으면 아래가 넘친다
            ),
            itemCount: items.length,
            itemBuilder: (context, i) => _MenuTile(item: items[i]),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _MenuItem {
  final String label;
  final String sub;
  final String badge;
  final Color color;
  final WidgetBuilder builder;

  /// 달성률 갈래 — 있으면 칸 오른쪽 위에 동그란 달성률.
  final String? ach;
  _MenuItem({
    this.ach,
    required this.label,
    required this.sub,
    required this.badge,
    required this.color,
    required this.builder,
  });
}

class _MenuTile extends StatelessWidget {
  final _MenuItem item;
  const _MenuTile({required this.item});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => openPane(context, item.builder),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.cal,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.gualda),
          boxShadow: const [
            BoxShadow(color: Color(0x1A32325D), blurRadius: 5, offset: Offset(0, 2), spreadRadius: -1),
            BoxShadow(color: Color(0x14000000), blurRadius: 3, offset: Offset(0, 1), spreadRadius: -1),
          ],
        ),
        child: Stack(children: [
          Positioned.fill(child: Padding(
          padding: const EdgeInsets.all(10),
          // 좁은 화면·큰 글자에서 타일 높이를 넘치지 않게 줄여 그린다(아이폰 컷에서 16px 넘침)
          child: LayoutBuilder(builder: (context, box) => FittedBox(fit: BoxFit.scaleDown, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: box.maxWidth), child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              TileBadge(text: item.badge, size: 44, color: item.color),
              const SizedBox(height: 8),
              _WordSafeLabel(item.label, box.maxWidth),
              const SizedBox(height: 2),
              Text(
                item.sub,
                style: const TextStyle(fontSize: 10, color: AppColors.tintaLight),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          )))),
        )),
          if (item.ach != null) Positioned(top: 6, right: 6, child: AchBuilder(builder: (context, s) => AchRing(s?.area(item.ach!), size: 24))),
        ]),
      ),
    );
  }
}

/// 타일 제목 — 줄바꿈은 낱말 사이에서만. 가장 긴 낱말이 타일 폭보다 길면(독일어 합성어·「pronunciation」 등) 글자를 줄여 한 낱말이 끊기지 않게 한다.
class _WordSafeLabel extends StatelessWidget {
  final String ko;
  final double width;
  const _WordSafeLabel(this.ko, this.width);

  static const _base = TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.tinta);

  @override
  Widget build(BuildContext context) {
    final shown = UiLang.tr(ko);
    final scaler = MediaQuery.textScalerOf(context);
    var widest = 0.0;
    for (final w in shown.split(RegExp(r'\s+'))) {
      if (w.isEmpty) continue;
      final tp = TextPainter(text: TextSpan(text: w, style: _base), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 1)..layout();
      if (tp.width > widest) widest = tp.width;
    }
    final size = widest > width && width > 0 ? (13 * width / widest).clamp(8.0, 13.0) : 13.0;
    return Text(ko, textAlign: TextAlign.center, style: _base.copyWith(fontSize: size - (widest > width ? 0.2 : 0)));
  }
}

