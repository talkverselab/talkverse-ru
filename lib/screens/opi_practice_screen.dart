import 'dart:convert';

import 'package:flutter/material.dart' hide Text;
import '../core/tr_text.dart';
import '../core/l10n.dart';
import '../core/platform.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../services/entitlement.dart';
import '../services/script_sync.dart';
import '../services/tts_service.dart';
import '../services/usage.dart';

/// OPI·OPIc 실전연습(사용자 결정 2026-12-03, 베트남어앱 실전연습을 옮김): 주제를 고르고 → 답안 단계(기본·업그레이드·고급)를 고르고 →
/// 한국어 질문에 답하면 → 그 사람에게 맞는 러시아어 답안이 만들어지고 → 그 답안을 외운다.
/// 자료 `opi/practice_ru.json`(서버 원고, tools/build_opi_practice_ru.py ← data/opi/practice_src.py, 자체 작성) =
/// {topics:[{id,group,title,q:{ru,ko},slots:[{id,ask,hint?,options?:[{ko,ru,f?,rf?}]}],basic,upgraded,advanced:[{ru,ko}]}]}.
/// 러시아어 틀: {칸}·{칸:꼴}(보기의 rf), 말하는 사람의 성에 따라 <남성|여성>. 한국어 틀은 베트남어앱과 같다({칸:꼴}·[이/가] 조사).
/// 잠금: 첫 주제만 맛보기, 나머지는 「프로+OPI」·언어 평생·종합([Entitlement.exam]). 열람 기록 = opi/<주제 id>.
class OpiPractice {
  static const asset = 'opi/practice_ru.json';
  static const levels = ['basic', 'upgraded', 'advanced'];
  static Future<List<Map<String, dynamic>>>? _f;
  static Future<List<Map<String, dynamic>>> load() => _f ??= ScriptSync.instance
      .load(asset)
      .then((raw) => parse(raw))
      .catchError((Object e) {
        _f = null;
        throw e;
      });
  static List<Map<String, dynamic>> parse(String raw) => ((jsonDecode(raw) as Map<String, dynamic>)['topics'] as List).cast<Map<String, dynamic>>();
  static void clear() => _f = null;

  static final _refKo = RegExp(r'\{(\w+)(?::([^}\]]+))?\}(?:\[([^\]]+)\])?');
  static final _refRu = RegExp(r'\{(\w+)(?::([^}]+))?\}');
  static final _gender = RegExp(r'<([^<>|]*)\|([^<>|]*)>');

  /// 받침이 있는가 — 한글은 종성으로, 숫자는 읽는 소리로, 그 밖(로마자 이름 등)은 없는 것으로 본다. 반환 = 종성 번호(없으면 0).
  static int batchim(String w) {
    final t = w.replaceAll(RegExp(r'[)\s]+$'), '');
    if (t.isEmpty) return 0;
    final c = t.codeUnitAt(t.length - 1);
    if (c >= 0xAC00 && c <= 0xD7A3) return (c - 0xAC00) % 28;
    return '013678'.contains(t[t.length - 1]) ? 1 : 0;
  }

  /// 러시아어 틀 채우기 — {칸} 에 고른 러시아어, {칸:꼴} 에 그 격·꼴, <남|여> 는 [female] 로. [cap] 이면 첫 글자를 대문자로.
  static String fillRu(String tpl, Map<String, dynamic> slots, Map<String, String> ans, {bool female = false, bool cap = true}) {
    final s = tpl
        .replaceAllMapped(_refRu, (m) {
          final o = option(slots[m.group(1)], ans[m.group(1)]);
          if (o == null) return ans[m.group(1)] ?? '';
          return (m.group(2) == null ? null : (o['rf'] as Map?)?[m.group(2)] as String?) ?? o['ru'] as String;
        })
        .replaceAllMapped(_gender, (m) => m.group(female ? 2 : 1)!);
    return s.isEmpty || !cap ? s : s[0].toUpperCase() + s.substring(1);
  }

