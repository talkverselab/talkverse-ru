import 'dart:convert';

import 'package:flutter/material.dart' hide Text;
import '../core/tr_text.dart';

import '../core/l10n.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../services/cliff_data.dart';
import '../services/script_sync.dart';

/// 앱 소개 — 이 앱의 뼈대인 절벽구간과 다섯 단계(L0~L4)의 뜻을 설명한다(사용자 12-03 확정 구간, 베트남어 소개 화면과 같은 차례).
/// 글과 숫자는 `assets/data/cliff/levels_ru.json`(tools/cliff_json_ru.py) — 서버 원고로도 받아 새 빌드 없이 고친다.
/// 그래프 = `cliff/curve_ru.json`. 공개 저장소 규칙: 말뭉치 제공처·작품 이름은 적지 않는다.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

const _levelColors = [AppColors.beni, AppColors.kinDeep, AppColors.matcha, AppColors.oliva, AppColors.er];

String _n(int v) => v.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

class _AboutScreenState extends State<AboutScreen> {
  late final Future<Map<String, dynamic>> _doc = CliffData.levels();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr('앱 소개'), style: const TextStyle(color: AppColors.sumi, fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(tr('절벽구간 — 이 앱이 단어를 나누는 기준'), style: const TextStyle(color: AppColors.sumiLight, fontSize: 10, letterSpacing: 2)),
          ],
        ),
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _doc,
        builder: (context, snap) {
          final d = snap.data;
          if (d == null) {
            return snap.hasError
                ? Center(child: Text(tr('소개 글을 불러오지 못했습니다.'), style: const TextStyle(color: AppColors.muted)))
                : const Center(child: CircularProgressIndicator(color: AppColors.beni));
          }
          final levels = (d['levels'] as List).cast<Map<String, dynamic>>();
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context)),
            children: [
              _Lead(d['lead'] as String),
              const SizedBox(height: 20),
              _H(tr('1. 다섯 단계')),
              for (var i = 0; i < levels.length; i++) _LevelCard(levels[i], _levelColors[i % _levelColors.length]),
              const SizedBox(height: 12),
              _H(tr('2. 절벽구간')),
              _CliffChart(levels),
              _CliffTable(levels, d['cap'] as int),
              const SizedBox(height: 18),
              _H(tr('3. 어떻게 나눴나')),
              for (final t in (d['method'] as List)) _P(t as String),
              const SizedBox(height: 18),
              _H(tr('4. 앱에서 쓰는 곳')),
              for (final t in (d['use'] as List)) _P(t as String),
            ],
          );
        },
      ),
    );
  }
}

class _Lead extends StatelessWidget {
  final String text;
  const _Lead(this.text);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: AppColors.washiDeep, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: const TextStyle(color: AppColors.sumi, fontSize: 14, height: 1.6)),
      );
}

class _H extends StatelessWidget {
  final String text;
  const _H(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(color: AppColors.sumi, fontSize: 16, fontWeight: FontWeight.w800)),
      );
}

class _P extends StatelessWidget {
  final String text;
  const _P(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(color: AppColors.sumiLight, fontSize: 13, height: 1.55)),
      );
}

/// 단계 카드: 이름표 · 뜻 · 형식 · 어떤 낱말인가 · 보기.
class _LevelCard extends StatelessWidget {
  final Map<String, dynamic> lv;
  final Color color;
  const _LevelCard(this.lv, this.color);

  @override
  Widget build(BuildContext context) => Container(
        key: ValueKey('about-level-${lv['key']}'),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppColors.washi, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
              child: Text(lv['key'] as String, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(lv['meaning'] as String, style: const TextStyle(color: AppColors.sumi, fontSize: 14.5, fontWeight: FontWeight.w800, height: 1.35)),
            ),
          ]),
          const SizedBox(height: 8),
          Text(lv['form'] as String, style: const TextStyle(color: AppColors.beniDeep, fontSize: 12.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(lv['feature'] as String, style: const TextStyle(color: AppColors.sumiLight, fontSize: 13, height: 1.5)),
          const SizedBox(height: 6),
          Text(lv['examples'] as String, style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.4)),
        ]),
      );
}

/// 구간표: 단계 · 순위 범위 · 낱말 수 · 누적 %, 맨 아래에 학습범위 밖.
class _CliffTable extends StatelessWidget {
  final List<Map<String, dynamic>> levels;
  final int cap;
  const _CliffTable(this.levels, this.cap);

  Widget _row(String key, String range, String count, String cum, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(children: [
          SizedBox(width: 54, child: Text(key, style: TextStyle(color: color ?? AppColors.sumi, fontSize: 12, fontWeight: FontWeight.w800))),
          Expanded(child: Text(range, style: const TextStyle(color: AppColors.sumi, fontSize: 13, fontWeight: FontWeight.w700))),
          SizedBox(width: 64, child: Text(count, textAlign: TextAlign.right, style: const TextStyle(color: AppColors.sumiLight, fontSize: 12))),
          SizedBox(
              width: 84,
              child: Text(cum, textAlign: TextAlign.right, style: const TextStyle(color: AppColors.sumi, fontSize: 12, fontWeight: FontWeight.w700))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('about-cliff-table'),
      decoration: BoxDecoration(border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(8)),
      child: Column(children: [
        for (var i = 0; i < levels.length; i++)
          _row(levels[i]['key'] as String, trf('{0}-{1}위', [_n(levels[i]['from'] as int), _n(levels[i]['to'] as int)]),
              trf('{0}개', [_n(levels[i]['words'] as int)]), trf('누적 {0}', ['${levels[i]['cum']}%']),
              color: _levelColors[i % _levelColors.length]),
        _row(tr('범위 밖'), trf('{0}위~', [_n(cap + 1)]), '', '', color: AppColors.muted),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
          child: Text(trf('누적은 그 단계까지 익히면 대화에서 아는 낱말의 비율입니다. 학습 범위는 {0}개까지이고, 그 뒤 낱말은 「학습범위 밖」으로 남겨 둡니다.', [_n(cap)]),
              style: const TextStyle(color: AppColors.muted, fontSize: 11, height: 1.5)),
        ),
      ]),
    );
  }
}

/// 절벽 그래프: 가로 = 낱말 순위, 세로 = 대화에서 아는 낱말의 비율(누적 %). 단계별 색 띠.
class _CliffChart extends StatelessWidget {
  final List<Map<String, dynamic>> levels;
  const _CliffChart(this.levels);

