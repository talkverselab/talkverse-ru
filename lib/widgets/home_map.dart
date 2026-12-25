import 'dart:convert';

import 'package:flutter/material.dart' hide Text;
import '../core/tr_text.dart';

import '../core/embed_env.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../services/script_sync.dart';

/// 동네 지도의 장소 하나 — `assets/data/map_places.json`(tools/build_l0_situations.py, 서버 원고로도 받음).
/// 베트남어앱 home_map 과 같은 꼴(id·name·topic·emoji·x·y·episodes). x·y = 지도 위 자리(0~1).
class MapPlace {
  final String id, name, topic, emoji;
  final double x, y;
  final List<String> episodes;
  const MapPlace({required this.id, required this.name, required this.topic, required this.emoji, required this.x, required this.y, this.episodes = const []});

  factory MapPlace.fromJson(Map<String, dynamic> j) => MapPlace(
        id: j['id'] as String,
        name: j['name'] as String,
        topic: j['topic'] as String? ?? '',
        emoji: j['emoji'] as String,
        // 그림 지도 자리(ix·iy, 모든 언어 공통 배치)가 있으면 그것, 없으면 옛 코드 지도 자리
        x: ((j['ix'] ?? j['x']) as num).toDouble(),
        y: ((j['iy'] ?? j['y']) as num).toDouble(),
        episodes: ((j['episodes'] as List?) ?? const []).cast<String>(),
      );

  static List<MapPlace> parse(String raw) =>
      [for (final p in (json.decode(raw) as Map<String, dynamic>)['places'] as List) MapPlace.fromJson(p as Map<String, dynamic>)];

  static Future<List<MapPlace>>? _cache;
  static int _rev = -1;

  /// 서버 원고에 새 판이 있으면 그것(새 빌드 없이 장소를 바꿈).
  static Future<List<MapPlace>> load() async {
    await ScriptSync.instance.init();
    if (_cache == null || _rev != ScriptSync.instance.shownRev) {
      _rev = ScriptSync.instance.shownRev;
      _cache = ScriptSync.instance.load('map_places.json').then(parse);
    }
    return _cache!;
  }
}

/// 지도 장소 이름(map_places.json 의 name) — 화면 문구 묶음에 장소 이름표로 넣으려고 여기 적는다(extract_ui 가 뽑음).
/// 낱말 뜻풀이(「company, firm」)가 아니라 지도 이름표 번역이 쓰이게 한다(외부 리뷰 12-13). map_places.json 이름을 바꾸면 같이 바꿀 것.
const kMapPlaceNames = ['아파트', '가게', '카페', '회사', '어학원', '지하철역', '식당', '병원', '공원', '버스 정류장'];

const double _mapAspect = 3 / 2;

/// 동네 지도 — 그린 동네(길·블록·강) 위에 장소 핀을 얹는다. 핀 위 숫자 = 그 장소에서 끝낸 묶음 수.
class PlaceMap extends StatelessWidget {
  final List<MapPlace> places;
  final Map<String, int> done;
  final Map<String, int> total; // 장소별 묶음 수 — 핀에 「끝낸/전체」
  final void Function(MapPlace) onTap;
  const PlaceMap({super.key, required this.places, required this.done, this.total = const {}, required this.onTap});

  /// 이보다 좁으면(폰 세로) 지도를 이 폭으로 그리고 옆으로 민다 — 핀 44pt·이름표가 서로 가리지 않게(de 본보기, 외부 리뷰 12-13).
  static const _minW = 520.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (c.maxWidth >= _minW) return _map(context);
        return Stack(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: SizedBox(width: _minW, child: _map(context))),
          ),
          // 옆으로 밀면 나머지 장소가 보인다는 표시(글자 없이)
          Positioned(
            right: 6,
            top: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), shape: BoxShape.circle),
                  child: const Icon(Icons.chevron_right_rounded, color: AppColors.tinta, size: 22),
                ),
              ),
            ),
          ),
        ]);
      });

  Widget _map(BuildContext context) => AspectRatio(
        aspectRatio: _mapAspect,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.line),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, 3))],
          ),
          child: LayoutBuilder(builder: (context, c) {
            // 핀은 44pt 이상(외부 리뷰 12-13 — 작은 핀·가려진 이름표), 이름표 폭은 핀 간격 안으로
            final pin = (c.maxWidth / 10).clamp(44.0, 60.0);
            final label = (c.maxWidth * 0.19).clamp(pin, 140.0);
            return Stack(clipBehavior: Clip.none, children: [
              // 그림 지도(서버의 러시아 동네 그림, L0_MAP_GUIDE 12-13). 못 읽으면 코드로 그린 동네.
              Positioned.fill(
                child: Image.asset(assetPath('assets/images/map/l0_town.jpg'), fit: BoxFit.cover, errorBuilder: (_, _, _) => const CustomPaint(painter: _TownPainter())),
              ),
              for (final p in places)
                Positioned(
                  left: (p.x * c.maxWidth - label / 2).clamp(0.0, c.maxWidth - label),
                  top: (p.y * c.maxHeight - pin * 0.9).clamp(0.0, c.maxHeight - pin - 18),
                  width: label,
                  child: _Pin(place: p, size: pin, done: done[p.id] ?? 0, total: total[p.id] ?? 0, onTap: () => onTap(p)),
                ),
            ]);
          }),
        ),
      );
}