  /// 한국어 틀 채우기 — {칸} = 보기 이름, {칸:꼴} = 그 꼴, 뒤의 [이/가] 는 받침에 맞춰.
  /// 화면 언어가 한국어가 아니고 틀의 번역이 있으면 번역 틀을 채운다 — 보기도 번역된 말로 넣고 조사는 붙이지 않는다.
  static String fillKo(String tpl, Map<String, dynamic> slots, Map<String, String> ans) {
    if (UiLang.code != 'ko') {
      final t = UiLang.tr(tpl);
      if (t != tpl) {
        return t.replaceAllMapped(_refKo, (m) {
          final o = option(slots[m.group(1)], ans[m.group(1)]);
          if (o == null) return ans[m.group(1)] ?? '';
          return UiLang.tr((m.group(2) == null ? null : (o['f'] as Map?)?[m.group(2)] as String?) ?? o['ko'] as String);
        });
      }
    }
    return tpl.replaceAllMapped(_refKo, (m) {
      final o = option(slots[m.group(1)], ans[m.group(1)]);
      var w = o == null ? (ans[m.group(1)] ?? '') : ((m.group(2) == null ? null : (o['f'] as Map?)?[m.group(2)] as String?) ?? o['ko'] as String);
      final josa = m.group(3);
      if (josa != null) {
        final p = josa.split('/'), b = batchim(w);
        w += (b == 0 || (josa == '으로/로' && b == 8)) ? p[1] : p[0];
      }
      return w;
    });
  }

  static Map<String, dynamic>? option(dynamic slot, String? key) {
    final opts = ((slot as Map?)?['options'] as List?)?.cast<Map<String, dynamic>>();
    if (opts == null || key == null) return null;
    return opts.where((o) => o['ko'] == key).firstOrNull;
  }

  /// 소리 내어 읽을 글 — 강세 부호는 뺀다.
  static String speakable(String ru) => ru.replaceAll('́', '');
}

/// 주제별 낱말(사용자 결정 2026-12-03, 베트남어앱 OPI 메뉴의 주제별 낱말을 옮김) — 실전연습 주제마다 답안에 쓰이는 낱말.
/// 자료 `opi/words_ru.json`(서버 원고, tools/build_opi_words_ru.py ← data/opi/words_src.py, 자체 작성) =
/// {topics:[{id, words:[{ru, ko, ex?:{ru, ko}}]}]} — id 는 실전연습 주제와 같고, 잠금도 그 주제 차례를 따른다(첫 주제만 맛보기).
class OpiWords {
  static const asset = 'opi/words_ru.json';
  static Future<Map<String, List<Map<String, dynamic>>>>? _f;
  static Future<Map<String, List<Map<String, dynamic>>>> load() => _f ??= ScriptSync.instance
      .load(asset)
      .then((raw) => parse(raw))
      .catchError((Object e) {
        _f = null;
        throw e;
      });
  static Map<String, List<Map<String, dynamic>>> parse(String raw) => {
        for (final t in ((jsonDecode(raw) as Map<String, dynamic>)['topics'] as List).cast<Map<String, dynamic>>())
          t['id'] as String: (t['words'] as List).cast<Map<String, dynamic>>(),
      };
  static void clear() => _f = null;

  /// 소리 내어 읽을 표제어 — 강세 부호·괄호 설명을 빼고 「남 / 여」는 쉼표로.
  static String speakable(String ru) => OpiPractice.speakable(ru).replaceAll(RegExp(r'\s*\(.*?\)'), '').replaceAll(' / ', ', ');
}

/// 메뉴 「OPI · OPIc」 — 주제 목록(갈래별). 첫 주제는 누구나, 나머지는 「프로+OPI」 이용권.
class OpiScreen extends StatefulWidget {
  const OpiScreen({super.key});
  @override
  State<OpiScreen> createState() => _OpiScreenState();
}

