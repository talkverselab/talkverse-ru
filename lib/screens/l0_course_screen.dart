import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/pane.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../services/dialogue_audio.dart';
import '../services/ko_reading.dart';
import '../services/learner_prefs.dart';
import '../services/tts_service.dart';
import '../services/script_sync.dart';
import '../services/usage.dart';

/// 「L0 자주 쓰는 문장」 — 러시아 사람이 정말 많이 쓰는 문장 200개(사용자 2026-12-02, 베트남어앱 과정이 본보기).
/// 하루 20문장, 2일차부터는 전날까지 배운 문장을 모두 다시 본다(누적 복습). 달성률과 칭찬만 보여 준다(점수·벌점 없음).
/// 문장 원본 = tools/build_l0_sentences.py → assets/data/sentences/l0_sentences_ru.json. 녹음(서버 음성 목록의 l0_ 줄)이 있으면 녹음, 없으면 기기 TTS 로 읽는다.
class L0Item {
  final String id, ru, rd, ko;
  final String? ruF, rdF; // 여성 학습자판(성별로 꼴이 바뀌는 문장만)
  const L0Item(this.id, this.ru, this.rd, this.ko, this.ruF, this.rdF);
  String get text => LearnerPrefs.isFemale && ruF != null ? ruF! : ru;
  String get reading => LearnerPrefs.isFemale && rdF != null ? rdF! : rd;
}

class L0Data {
  static const perDay = 20;
  static Future<List<L0Item>>? _f;
  static int _fRev = -1;

  /// 문장 = `sentences/l0_sentences_ru.json` — 서버 원고에 새 판이 있으면 그것, 없으면 앱 안 것(ScriptSync, 2026-12-03).
  static Future<List<L0Item>> load() async {
    await ScriptSync.instance.init();
    if (_f == null || _fRev != ScriptSync.instance.shownRev) {
      _fRev = ScriptSync.instance.shownRev;
      _f = ScriptSync.instance.load('sentences/l0_sentences_ru.json').then(parse);
    }
    return _f!;
  }

  static List<L0Item> parse(String raw) => [
        for (final set in ((json.decode(raw) as Map<String, dynamic>)['sets'] as List).cast<Map<String, dynamic>>())
          for (final s in (set['sentences'] as List).cast<Map<String, dynamic>>())
            L0Item(s['id'] as String, s['ru'] as String, (s['rd'] as String?) ?? '', s['ko'] as String, s['ru_f'] as String?, s['rd_f'] as String?),
      ];

  static int dayCount(List<L0Item> all) => (all.length / perDay).ceil();
  static List<L0Item> newOf(List<L0Item> all, int day) => all.skip((day - 1) * perDay).take(perDay).toList();
  static List<L0Item> reviewOf(List<L0Item> all, int day) => all.take((day - 1) * perDay).toList();
  static int rate(Set<String> known, List<L0Item> items) =>
      items.isEmpty ? 0 : (items.where((e) => known.contains(e.id)).length * 100 / items.length).round();

  /// 달성률에 맞춘 칭찬 한 줄(벌점·재촉 없음).
  static String cheer(int pct) => pct >= 100
      ? '전부 외웠어요. 대단해요!'
      : pct >= 70
          ? '거의 다 왔어요. 잘하고 있어요!'
          : pct >= 30
              ? '차곡차곡 쌓이고 있어요.'
              : pct > 0
                  ? '좋은 시작이에요!'
                  : '들어 보고, 외운 문장에 표시해 보세요.';
}

class L0Progress {
  static const _known = 'l0_known_v1', _days = 'l0_days_v1';
  static Future<Set<String>> _get(String k) async => ((await Prefs.getInstance()).getStringList(k) ?? const <String>[]).toSet();
  static Future<Set<String>> known() => _get(_known);
  static Future<Set<String>> days() => _get(_days);
  static Future<void> setKnown(String id, bool ok) async {
    final p = await Prefs.getInstance();
    final s = (p.getStringList(_known) ?? <String>[]).toSet();
    ok ? s.add(id) : s.remove(id);
    await p.setStringList(_known, s.toList());
  }

  static Future<void> markDay(int day) async {
    final p = await Prefs.getInstance();
    await p.setStringList(_days, ((p.getStringList(_days) ?? <String>[]).toSet()..add('$day')).toList());
  }
}

class _Meter extends StatelessWidget {
  final int pct;
  final String label;
  const _Meter({required this.pct, required this.label});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 12.5, color: AppColors.muted, fontWeight: FontWeight.w700))),
          Text('$pct%', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.sumi)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: pct / 100, minHeight: 8, backgroundColor: AppColors.line, color: AppColors.matcha),
        ),
      ]);
}

/// 과정 첫 화면 — 달성률 + 날짜별 목록.
class L0CourseScreen extends StatefulWidget {
  const L0CourseScreen({super.key});
  @override
  State<L0CourseScreen> createState() => _L0CourseScreenState();
}

