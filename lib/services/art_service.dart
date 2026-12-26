import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import '../core/prefs.dart';
import 'learner_prefs.dart';

/// 단어 그림(talkverse.uk 공용 그림 저장소) — 2026-11-03.
///
/// talkverse.uk 세션이 Cloudflare 에 올린 공개 API(인증 없음) — 일본어앱에서 옮김(2026-11-02). 러시아어 세트는 아직 0장:
/// - 목록 `GET https://auth.talkverse.uk/art/ru/manifest?level=R1` (level 생략 = 전체)
///   → `{lang, level, count, base, items:[{id, rank, level, word, reading, ko, en, pos, key_1024, key_512}]}`
/// - 그림 = `base + key` (512·1024 webp, 1년 캐시). 
/// 매니페스트는 Prefs 에 하루 캐시하고, 없으면 그림 없이 카드가 그대로 나온다(실패해도 화면은 멀쩡해야 한다).
class ArtService {
  ArtService._();
  static final ArtService instance = ArtService._();

  static const manifestUrl = 'https://auth.talkverse.uk/art/ru/manifest';
  static const _prefKey = 'art_manifest_ru_v1';
  static const _prefAt = 'art_manifest_ru_at';
  static const _ttl = Duration(hours: 24);

  String _base = '';
  final Map<String, String> _byWord = {}; // word → key_512
  Future<void>? _loading;
  bool get isLoaded => _byWord.isNotEmpty;

  /// 단어(표제어)로 512px 그림 주소. 낱말이 정확히 맞을 때만 — 없으면 null.
  /// 순위로는 찾지 않는다: 그림 목록의 순위와 앱 낱말표의 순위가 달라 남의 그림이 붙었다(12-26, казаться → глаз).
  Future<String?> urlFor(String word) async {
    await _ensure();
    final key = _byWord[word];
    if (key == null || _base.isEmpty) return null;
    return _base.endsWith('/') ? '$_base$key' : '$_base/$key';
  }

  /// 문장 안에 들어 있는 그림 단어 중 가장 긴 것의 그림. 핵심 단어에 그림이 없을 때의 보조.
  Future<MapEntry<String, String>?> urlInText(String text) async {
    await _ensure();
    if (_base.isEmpty || text.isEmpty) return null;
    String? best;
    // 키릴 문자 — 강세 부호를 떼고 낱말 단위로(짧은 단어가 긴 단어 속에 걸리지 않게)
    final words = text.replaceAll('\u0301', '').toLowerCase().split(RegExp(r"[^a-zа-яё0-9'-]+")).toSet();
    for (final w in _byWord.keys) {
      if (w.length < 2 || !words.contains(w.toLowerCase())) continue;
      if (best == null || w.length > best.length) best = w;
    }
    if (best == null) return null;
    final key = _byWord[best]!;
    return MapEntry(best, _base.endsWith('/') ? '$_base$key' : '$_base/$key');
  }

  /// 로드 없이 즉시 조회(이미 받아 둔 경우만).
  String? urlForSync(String word) {
    final key = _byWord[word];
    if (key == null || _base.isEmpty) return null;
    return _base.endsWith('/') ? '$_base$key' : '$_base/$key';
  }

  Future<void> _ensure() => _loading ??= _load();