class _OpiScreenState extends State<OpiScreen> {
  List<Map<String, dynamic>>? _topics;
  Map<String, List<Map<String, dynamic>>> _words = const {};
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    OpiPractice.load().then((t) {
      if (mounted) setState(() => _topics = t);
    }).catchError((_) {
      if (mounted) setState(() => _failed = true);
    });
    OpiWords.load().then((w) {
      if (mounted) setState(() => _words = w);
    }).catchError((_) {});
  }

  Future<void> _openWords(int i, Map<String, dynamic> t, List<Map<String, dynamic>> words) async {
    if (Entitlement.opiLocked(i)) {
      await Entitlement.showPaywall(context, examOnly: true);
      if (mounted) setState(() {});
      return;
    }
    await Navigator.push(context, MaterialPageRoute(builder: (_) => OpiWordsScreen(title: t['title'] as String, words: words)));
    if (mounted) setState(() {});
  }

  Future<void> _open(int i, Map<String, dynamic> t) async {
    if (Entitlement.opiLocked(i)) {
      await Entitlement.showPaywall(context, examOnly: true);
      if (mounted) setState(() {});
      return;
    }
    await Navigator.push(context, MaterialPageRoute(builder: (_) => OpiPracticeScreen(topic: t)));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final topics = _topics;
    final rows = <Widget>[];
    String? group;
    for (var i = 0; i < (topics?.length ?? 0); i++) {
      final t = topics![i];
      if (t['group'] != group) {
        group = t['group'] as String;
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
          child: Text(group, style: const TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w800, letterSpacing: 0.3)),
        ));
      }
      final locked = Entitlement.opiLocked(i);
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: AppColors.cal,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.line)),
          child: ListTile(
            key: ValueKey('opi-practice-${t['id']}'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            leading: const Text('🎤', style: TextStyle(fontSize: 22)),
            title: Text(t['title'] as String, style: const TextStyle(color: AppColors.sumi, fontSize: 14.5, fontWeight: FontWeight.w800)),
            subtitle: Text((t['q'] as Map)['ko'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
            trailing: Icon(locked ? Icons.lock_outline : Icons.chevron_right, color: AppColors.muted),
            onTap: () => _open(i, t),
          ),
        ),
      ));
    }
    // 주제별 낱말 — 실전연습과 같은 주제·같은 잠금
    if (topics != null && _words.isNotEmpty) {
      rows.add(const Padding(
        padding: EdgeInsets.fromLTRB(4, 22, 4, 0),
        child: Text('주제별 낱말', style: TextStyle(color: AppColors.sumi, fontSize: 15, fontWeight: FontWeight.w800)),
      ));
      rows.add(const Padding(
        padding: EdgeInsets.fromLTRB(4, 4, 4, 0),
        child: Text('답안에 쓰는 낱말을 주제별로 모았어요. 누르면 발음을 들을 수 있어요.', style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.5)),
      ));
      group = null;
      for (var i = 0; i < topics.length; i++) {
        final t = topics[i];
        final ws = _words[t['id']];
        if (ws == null || ws.isEmpty) continue;
        if (t['group'] != group) {
          group = t['group'] as String;
          rows.add(Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
            child: Text(group, style: const TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w800, letterSpacing: 0.3)),
          ));
        }
        final locked = Entitlement.opiLocked(i);
        rows.add(Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: AppColors.cal,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.line)),
            child: ListTile(
              key: ValueKey('opi-words-${t['id']}'),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              leading: const Text('📝', style: TextStyle(fontSize: 22)),
              title: Text(t['title'] as String, style: const TextStyle(color: AppColors.sumi, fontSize: 14.5, fontWeight: FontWeight.w800)),
              subtitle: Text('${ws.take(3).map((w) => w['ru']).join(' · ')} …  ${trf('{0}낱말', [ws.length])}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
              trailing: Icon(locked ? Icons.lock_outline : Icons.chevron_right, color: AppColors.muted),
              onTap: () => _openWords(i, t, ws),
            ),
          ),
        ));
      }
    }
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(title: const Text('OPI · OPIc')),
      body: topics == null
          ? Center(child: _failed ? const Text('자료를 불러오지 못했어요. 잠시 뒤 다시 열어 주세요.') : const CircularProgressIndicator(color: AppColors.beni))
          : ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset(context)), children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 4, 4, 0),
                child: Text('실전연습에서는 한국어 질문에 답하면 내 러시아어 답안이 만들어지고, 그 답안을 외워요. 답안은 기본(IM)·업그레이드(IH)·고급(AL) 세 단계예요. 첫 주제는 누구나, 나머지는 「프로+OPI」 이용권으로 열려요.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.5)),
              ),
              ...rows,
            ]),
    );
  }
}

class OpiPracticeScreen extends StatefulWidget {
  final Map<String, dynamic> topic;
  const OpiPracticeScreen({super.key, required this.topic});
  @override
  State<OpiPracticeScreen> createState() => _OpiPracticeScreenState();
}

class _OpiPracticeScreenState extends State<OpiPracticeScreen> {
  static const _g = '_g'; // 말하는 사람의 성(m·f) — 답에 함께 저장
  String? _level; // basic | upgraded | advanced
  int _step = 0; // 몇 번째 질문
  final Map<String, String> _ans = {};
  final _text = TextEditingController();
  bool _loaded = false;

  List<Map<String, dynamic>> get _slots => (widget.topic['slots'] as List).cast<Map<String, dynamic>>();
  Map<String, dynamic> get _slotMap => {for (final s in _slots) s['id'] as String: s};
  String get _key => 'opi_practice_${widget.topic['id']}';
  List<Map<String, dynamic>> get _lines => ((widget.topic[_level] as List?) ?? const []).cast<Map<String, dynamic>>();

