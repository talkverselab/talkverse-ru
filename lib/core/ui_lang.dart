import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../services/script_sync.dart';
import 'embed_env.dart';
import 'prefs.dart';

/// 화면 언어(설명 언어) — 출시 국가에서 쓰는 말 가운데 고른다(사용자 지시 2026-12-03, 베트남어앱과 같은 방식).
/// 처음 켤 때 고르고 프로필에서 바꾼다. 원문은 한국어이고, 번역 묶음 `assets/data/i18n/<코드>.json` 이
/// 「한국어 문장 → 그 언어 문장」 표다. 묶음은 서버 원고(ScriptSync)로도 받아 빌드 없이 고칠 수 있다.
/// 묶음에 없는 문장은 한국어 그대로 나온다. `tr()`·`trf()`(l10n.dart)와 [Text](tr_text.dart)가 이것을 쓴다.
class UiLang {
  UiLang._();

  /// (코드, 그 언어로 쓴 이름, 한국어 이름)
  static const langs = <(String, String, String)>[
    ('ko', '한국어', '한국어'),
    ('en', 'English', '영어'),
    ('ja', '日本語', '일본어'),
    ('zh-Hant', '繁體中文', '중국어 번체'),
    ('th', 'ไทย', '태국어'),
    ('vi', 'Tiếng Việt', '베트남어'),
    ('id', 'Bahasa Indonesia', '인도네시아어'),
    ('ms', 'Bahasa Melayu', '말레이어'),
    ('fil', 'Filipino', '필리핀어'),
    ('my', 'မြန်မာ', '미얀마어'),
    ('km', 'ខ្មែរ', '크메르어'),
    ('lo', 'ລາວ', '라오어'),
    ('hi', 'हिन्दी', '힌디어'),
    ('uz', 'Oʻzbekcha', '우즈베크어'),
    ('kk', 'Қазақша', '카자흐어'),
    ('mn', 'Монгол', '몽골어'),
    ('es', 'Español', '스페인어'),
    ('pt', 'Português', '포르투갈어'),
    ('de', 'Deutsch', '독일어'),
    ('fr', 'Français', '프랑스어'),
    ('it', 'Italiano', '이탈리아어'),
    ('nl', 'Nederlands', '네덜란드어'),
  ];

  static String code = 'ko';
  static bool chosen = false;

  /// 바뀌면 앱 전체를 다시 그린다(embed.dart 가 듣는다).
  static final ValueNotifier<String> notifier = ValueNotifier<String>('ko');

  /// 뜻풀이 묶음을 새로 받아 얹을 때마다 오른다 — 떠 있는 홈이 듣고 다시 그린다(새 설치에서 편 제목이 한국어로 남던 것).
  static final ValueNotifier<int> contentRev = ValueNotifier<int>(0);

  static const _key = 'ui_lang';
  static const _oldKey = 'app_lang'; // 옛 표시 언어(한국어/English/日本語/中文 순환, 2026-12-03 이전)
  static Map<String, String> _s = const {};
  static Map<String, String> _c = const {}; // 낱말 전용 뜻(화면 문구와 글자가 같은 낱말)
  static Map<String, String> _f = const {}; // 틀 원문 → 번역 틀 (trf 용)
  static List<(RegExp, String)> _t = const [];
  static final Map<String, String> _memo = {};
  static final _hangul = RegExp('[가-힣]');

  static String nameOf(String c) => langs.firstWhere((l) => l.$1 == c, orElse: () => langs.first).$2;

  static Future<void> init() async {
    final p = await Prefs.getInstance();
    var c = p.getString(_key);
    if (c == null) {
      // 옛 설정을 옮긴다 — 직접 고른 적이 있으면 그 언어로, 다시 묻지 않는다
      final old = p.getString(_oldKey);
      if (old != null) {
        c = old == 'zh' ? 'zh-Hant' : old;
        await p.setString(_key, c);
        await p.remove(_oldKey);
      }
    }
    chosen = c != null;
    // 아직 안 골랐으면 기기 언어로 짐작해 둔다 — 첫 실행의 내려받기 화면이 언어 고르기보다 먼저 나온다(12-25, vi 본보기).
    // chosen 은 false 그대로라 고르기 화면은 나온다.
    final use = c ?? guess();
    if (langs.any((l) => l.$1 == use)) {
      code = use;
      await _load();
    }
    notifier.value = code;
  }