class _L0CourseScreenState extends State<L0CourseScreen> {
  List<L0Item>? _all;
  Set<String> _known = {}, _days = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await L0Data.load();
    final known = await L0Progress.known(), days = await L0Progress.days();
    if (mounted) {
      setState(() {
        _all = all;
        _known = known;
        _days = days;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    return Scaffold(
      backgroundColor: AppColors.cal,
      appBar: AppBar(title: Text(tr('L0 자주 쓰는 문장')), actions: const [KoReadingToggleAction()]),
      body: all == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Text(tr('러시아 사람이 정말 많이 쓰는 문장을 하루 20개씩. 2일차부터는 앞에서 배운 문장도 함께 다시 봅니다.'),
                  style: const TextStyle(fontSize: 13, color: AppColors.sumiLight, height: 1.5)),
              const SizedBox(height: 14),
              _Meter(pct: L0Data.rate(_known, all), label: trf('외운 문장 {0} / {1}', [_known.where((id) => all.any((e) => e.id == id)).length, all.length])),
              const SizedBox(height: 6),
              Text(tr(L0Data.cheer(L0Data.rate(_known, all))), style: const TextStyle(fontSize: 12.5, color: AppColors.matcha, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              for (var day = 1; day <= L0Data.dayCount(all); day++) _dayTile(all, day),
            ]),
    );
  }

  Widget _dayTile(List<L0Item> all, int day) {
    final items = L0Data.newOf(all, day);
    final done = _days.contains('$day');
    final review = (day - 1) * L0Data.perDay;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      color: AppColors.calDeep,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.line)),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: done ? AppColors.matcha : AppColors.beniLight,
          foregroundColor: Colors.white,
          child: done ? const Icon(Icons.check, size: 20) : Text('$day', style: const TextStyle(fontWeight: FontWeight.w900)),
        ),
        title: Text(trf('{0}일차', [day]), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.sumi)),
        subtitle: Text(
          '${items.first.text} …\n${review == 0 ? trf('새 문장 {0}', [items.length]) : trf('새 문장 {0} · 복습 {1}', [items.length, review])} · ${L0Data.rate(_known, items)}%',
          style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5),
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        onTap: () async {
          await openFull(context, (_) => L0DayScreen(day: day));
          _load();
        },
      ),
    );
  }
}

/// 하루치 — 새 문장 20개, 그 아래 누적 복습(전날까지 전부).
class L0DayScreen extends StatefulWidget {
  final int day;
  const L0DayScreen({super.key, required this.day});
  @override
  State<L0DayScreen> createState() => _L0DayScreenState();
}

class _L0DayScreenState extends State<L0DayScreen> {
  List<L0Item>? _all;
  Set<String> _known = {};

  @override
  void initState() {
    super.initState();
    Usage.l0Day(widget.day);
    Future.wait([L0Data.load(), L0Progress.known()]).then((r) {
      if (mounted) {
        setState(() {
          _all = r[0] as List<L0Item>;
          _known = r[1] as Set<String>;
        });
      }
    });
  }

  @override
  void dispose() {
    DialogueAudio.instance.stop();
    super.dispose();
  }

  /// 녹음이 있으면 녹음, 없으면 기기 TTS.
  Future<void> _speak(L0Item e) async {
    if (await DialogueAudio.instance.playSentence(e.text)) return;
    await TtsService.instance.speak(e.text.replaceAll('\u0301', ''));
  }

  Future<void> _toggle(L0Item e) async {
    final ok = !_known.contains(e.id);
    setState(() => ok ? _known.add(e.id) : _known.remove(e.id));
    await L0Progress.setKnown(e.id, ok);
  }

  Future<void> _finish(int pct) async {
    await L0Progress.markDay(widget.day);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${trf('{0}일차 끝!', [widget.day])} ${tr(L0Data.cheer(pct))}')));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    if (all == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final fresh = L0Data.newOf(all, widget.day), review = L0Data.reviewOf(all, widget.day);
    final pct = L0Data.rate(_known, [...fresh, ...review]);
    return Scaffold(
      backgroundColor: AppColors.cal,
      appBar: AppBar(title: Text(trf('{0}일차', [widget.day])), actions: const [KoReadingToggleAction()]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
        _Meter(pct: pct, label: tr('오늘 볼 문장 가운데 외운 것')),
        const SizedBox(height: 14),
        _head(trf('새 문장 {0}', [fresh.length])),
        for (final e in fresh) _card(e),
        if (review.isNotEmpty) ...[
          const SizedBox(height: 10),
          _head(trf('누적 복습 {0}', [review.length])),
          for (final e in review) _card(e),
        ],
        const SizedBox(height: 14),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.beni, minimumSize: const Size.fromHeight(48)),
          onPressed: () => _finish(pct),
          child: Text(tr('오늘 분량 끝')),
        ),
      ]),
    );
  }

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 2),
        child: Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.sumiLight)),
      );

  Widget _card(L0Item e) {
    final ok = _known.contains(e.id);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      color: ok ? AppColors.calDeep : AppColors.cal,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _speak(e),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
          child: Row(children: [
            const Icon(Icons.volume_up_rounded, size: 18, color: AppColors.beni),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.sumi, height: 1.35)),
                if (e.reading.isNotEmpty) KoReadingText(e.reading, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                Text(e.ko, style: const TextStyle(fontSize: 13.5, color: AppColors.sumiLight, height: 1.4)),
              ]),
            ),
            IconButton(
              tooltip: tr(ok ? '외웠어요' : '외웠으면 누르기'),
              icon: Icon(ok ? Icons.check_circle : Icons.radio_button_unchecked, color: ok ? AppColors.matcha : AppColors.muted),
              onPressed: () => _toggle(e),
            ),
          ]),
        ),
      ),
    );
  }
}