  /// 이 단계 원고에 쓰이는 칸만 묻는다. 남성형·여성형이 갈리는 말이 있으면 맨 앞에 성을 묻는다.
  List<Map<String, dynamic>> get _asked {
    final used = <String>{};
    var gender = false;
    for (final l in _lines) {
      for (final m in RegExp(r'\{(\w+)').allMatches('${l['ru']} ${l['ko']}')) {
        used.add(m.group(1)!);
      }
      if ((l['ru'] as String).contains('<')) gender = true;
    }
    final slots = [for (final s in _slots) if (used.contains(s['id'])) s];
    if (!gender) {
      gender = slots.any((s) => ((s['options'] as List?) ?? const []).any((o) => '${(o as Map)['ru']} ${o['rf'] ?? ''}'.contains('<')));
    }
    return [
      if (gender)
        {
          'id': _g,
          'ask': '어느 꼴로 말할까요? 러시아어는 말하는 사람에 따라 과거형·형용사 꼴이 달라요.',
          'options': [
            {'ko': '남성형', 'ru': 'я был, я рад'},
            {'ko': '여성형', 'ru': 'я была́, я ра́да'},
          ],
        },
      ...slots,
    ];
  }

  bool get _female => _ans[_g] == '여성형';

  @override
  void initState() {
    super.initState();
    Usage.opi(widget.topic['id'] as String);
    Prefs.getInstance().then((p) {
      final raw = p.getString(_key);
      if (raw != null) {
        try {
          final j = jsonDecode(raw) as Map<String, dynamic>;
          final lv = j['level'] as String?;
          _level = OpiPractice.levels.contains(lv) ? lv : null;
          _ans.addAll((j['ans'] as Map).cast<String, String>());
          if (_level != null) _step = _asked.length; // 저장된 답안이 있으면 바로 답안으로
        } catch (_) {}
      }
      if (mounted) setState(() => _loaded = true);
    });
  }

  @override
  void dispose() {
    _text.dispose();
    TtsService.instance.stop();
    super.dispose();
  }

  Future<void> _save() async => (await Prefs.getInstance()).setString(_key, jsonEncode({'level': _level, 'ans': _ans}));

  void _answer(String id, String v) {
    setState(() {
      _ans[id] = v;
      _step++;
      _text.clear();
    });
    _save();
  }

  void _restart() => setState(() {
        _level = null;
        _step = 0;
        _ans.clear();
      });

  List<(String, String)> get _script => [
        for (final l in _lines)
          (OpiPractice.fillRu(l['ru'] as String, _slotMap, _ans, female: _female), OpiPractice.fillKo(l['ko'] as String, _slotMap, _ans)),
      ];

  static String _levelName(String lv) => switch (lv) { 'basic' => tr('기본 답안 · IM'), 'upgraded' => tr('업그레이드 답안 · IH'), _ => tr('고급 답안 · AL') };