  static final Future<List<Offset>> _pts = ScriptSync.instance.load('cliff/curve_ru.json').then((s) => [
        for (final p in ((jsonDecode(s) as Map<String, dynamic>)['points'] as List)) Offset(((p as List)[0] as num).toDouble(), (p[1] as num).toDouble()),
      ]);

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Offset>>(
        future: _pts,
        builder: (context, snap) => snap.data == null
            ? const SizedBox.shrink()
            : Container(
                key: const ValueKey('about-cliff-chart'),
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.fromLTRB(8, 12, 12, 8),
                decoration: BoxDecoration(color: AppColors.washi, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(8)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  AspectRatio(aspectRatio: 1.45, child: CustomPaint(painter: _CliffPainter(snap.data!, levels), size: Size.infinite)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 0, 0),
                    child: Text(tr('가로 = 자주 쓰는 순서로 센 낱말 수 · 세로 = 대화에서 아는 낱말의 비율'),
                        style: const TextStyle(color: AppColors.muted, fontSize: 11, height: 1.4)),
                  ),
                ]),
              ),
      );
}

class _CliffPainter extends CustomPainter {
  final List<Offset> pts;
  final List<Map<String, dynamic>> levels;
  _CliffPainter(this.pts, this.levels);

  double get _maxRank => pts.isEmpty ? 1 : pts.last.dx;

  void _text(Canvas c, String s, Offset at, {Color color = AppColors.muted, double size = 10, bool bold = false, bool right = false, bool center = false}) {
    final tp = TextPainter(
        text: TextSpan(text: s, style: TextStyle(color: color, fontSize: size, fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
        textDirection: TextDirection.ltr)
      ..layout();
    tp.paint(c, at - Offset(right ? tp.width : center ? tp.width / 2 : 0, 0));
  }

  @override
  void paint(Canvas c, Size size) {
    const l = 30.0, b = 18.0, t = 14.0;
    final w = size.width - l, h = size.height - b - t, maxR = _maxRank;
    Offset at(double rank, double pct) => Offset(l + rank / maxR * w, t + (1 - pct / 100) * h);
    final grid = Paint()
      ..color = AppColors.line
      ..strokeWidth = 1;
    for (final p in [0, 25, 50, 75, 100]) {
      c.drawLine(at(0, p.toDouble()), at(maxR, p.toDouble()), grid);
      _text(c, '$p%', at(0, p.toDouble()) + const Offset(-4, -6), right: true);
    }
    for (var r = 500; r <= maxR; r += 500) {
      _text(c, _n(r), at(r.toDouble(), 0) + const Offset(0, 4), center: true);
    }
    // 단계별 색 띠와 곡선, 학습 범위 밖은 회색
    var from = 0.0;
    for (var i = 0; i <= levels.length; i++) {
      final to = i < levels.length ? (levels[i]['to'] as int).toDouble() : maxR;
      final col = i < levels.length ? _levelColors[i % _levelColors.length] : AppColors.muted;
      final seg = [for (final p in pts) if (p.dx >= from && p.dx <= to) p];
      from = to;
      if (seg.isEmpty) continue;
      final area = Path()..moveTo(at(seg.first.dx, 0).dx, at(0, 0).dy);
      for (final p in seg) {
        area.lineTo(at(p.dx, p.dy).dx, at(p.dx, p.dy).dy);
      }
      area
        ..lineTo(at(seg.last.dx, 0).dx, at(0, 0).dy)
        ..close();
      c.drawPath(area, Paint()..color = col.withValues(alpha: 0.16));
      final line = Path()..moveTo(at(seg.first.dx, seg.first.dy).dx, at(seg.first.dx, seg.first.dy).dy);
      for (final p in seg.skip(1)) {
        line.lineTo(at(p.dx, p.dy).dx, at(p.dx, p.dy).dy);
      }
      c.drawPath(
          line,
          Paint()
            ..color = col
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6
            ..strokeJoin = StrokeJoin.round);
    }
    // 경계의 점과 이름표 — 이름표는 곡선 아래 빈 자리에 한 줄씩(점 옆에 두면 서로 겹친다)
    for (var i = 0; i < levels.length; i++) {
      final to = (levels[i]['to'] as int).toDouble(), cum = (levels[i]['cum'] as num).toDouble();
      final col = _levelColors[i % _levelColors.length];
      final p = at(to, cum);
      c.drawCircle(p, 4.2, Paint()..color = Colors.white);
      c.drawCircle(p, 3.2, Paint()..color = col);
      final at0 = Offset(l + w * 0.46, t + h * 0.36 + i * 17.0);
      c.drawCircle(at0 + const Offset(4, 7), 3.2, Paint()..color = col);
      _text(c, '${levels[i]['key']} ${_n(to.toInt())} · ${cum.round()}%', at0 + const Offset(13, 0), color: col, size: 11, bold: true);
    }
  }

  @override
  bool shouldRepaint(_CliffPainter old) => old.pts != pts || old.levels != levels;
}
