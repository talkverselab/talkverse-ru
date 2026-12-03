import 'package:flutter/material.dart' hide Text;
import '../core/tr_text.dart';

import '../core/l10n.dart';
import '../core/pane.dart';
import '../core/platform.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../services/achievements.dart';
import '../services/ko_reading.dart';
import '../services/tts_service.dart';
import 'l0_course_screen.dart' show L0Data, L0Item, speakL0;

/// 키보드 연습(베트남어앱 2026-11-25·12-03 방식, 주간 점검 2-13 부록) — 첫 화면 = 러시아어 자판(ЙЦУКЕН) 한 장 + 「문장 따라 쓰기」 줄.
/// 따라 쓰기 = 보이는 문장을 그대로 친다. 낱말마다 맞으면 초록, 다 맞으면 다음으로. 틀렸다는 표시는 하지 않는다.
/// 견줄 때 대소문자·강세 부호·문장부호는 보지 않고, ё 는 е 로 쳐도 맞다(러시아 사람들도 흔히 е 로 친다).
/// 자료: L0 자주 쓰는 문장(상황 묶음 그대로).
class TypeSet {
  final String id, title;
  final List<L0Item> items;
  const TypeSet(this.id, this.title, this.items);
}

class KeyboardData {
  static Future<List<TypeSet>> load() async => [for (final b in (await L0Data.load()).bundles) TypeSet('b${b.n}', b.title, b.items)];
}

/// 견주기용으로 고른 꼴 — 소문자, 강세 부호·문장부호 없음, ё → е.
String kbdNorm(String s) => s
    .toLowerCase()
    .replaceAll('́', '')
    .replaceAll('ё', 'е')
    .replaceAll(RegExp(r'[.,!?;:«»"“”„…()—–]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// 낱말 하나가 맞는가(위와 같은 기준).
bool kbdSame(String a, String b) => kbdNorm(a) == kbdNorm(b);

/// 다 쳐 본 묶음(묶음 id) — Prefs(ru_ 접두).
class KeyboardProgress {
  static const _key = 'keyboard_done_v1';
  static Future<Set<String>> done() async => ((await Prefs.getInstance()).getStringList(_key) ?? const []).toSet();
  static Future<void> mark(String id) async {
    final p = await Prefs.getInstance();
    await p.setStringList(_key, ({...?p.getStringList(_key), id}).toList());
    await Achieve.touch();
  }
}

class KeyboardPracticeScreen extends StatefulWidget {
  const KeyboardPracticeScreen({super.key});

  @override
  State<KeyboardPracticeScreen> createState() => _KeyboardPracticeScreenState();
}

class _KeyboardPracticeScreenState extends State<KeyboardPracticeScreen> {
  List<TypeSet>? _sets;
  Set<String> _done = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<TypeSet> s;
    try {
      s = await KeyboardData.load();
    } catch (_) {
      s = const [];
    }
    final d = await KeyboardProgress.done();
    if (mounted) {
      setState(() {
        _sets = s;
        _done = d;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sets = _sets;
    return Scaffold(
      backgroundColor: AppColors.washiDeep,
      appBar: AppBar(title: Text(tr('키보드 연습'))),
      body: sets == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset(context)), children: [
              const KeyboardLayoutCard(),
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 18, 2, 6),
                child: Text(tr('문장 따라 쓰기'), style: const TextStyle(color: AppColors.sumi, fontSize: 14, fontWeight: FontWeight.w800)),
              ),
              for (final s in sets) _tile(s),
            ]),
    );
  }

  Widget _tile(TypeSet s) {
    final done = _done.contains(s.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.washi,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.line)),
        child: ListTile(
          key: ValueKey('kbd-${s.id}'),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          onTap: () async {
            await openFull(context, (_) => TypingScreen(set: s));
            _load();
          },
          title: Text('${tr(s.title)} · ${trf('{0}문장', [s.items.length])}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.sumi)),
          subtitle: Text(s.items.first.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          trailing: Icon(done ? Icons.check_circle_rounded : Icons.chevron_right_rounded, color: done ? AppColors.matcha : AppColors.muted),
        ),
      ),
    );
  }
}

/// 러시아어 표준 자판(ЙЦУКЕН) 한 장 — 설명은 이것뿐.
class KeyboardLayoutCard extends StatelessWidget {
  const KeyboardLayoutCard({super.key});

  static const rows = ['йцукенгшщзхъ', 'фывапролджэ', 'ячсмитьбю'];

  /// 영어 자판에서 같은 자리의 글쇠(익숙한 자리로 외우기).
  static const qwerty = ['qwertyuiop[]', 'asdfghjkl;\'', 'zxcvbnm,.'];