  @override
  Widget build(BuildContext context) {
    final t = widget.topic;
    final asked = _level == null ? const <Map<String, dynamic>>[] : _asked;
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(title: Text(trf('실전연습 · {0}', [UiLang.tr(t['title'] as String)]))),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator(color: AppColors.beni))
          : ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset(context)), children: [
              _question(t),
              const SizedBox(height: 14),
              if (_level == null) ..._pickLevel() else if (_step < asked.length) ..._ask(asked[_step], asked.length) else ..._result(),
            ]),
    );
  }

  Widget _question(Map<String, dynamic> t) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppColors.cal, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('시험관의 질문', style: TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(t['q']['ru'] as String, style: const TextStyle(color: AppColors.sumi, fontSize: 16.5, fontWeight: FontWeight.w800, height: 1.4))),
            IconButton(
              key: const ValueKey('opi-q-speak'),
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.volume_up, color: AppColors.beni),
              onPressed: () => TtsService.instance.speak(OpiPractice.speakable(t['q']['ru'] as String)),
            ),
          ]),
          Text(t['q']['ko'] as String, style: const TextStyle(color: AppColors.sumiLight, fontSize: 13.5, height: 1.4)),
        ]),
      );

  List<Widget> _pickLevel() => [
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 4, 4, 10),
          child: Text('어떤 답안으로 연습할까요?', style: TextStyle(color: AppColors.sumi, fontSize: 15, fontWeight: FontWeight.w800)),
        ),
        _choice('opi-level-basic', _levelName('basic'), tr('짧고 쉬운 문장으로 빠짐없이 답하기'), () => setState(() => _level = 'basic')),
        _choice('opi-level-upgraded', _levelName('upgraded'), tr('이유와 연결하는 말을 넣어 길게 답하기'), () => setState(() => _level = 'upgraded')),
        _choice('opi-level-advanced', _levelName('advanced'), tr('의견·비교·가정까지 넣어 짜임새 있게 답하기'), () => setState(() => _level = 'advanced')),
      ];

  List<Widget> _ask(Map<String, dynamic> s, int total) {
    final opts = (s['options'] as List?)?.cast<Map<String, dynamic>>();
    final hint = s['hint'] as String?;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
        child: Text(trf('질문 {0}/{1}', [_step + 1, total]), style: const TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w700)),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
        child: Text(s['ask'] as String, style: const TextStyle(color: AppColors.sumi, fontSize: 16, fontWeight: FontWeight.w800)),
      ),
      if (opts != null)
        for (final o in opts)
          _choice('opi-opt-${s['id']}-${o['ko']}', UiLang.tr(o['ko'] as String),
              OpiPractice.fillRu(o['ru'] as String, const {}, const {}, female: _female, cap: false), () => _answer(s['id'] as String, o['ko'] as String))
      else ...[
        TextField(
          key: const ValueKey('opi-text'),
          controller: _text,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (v) => v.trim().isEmpty ? null : _answer(s['id'] as String, v.trim()),
          decoration: InputDecoration(
            hintText: hint == null ? null : UiLang.tr(hint),
            filled: true,
            fillColor: AppColors.cal,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.line)),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 48,
          child: FilledButton(
            key: const ValueKey('opi-text-ok'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.beni),
            onPressed: () => _text.text.trim().isEmpty ? null : _answer(s['id'] as String, _text.text.trim()),
            child: const Text('다음'),
          ),
        ),
      ],
      if (_step > 0)
        TextButton(onPressed: () => setState(() => _step--), child: const Text('앞 질문으로'))
      else
        TextButton(onPressed: () => setState(() => _level = null), child: const Text('단계 다시 고르기')),
    ];
  }

  List<Widget> _result() {
    final lines = _script;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Text(trf('내 답안 · {0}', [_levelName(_level!)]), style: const TextStyle(color: AppColors.sumi, fontSize: 15, fontWeight: FontWeight.w800)),
      ),
      for (var i = 0; i < lines.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: AppColors.cal,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.line)),
            child: InkWell(
              key: ValueKey('opi-line-$i'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => TtsService.instance.speak(OpiPractice.speakable(lines[i].$1)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(lines[i].$1, style: const TextStyle(color: AppColors.sumi, fontSize: 16, fontWeight: FontWeight.w800, height: 1.4)),
                      const SizedBox(height: 3),
                      Text(lines[i].$2, style: const TextStyle(color: AppColors.sumiLight, fontSize: 13.5, height: 1.45)),
                    ]),
                  ),
                  const Padding(padding: EdgeInsets.only(left: 6, top: 2), child: Icon(Icons.volume_up, size: 18, color: AppColors.muted)),
                ]),
              ),
            ),
          ),
        ),
      const SizedBox(height: 6),
      SizedBox(
        height: 50,
        child: FilledButton.icon(
          key: const ValueKey('opi-memorize'),
          style: FilledButton.styleFrom(backgroundColor: AppColors.beni),
          icon: const Icon(Icons.style, size: 18),
          label: Text(trf('이 답안 외우기 · {0}문장', [lines.length])),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OpiMemorizeScreen(title: widget.topic['title'] as String, lines: lines))),
        ),
      ),
      const SizedBox(height: 8),
      OutlinedButton(key: const ValueKey('opi-restart'), onPressed: _restart, child: const Text('처음부터 다시 만들기')),
    ];
  }

  Widget _choice(String key, String title, String sub, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: AppColors.cal,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.line)),
          child: ListTile(
            key: ValueKey(key),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: Text(title, style: const TextStyle(color: AppColors.sumi, fontSize: 15, fontWeight: FontWeight.w800)),
            subtitle: Text(sub, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
            trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
            onTap: onTap,
          ),
        ),
      );
}