  Future<void> _load() async {
    final prefs = await Prefs.getInstance();
    final at = prefs.getInt(_prefAt) ?? 0;
    final cached = prefs.getString(_prefKey);
    final fresh = DateTime.now().millisecondsSinceEpoch - at < _ttl.inMilliseconds;
    if (cached != null && fresh && _apply(cached)) return;
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
      final req = await client.getUrl(Uri.parse(manifestUrl));
      final res = await req.close().timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        if (_apply(body)) {
          await prefs.setString(_prefKey, body);
          await prefs.setInt(_prefAt, DateTime.now().millisecondsSinceEpoch);
          client.close();
          return;
        }
      }
      client.close();
    } catch (e) {
      debugPrint('ArtService: manifest 실패 $e');
    }
    if (cached != null) _apply(cached); // 오래된 캐시라도 쓴다
  }

  /// 시험용 — 그림 목록을 바로 넣는다.
  @visibleForTesting
  void setForTest(String body) {
    _apply(body);
    _loading = Future.value();
  }

  bool _apply(String body) {
    try {
      final j = json.decode(body) as Map<String, dynamic>;
      final base = j['base'] as String? ?? '';
      final items = j['items'] as List<dynamic>? ?? const [];
      if (base.isEmpty || items.isEmpty) return false;
      _base = base;
      _byWord.clear();
      for (final it in items) {
        final m = it as Map<String, dynamic>;
        final key = m['key_512'] as String? ?? m['key_1024'] as String?;
        if (key == null) continue;
        final w = m['word'] as String?;
        if (w != null && w.isNotEmpty) _byWord[w] = key;
      }
      return _byWord.isNotEmpty;
    } catch (e) {
      debugPrint('ArtService: manifest 파싱 실패 $e');
      return false;
    }
  }
  /// 회화 장면 컷(일본어앱과 같은 공용 저장소, 2026-11-18): `GET …/art/ru/scene/manifest?episode=<편id>` → items[{episode,cut,key_1168,key_584,w,h}], 그림 = base+key.
  /// 다른 편의 장면 컷을 임시로 빌려 올렸으면 그 편 파일에 `"scene_temp": {"m": "<빌려 온 편id>", "f": "<…_f>"}` 로 적어 둔다
  /// (베트남어앱 2026-12-02 규칙). 앱은 이 칸을 읽지 않고 서버 목록의 컷을 그대로 쓴다 — 제 컷을 만들어 올리면 칸만 지운다.
  static const sceneManifestUrl = 'https://auth.talkverse.uk/art/ru/scene/manifest';
  final Map<String, Map<int, String>> _scene = {}; // 편id → {컷번호 → URL}
  final Map<String, Future<void>> _sceneLoading = {};

  /// 대사 [turnNum](1부터)에 보일 컷 번호 — 대사 [total] 줄을 컷 [cuts] 장으로 고르게 나눈다(모든 앱 같은 규칙, 2026-12-26).
  /// 두 줄에 한 컷씩 넘기면 9줄이 넘는 편은 그림이 대사보다 앞서간다. 8줄·4컷은 두 줄에 한 컷 그대로.
  static int cutNo(int turnNum, int total, int cuts) => ((turnNum - 1) * cuts ~/ total + 1).clamp(1, cuts);

  /// 받아 둔 컷에서 대사 [turnNum] 의 컷을 고른다. 빠진 번호는 가장 가까운 컷, 하나도 없으면 null.
  @visibleForTesting
  static String? pickCut(Map<int, String> cuts, int turnNum, int total) {
    if (cuts.isEmpty) return null;
    final n = cutNo(turnNum, total, cuts.keys.reduce((a, b) => a > b ? a : b));
    return cuts[n] ?? cuts[cuts.keys.reduce((a, b) => (a - n).abs() <= (b - n).abs() ? a : b)];
  }

  /// 편의 장면 컷 URL([total] = 그 편의 대사 줄 수). 없으면 null. 편당 한 번만 받아 둔다(실패해도 조용히 null).
  Future<String?> sceneCut(String episodeId, int turnNum, {required int total, bool large = false}) async {
    // 학습자가 여자로 설정돼 있으면 여자판 컷(편id + '_f', 2026-11-03)을 먼저(컷 수도 여자판으로 센다) — 없으면 기본 컷
    if (LearnerPrefs.gender.value == 'female') {
      final f = pickCut(await _sceneCuts('${episodeId}_f', large: large), turnNum, total);
      if (f != null) return f;
    }
    return pickCut(await _sceneCuts(episodeId, large: large), turnNum, total);
  }

  Future<Map<int, String>> _sceneCuts(String episodeId, {bool large = false}) async {
    final key = '$episodeId${large ? ':L' : ''}';
    if (_scene.containsKey(key)) return _scene[key]!;
    await (_sceneLoading[key] ??= () async {
      final out = <int, String>{};
      try {
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
        final req = await client.getUrl(Uri.parse('$sceneManifestUrl?episode=${Uri.encodeQueryComponent(episodeId)}'));
        req.headers.set(HttpHeaders.userAgentHeader, 'talkverse-ru/0.1');
        final res = await req.close().timeout(const Duration(seconds: 12));
        if (res.statusCode == 200) {
          final j = json.decode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
          final base = (j['base'] as String? ?? '').replaceAll(RegExp(r'/$'), '');
          for (final it in (j['items'] as List? ?? const [])) {
            final m = it as Map<String, dynamic>;
            final k = (large ? m['key_1168'] : m['key_584']) as String? ?? m['key_1168'] as String?;
            final cut = m['cut'];
            if (k != null && cut is int && base.isNotEmpty) out[cut] = '$base/$k';
          }
        }
        client.close();
      } catch (e) {
        debugPrint('ArtService: scene manifest 실패 $episodeId $e');
      }
      _scene[key] = out;
    }());
    return _scene[key] ?? const {};
  }

}