  /// 기기 언어에서 짐작한 첫 제안.
  static String guess([Locale? device]) {
    final l = device ?? PlatformDispatcher.instance.locale;
    if (l.languageCode == 'zh') return 'zh-Hant';
    if (l.languageCode == 'tl') return 'fil';
    return langs.any((x) => x.$1 == l.languageCode) ? l.languageCode : 'en';
  }

  static Future<void> set(String c) async {
    code = c;
    chosen = true;
    final p = await Prefs.getInstance();
    await p.setString(_key, c);
    await _load();
    notifier.value = c;
  }

  /// 시험용 — 묶음을 바로 넣는다.
  @visibleForTesting
  static void debugUse(String c, Map<String, dynamic> bundle) {
    code = c;
    _apply([json.encode(bundle)]);
  }

  /// 서버 원고를 새로 받은 뒤 화면 문구 묶음을 다시 읽는다.
  static Future<void> reload() => _load(fetch: false);

  static int _seq = 0, _applied = 0;

  static Future<void> _load({bool fetch = true}) async {
    final want = code, seq = ++_seq;
    if (code == 'ko') return _apply(const []);
    // 다 읽을 때까지 지금 묶음을 그대로 둔다 — 미리 비우면 떠 있는 화면이 잠깐 한국어로 보인다(12-25).
    // 화면 문구 묶음(앱 안 + 서버 원고) → 학습 자료 뜻풀이 묶음(기기에 받아 둔 것, 고른 언어 것만)
    final texts = <String>[];
    try {
      texts.add(await ScriptSync.instance.load('i18n/$code.json'));
    } catch (_) {}
    // 고른 언어의 뜻풀이 묶음이 아직 없으면 영어 뜻풀이라도 — 그 위에 고른 언어 것을 얹는다(베트남어앱과 같게)
    for (final c in contentOrder(code)) {
      try {
        final f = await _contentFile(c);
        if (f.existsSync()) texts.add(await f.readAsString());
      } catch (_) {}
    }
    // 읽는 사이에 언어를 바꿨거나 더 나중에 읽은 것이 이미 들어갔으면 버린다
    if (code != want || seq < _applied) return;
    _applied = seq;
    _apply(texts);
    if (fetch) {
      for (final c in contentOrder(code)) {
        _fetchContent(c).ignore();
      }
    }
  }

  /// 뜻풀이 묶음을 읽는 차례 — 영어(대신 쓰는 것) 먼저, 고른 언어가 그 위에. 한국어는 묶음이 없다.
  @visibleForTesting
  static List<String> contentOrder(String c) => c == 'ko' ? const [] : {'en', c}.toList();

  /// 시험용 — 여러 묶음을 읽는 차례대로 얹는다(뒤의 것이 이긴다).
  @visibleForTesting
  static void debugUseLayers(String c, List<Map<String, dynamic>> bundles) {
    code = c;
    _apply([for (final b in bundles) json.encode(b)]);
  }