/// 답안 외우기 — 뜻을 보고 러시아어로 말해 본 뒤 눌러서 확인한다(한 장씩).
class OpiMemorizeScreen extends StatefulWidget {
  final String title;
  final List<(String, String)> lines; // (러시아어, 뜻)
  final bool words; // 주제별 낱말 플래시카드면 참 — 제목만 다르다
  const OpiMemorizeScreen({super.key, required this.title, required this.lines, this.words = false});
  @override
  State<OpiMemorizeScreen> createState() => _OpiMemorizeScreenState();
}

class _OpiMemorizeScreenState extends State<OpiMemorizeScreen> {
  int _i = 0;
  bool _shown = false;

  @override
  void dispose() {
    TtsService.instance.stop();
    super.dispose();
  }

  void _go(int d) => setState(() {
        _i = (_i + d).clamp(0, widget.lines.length - 1);
        _shown = false;
      });

  @override
  Widget build(BuildContext context) {
    final (ru, ko) = widget.lines[_i];
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(title: Text(trf(widget.words ? '{0} 낱말 외우기' : '{0} 답안 외우기', [UiLang.tr(widget.title)]))),
      body: Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset(context)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${_i + 1} / ${widget.lines.length}', textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Expanded(
            child: InkWell(
              key: const ValueKey('opi-card'),
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                setState(() => _shown = true);
                TtsService.instance.speak(widget.words ? OpiWords.speakable(ru) : OpiPractice.speakable(ru));
              },
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: AppColors.cal, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.line)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(widget.words ? UiLang.trWord(ko) : ko, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.sumiLight, fontSize: 16, height: 1.5)),
                  const SizedBox(height: 18),
                  _shown
                      ? Text(ru, key: const ValueKey('opi-card-ru'), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.sumi, fontSize: 20, fontWeight: FontWeight.w800, height: 1.45))
                      : const Text('러시아어로 말해 본 뒤 눌러서 확인해요', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 13)),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: _i == 0 ? null : () => _go(-1), child: const Text('이전'))),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                key: const ValueKey('opi-card-next'),
                style: FilledButton.styleFrom(backgroundColor: AppColors.beni),
                onPressed: _i == widget.lines.length - 1 ? () => Navigator.pop(context) : () => _go(1),
                child: Text(_i == widget.lines.length - 1 ? tr('끝') : tr('다음')),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// 주제 하나의 낱말 — 낱말·뜻·답안 속 예문 조각. 누르면 발음, 아래 버튼으로 플래시카드(뜻 보고 러시아어로 말해 보기).
class OpiWordsScreen extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> words;
  const OpiWordsScreen({super.key, required this.title, required this.words});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.washi,
        appBar: AppBar(title: Text(trf('{0} · 주제별 낱말', [UiLang.tr(title)]))),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
          for (var i = 0; i < words.length; i++) _row(i, words[i]),
        ]),
        bottomNavigationBar: Padding(
          padding: EdgeInsets.fromLTRB(16, 6, 16, 12 + bottomInset(context)),
          child: SizedBox(
            height: 50,
            child: FilledButton.icon(
              key: const ValueKey('opi-words-flash'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.beni),
              icon: const Icon(Icons.style, size: 18),
              label: Text(trf('플래시카드 · {0}낱말', [words.length])),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => OpiMemorizeScreen(title: title, words: true, lines: [for (final w in words) (w['ru'] as String, w['ko'] as String)]),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _row(int i, Map<String, dynamic> w) {
    final ex = w['ex'] as Map?;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.cal,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.line)),
        child: InkWell(
          key: ValueKey('opi-word-$i'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => TtsService.instance.speak(OpiWords.speakable(w['ru'] as String)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(w['ru'] as String, style: const TextStyle(color: AppColors.sumi, fontSize: 17, fontWeight: FontWeight.w800, height: 1.35)),
                  const SizedBox(height: 2),
                  Text(UiLang.trWord(w['ko'] as String), style: const TextStyle(color: AppColors.sumiLight, fontSize: 13.5, height: 1.4)),
                  if (ex != null) ...[
                    const SizedBox(height: 6),
                    Text(ex['ru'] as String, style: const TextStyle(color: AppColors.sumi, fontSize: 13.5, fontStyle: FontStyle.italic, height: 1.4)),
                    Text(ex['ko'] as String, style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.4)),
                  ],
                ]),
              ),
              const Padding(padding: EdgeInsets.only(left: 6, top: 2), child: Icon(Icons.volume_up, size: 18, color: AppColors.muted)),
            ]),
          ),
        ),
      ),
    );
  }
}
