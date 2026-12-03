import 'dart:convert';

import 'package:flutter/material.dart' hide Text;
import '../core/tr_text.dart';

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
        x: (j['x'] as num).toDouble(),
        y: (j['y'] as num).toDouble(),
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

const double _mapAspect = 3 / 2;

/// 동네 지도 — 그린 동네(길·블록·강) 위에 장소 핀을 얹는다. 핀 위 숫자 = 그 장소에서 끝낸 묶음 수.
class PlaceMap extends StatelessWidget {
  final List<MapPlace> places;
  final Map<String, int> done;
  final void Function(MapPlace) onTap;
  const PlaceMap({super.key, required this.places, required this.done, required this.onTap});

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: _mapAspect,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.line),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, 3))],
          ),
          child: LayoutBuilder(builder: (context, c) {
            final pin = (c.maxWidth / 10).clamp(34.0, 60.0);
            return Stack(children: [
              const Positioned.fill(child: CustomPaint(painter: _TownPainter())),
              for (final p in places)
                Positioned(
                  left: p.x * c.maxWidth - pin / 2,
                  top: p.y * c.maxHeight - pin * 0.75,
                  child: _Pin(place: p, size: pin, done: done[p.id] ?? 0, onTap: () => onTap(p)),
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
  final int done;
  final VoidCallback onTap;
  const _Pin({required this.place, required this.size, required this.done, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: place.name,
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
              if (done > 0)
                Positioned(
                  right: -4,
                  top: -4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: AppColors.matcha, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white, width: 1.5)),
                    child: Text('$done', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white)),
                  ),
                ),
            ]),
            const SizedBox(height: 3),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(10)),
              child: Text(place.name, style: TextStyle(fontSize: (size * 0.24).clamp(10.0, 13.0), fontWeight: FontWeight.w800, color: AppColors.tinta)),
            ),
          ]),
        ),
      );
}