  @override
  Widget build(BuildContext context) {
    Widget key(String ru, String en) => Container(
          width: 25,
          height: 34,
          margin: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(color: AppColors.washi, borderRadius: BorderRadius.circular(5), border: Border.all(color: AppColors.sumi.withValues(alpha: 0.25))),
          child: Stack(children: [
            Center(child: Text(ru, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.sumi))),
            Positioned(right: 2, bottom: 0, child: Text(en, style: const TextStyle(fontSize: 8, color: AppColors.muted))),
          ]),
        );
    return Container(
      key: const ValueKey('kbd-layout'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.washi, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('러시아어 자판 (ЙЦУКЕН)'), style: const TextStyle(color: AppColors.sumi, fontSize: 15, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(tr('휴대폰 키보드에 「러시아어」를 추가하세요. 러시아에서 쓰는 표준 배열이에요. 작은 글씨는 영어 자판에서 같은 자리의 글쇠예요.'),
            style: const TextStyle(color: AppColors.sumiLight, fontSize: 12.5, height: 1.5)),
        const SizedBox(height: 10),
        Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(children: [
              for (var r = 0; r < rows.length; r++)
                Padding(
                  padding: EdgeInsets.only(left: r * 10.0),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < rows[r].length; i++) key(rows[r][i], i < qwerty[r].length ? qwerty[r][i] : ''),
                  ]),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        Text(tr('ё 는 е 를 길게 누르면 나와요. е 로 쳐도 맞게 쳐 줘요. 강세 부호는 치지 않아요.'),
            style: const TextStyle(color: AppColors.beniDeep, fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.45)),
      ]),
    );
  }
}

/// 따라 쓰기 — 보이는 문장을 그대로 친다. 낱말마다 맞으면 초록. 다 맞으면 다음 문장으로.
class TypingScreen extends StatefulWidget {
  final TypeSet set;
  const TypingScreen({super.key, required this.set});

  /// 테스트에서 소리를 끈다.
  @visibleForTesting
  static bool muted = false;

  @override
  State<TypingScreen> createState() => _TypingScreenState();
}

class _TypingScreenState extends State<TypingScreen> {
  final _c = TextEditingController();
  final _focus = FocusNode();
  int _i = 0;
  bool _ok = false;
  bool _finished = false;

  L0Item get _it => widget.set.items[_i];

  void _speak() {
    if (!TypingScreen.muted) speakL0(_it.text);
  }

  @override
  void initState() {
    super.initState();
    _c.addListener(_check);
    // 문장이 나오면 바로 들려준다 — 첫 문장은 화면이 뜬 뒤에
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _speak();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    TtsService.instance.stop();
    super.dispose();
  }

  void _check() {
    final ok = kbdSame(_c.text, _it.text);
    if (ok != _ok && ok) _speak();
    setState(() => _ok = ok);
  }

  Future<void> _next() async {
    if (_i + 1 >= widget.set.items.length) {
      await KeyboardProgress.mark(widget.set.id);
      if (mounted) setState(() => _finished = true);
      return;
    }
    setState(() {
      _i++;
      _ok = false;
    });
    _c.clear();
    _focus.requestFocus();
    _speak();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.set.items.length;
    return Scaffold(
      backgroundColor: AppColors.washiDeep,
      appBar: AppBar(
        title: Text('${tr(widget.set.title)} · ${_finished ? n : _i + 1}/$n', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        actions: const [KoReadingToggleAction()],
      ),
      body: SafeArea(top: false, child: _finished ? _doneView() : _typeView()),
    );
  }

  Widget _doneView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.check_circle_rounded, size: 46, color: AppColors.matcha),
            const SizedBox(height: 12),
            Text(trf('{0}문장을 다 쳐 봤어요', [widget.set.items.length]), key: const ValueKey('kbd-done'),
                style: const TextStyle(color: AppColors.sumi, fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.of(context).maybePop(), child: Text(tr('목록으로'))),
          ]),
        ),
      );

  Widget _typeView() {
    final it = _it;
    final target = it.text.split(' ');
    final typed = _c.text.trim().split(RegExp(r'\s+'));
    return ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset(context)), children: [
      LinearProgressIndicator(value: _i / widget.set.items.length, backgroundColor: AppColors.line, color: AppColors.matcha, minHeight: 4),
      const SizedBox(height: 18),
      Center(
        child: Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 4, children: [
          for (var k = 0; k < target.length; k++)
            Text(target[k],
                key: ValueKey('kbd-word-$k'),
                style: TextStyle(
                  fontSize: target.length <= 2 ? 36 : 26,
                  fontWeight: FontWeight.w800,
                  color: k < typed.length && kbdSame(typed[k], target[k]) ? AppColors.matcha : AppColors.sumi,
                )),
        ]),
      ),
      if (it.reading.isNotEmpty)
        Center(child: KoReadingText(it.reading, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.beniDeep))),
      Center(child: Text(it.ko, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, color: AppColors.sumiLight))),
      const SizedBox(height: 16),
      TextField(
        key: const ValueKey('kbd-input'),
        controller: _c,
        focusNode: _focus,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _ok ? _next() : _focus.requestFocus(),
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.sumi),
        decoration: InputDecoration(
          hintText: UiLang.tr('여기에 따라 쓰세요'),
          filled: true,
          fillColor: AppColors.washi,
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _ok ? AppColors.matcha : AppColors.line, width: _ok ? 2 : 1)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _ok ? AppColors.matcha : AppColors.beni, width: 2)),
          suffixIcon: _ok ? const Icon(Icons.check_circle_rounded, color: AppColors.matcha) : null,
        ),
      ),
      const SizedBox(height: 12),
      Row(children: [
        TextButton.icon(onPressed: _speak, icon: const Icon(Icons.volume_up, size: 18), label: Text(tr('듣기'))),
        const Spacer(),
        FilledButton(
          key: const ValueKey('kbd-next'),
          style: FilledButton.styleFrom(backgroundColor: _ok ? AppColors.matcha : AppColors.beni),
          onPressed: _next,
          child: Text(_ok ? tr('다음') : tr('건너뛰기')),
        ),
      ]),
    ]);
  }
}