  static void _apply(List<String> texts) {
    _memo.clear();
    final s = <String, String>{};
    final f = <String, String>{};
    final c = <String, String>{};
    final groups = <List<(RegExp, String)>>[];
    for (final text in texts) {
      final t = <(RegExp, String)>[];
      groups.add(t);
      try {
        final j = json.decode(text) as Map<String, dynamic>;
        (j['s'] as Map<String, dynamic>? ?? const {}).forEach((k, v) {
          if (v is String && v.isNotEmpty) s[k] = v;
        });
        final jc = j['c'] as Map<String, dynamic>? ?? const {};
        if (jc.isNotEmpty) c.clear(); // 낱말 전용 뜻은 마지막 묶음(고른 언어) 것만 — 영어가 섞이지 않게
        jc.forEach((k, v) {
          if (v is String && v.isNotEmpty) c[k] = v;
        });
        for (final e in (j['t'] as List? ?? const [])) {
          final ko = e[0] as String, tr = e[1] as String;
          if (tr.isEmpty) continue;
          f[ko] = tr;
          // 「{0}편 남음」 → ^(.+?)편 남음$
          final parts = ko.split(RegExp(r'\{\d+\}'));
          final order = RegExp(r'\{(\d+)\}').allMatches(ko).map((m) => m[1]!).toList();
          final re = RegExp('^${parts.map(RegExp.escape).join('(.+?)')}\$', dotAll: true);
          var out = tr;
          for (var i = 0; i < order.length; i++) {
            out = out.replaceAll('{${order[i]}}', '\u0001$i\u0002');
          }
          t.add((re, out));
        }
      } catch (_) {/* 묶음이 없으면 한국어 그대로 */}
    }
    _s = s;
    _f = f;
    _c = c;
    // 틀은 먼저 맞는 것을 쓴다 — 화면 문구, 고른 언어 뜻풀이, 영어 뜻풀이(대신 쓰는 것) 차례
    _t = [if (groups.isNotEmpty) ...groups.first, for (final g in groups.skip(1).toList().reversed) ...g];
  }

  /// 학습 자료 뜻풀이 묶음 — 언어마다 크므로 고른 언어 것만, 서버 자리
  /// `script/ru/i18n_content/<코드>.json` 에서 받는다(아직 없으면 영어 묶음 `en.json` 을 대신 쓴다). 서버 파일이 바뀌면(ETag) 다시 받아 다음 화면부터 쓴다.
  static Future<File> _contentFile(String c) async => File('${await dataDir()}/i18n_content_$c.json');

  static Future<void> _fetchContent(String c) async {
    try {
      final p = await Prefs.getInstance();
      final tagKey = 'i18n_content_etag_$c';
      final f = await _contentFile(c);
      final r = await http.get(
        Uri.parse('${ScriptSync.root}/i18n_content/$c.json'),
        headers: {if (f.existsSync() && p.getString(tagKey) != null) 'If-None-Match': p.getString(tagKey)!},
      ).timeout(const Duration(seconds: 40));
      if (r.statusCode != 200) return;
      json.decode(utf8.decode(r.bodyBytes)); // 깨진 것은 쓰지 않는다
      await f.writeAsBytes(r.bodyBytes, flush: true);
      final tag = r.headers['etag'];
      if (tag != null) await p.setString(tagKey, tag);
      if (contentOrder(code).contains(c)) {
        await _load(fetch: false);
        contentRev.value++;
      }
    } catch (_) {/* 없거나 끊기면 다음에 */}
  }

  /// 낱말 뜻 — 화면 문구와 글자가 같은 낱말(「끝」= 낱말로는 end, 단추로는 Done)은 낱말 전용 번역(묶음 `c`)을 먼저 쓴다.
  static String trWord(String ko) => code == 'ko' ? ko : (_c[ko] ?? tr(ko));

  /// 한국어 문장을 고른 화면 언어로. 표에 없으면 그대로.
  static String tr(String ko) {
    if (code == 'ko' || ko.isEmpty || !_hangul.hasMatch(ko)) return ko;
    final hit = _s[ko];
    if (hit != null) return hit;
    final m = _memo[ko];
    if (m != null) return m;
    var out = ko;
    final trimmed = ko.trim();
    final h2 = trimmed.length != ko.length ? _s[trimmed] : null;
    if (h2 != null) {
      out = ko.replaceFirst(trimmed, h2);
    } else {
      for (final (re, tpl) in _t) {
        final mm = re.firstMatch(ko);
        if (mm == null) continue;
        out = tpl.replaceAllMapped(RegExp('\u0001(\\d+)\u0002'), (x) => tr(mm.group(int.parse(x[1]!) + 1) ?? ''));
        break;
      }
    }
    if (_memo.length > 4000) _memo.clear();
    return _memo[ko] = out;
  }

  /// 틀(`{0}`·`{1}`… 자리표) 그대로의 번역 — 없으면 원문 틀.
  static String template(String ko) {
    if (code == 'ko') return ko;
    return _f[ko] ?? _s[ko] ?? ko;
  }
}

extension UiLangString on String {
  /// 화면 언어로 옮긴 문장.
  String get tr => UiLang.tr(this);
}