/// 그림 없이 그린 동네 — 눈 덮인 블록·큰길·강·나무.
class _TownPainter extends CustomPainter {
  const _TownPainter();

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFEFF4F8));
    // 강(오른쪽 아래로 굽이)
    final river = Path()
      ..moveTo(s.width * 0.52, s.height)
      ..cubicTo(s.width * 0.58, s.height * 0.86, s.width * 0.82, s.height * 0.92, s.width, s.height * 0.80)
      ..lineTo(s.width, s.height)
      ..close();
    canvas.drawPath(river, Paint()..color = const Color(0xFFCFE3F3));
    // 블록
    final block = Paint()..color = const Color(0xFFE2E8EF);
    final rr = s.shortestSide * 0.04;
    for (final r in const [
      Rect.fromLTWH(0.03, 0.05, 0.26, 0.36),
      Rect.fromLTWH(0.33, 0.05, 0.22, 0.30),
      Rect.fromLTWH(0.59, 0.05, 0.38, 0.30),
      Rect.fromLTWH(0.33, 0.46, 0.24, 0.30),
      Rect.fromLTWH(0.61, 0.40, 0.36, 0.26),
    ]) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(r.left * s.width, r.top * s.height, r.width * s.width, r.height * s.height), Radius.circular(rr)), block);
    }
    // 공원
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0.03 * s.width, 0.50 * s.height, 0.26 * s.width, 0.45 * s.height), Radius.circular(rr)),
        Paint()..color = const Color(0xFFD5EBD9));
    final tree = Paint()..color = const Color(0xFFB4D9BC);
    for (final (x, y) in const [(0.07, 0.58), (0.24, 0.60), (0.08, 0.88), (0.25, 0.88), (0.17, 0.92)]) {
      canvas.drawCircle(Offset(x * s.width, y * s.height), s.shortestSide * 0.035, tree);
    }
    // 큰길
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = s.shortestSide * 0.06
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, s.height * 0.455), Offset(s.width, s.height * 0.37), road);
    canvas.drawLine(Offset(s.width * 0.31, 0), Offset(s.width * 0.31, s.height), road);
    canvas.drawLine(Offset(s.width * 0.585, 0), Offset(s.width * 0.59, s.height * 0.82), road);
    final dash = Paint()
      ..color = const Color(0xFFD3DCE6)
      ..strokeWidth = 1.2;
    for (var x = 0.0; x < s.width; x += 14) {
      final t = x / s.width;
      canvas.drawLine(Offset(x, s.height * (0.455 - 0.085 * t)), Offset(x + 6, s.height * (0.455 - 0.085 * (x + 6) / s.width)), dash);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Pin extends StatelessWidget {
  final MapPlace place;
  final double size;
  final int done, total;
  final VoidCallback onTap;
  const _Pin({required this.place, required this.size, required this.done, this.total = 0, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr(place.name),
        child: GestureDetector(
          key: ValueKey('map-pin-${place.id}'),
          onTap: onTap,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Stack(clipBehavior: Clip.none, children: [
              Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.tinta, width: 2),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 8, offset: const Offset(0, 3))],
                ),
                child: Text(place.emoji, style: TextStyle(fontSize: size * 0.46)),
              ),
              if (total > 0 || done > 0)
                Positioned(
                  right: -8,
                  top: -4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(color: done > 0 ? AppColors.matcha : AppColors.muted, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white, width: 1.5)),
                    child: Text(total > 0 ? '$done/$total' : '$done', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white)),
                  ),
                ),
            ]),
            const SizedBox(height: 3),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(10)),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(tr(place.name), maxLines: 1, softWrap: false, style: TextStyle(fontSize: (size * 0.24).clamp(10.0, 13.0), fontWeight: FontWeight.w800, color: AppColors.tinta)),
              ),
            ),
          ]),
        ),
      );
}
