import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'common.dart';

/// Pointe-Noire at sunset seen from behind the learner's car: sky, sun,
/// skyline with lit windows, palm trees, a traffic light and a road whose
/// centre line scrolls. Drawn in code (no image asset), animated gently.
class CityArt extends StatefulWidget {
  const CityArt({super.key, this.car = true, this.animate = true});
  final bool car, animate;

  @override
  State<CityArt> createState() => _CityArtState();
}

class _CityArtState extends State<CityArt> with SingleTickerProviderStateMixin {
  late final AnimationController _road = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = !widget.animate || MediaQuery.disableAnimationsOf(context);
    if (still) {
      _road.stop();
    } else if (!_road.isAnimating) {
      _road.repeat();
    }
  }

  @override
  void dispose() {
    _road.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _CityPainter(_road, car: widget.car),
      size: Size.infinite,
    ),
  );
}

class _CityPainter extends CustomPainter {
  _CityPainter(this.t, {required this.car}) : super(repaint: t);
  final Animation<double> t;
  final bool car;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    if (w <= 0 || h <= 0) return;
    final hy = h * 0.56; // horizon

    // Sky.
    c.drawRect(
      Rect.fromLTWH(0, 0, w, hy + 1),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF15204F), Color(0xFF5B3A92), Color(0xFFE0785A), Color(0xFFF6B26B)],
          stops: [0, 0.45, 0.82, 1],
        ).createShader(Rect.fromLTWH(0, 0, w, hy)),
    );

    // Sun, half set.
    final sun = Offset(w * 0.7, hy - h * 0.02);
    final sr = h * 0.13;
    c.save();
    c.clipRect(Rect.fromLTWH(0, 0, w, hy));
    c.drawCircle(sun, sr * 1.9, Paint()..color = const Color(0x33FFD27A));
    c.drawCircle(
      sun,
      sr,
      Paint()
        ..shader = const RadialGradient(colors: [Color(0xFFFFF1B8), Color(0xFFFFB347)])
            .createShader(Rect.fromCircle(center: sun, radius: sr)),
    );
    c.restore();

    // Skyline: far layer, then near layer with windows.
    final rnd = math.Random(7);
    _skyline(c, w, hy, h * 0.10, h * 0.26, const Color(0xFF3A2A66), rnd, windows: false);
    _skyline(c, w, hy, h * 0.05, h * 0.17, const Color(0xFF1C163A), rnd, windows: true);

    // Ground and road.
    c.drawRect(Rect.fromLTWH(0, hy, w, h - hy), Paint()..color = const Color(0xFF0D1120));
    final vp = Offset(w * 0.5, hy);
    final road = Path()
      ..moveTo(vp.dx - w * 0.02, hy)
      ..lineTo(vp.dx + w * 0.02, hy)
      ..lineTo(w * 1.05, h)
      ..lineTo(-w * 0.05, h)
      ..close();
    c.drawPath(
      road,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3B3550), Color(0xFF22263A)],
        ).createShader(Rect.fromLTWH(0, hy, w, h - hy)),
    );
    final edge = Paint()
      ..color = Colors.white.withValues(alpha: 0.75)
      ..strokeWidth = math.max(1.5, w * 0.004);
    c.drawLine(Offset(vp.dx - w * 0.018, hy), Offset(w * 0.02, h), edge);
    c.drawLine(Offset(vp.dx + w * 0.018, hy), Offset(w * 0.98, h), edge);

    // Centre dashes, in perspective, scrolling towards the viewer.
    final dash = Paint()..color = brandYellow;
    const n = 7;
    for (var i = 0; i < n; i++) {
      final z0 = (i + t.value) / n, z1 = (i + t.value + 0.45) / n;
      final y0 = hy + (h - hy) * z0 * z0, y1 = hy + (h - hy) * math.min(1, z1 * z1);
      final hw0 = w * 0.004 * (0.2 + z0 * 3), hw1 = w * 0.004 * (0.2 + z1 * 3);
      c.drawPath(
        Path()
          ..moveTo(vp.dx - hw0, y0)
          ..lineTo(vp.dx + hw0, y0)
          ..lineTo(vp.dx + hw1, y1)
          ..lineTo(vp.dx - hw1, y1)
          ..close(),
        dash,
      );
    }

    // Palm trees and a traffic light on the kerbs.
    _palm(c, Offset(w * 0.07, hy + h * 0.06), h * 0.42, -1);
    _palm(c, Offset(w * 0.93, hy + h * 0.09), h * 0.48, 1);
    _palm(c, Offset(w * 0.22, hy + h * 0.01), h * 0.22, 1);
    _trafficLight(c, Offset(w * 0.8, hy + h * 0.05), h * 0.3);

    if (car) _car(c, w, h);
  }

  void _skyline(
    Canvas c,
    double w,
    double hy,
    double minH,
    double maxH,
    Color color,
    math.Random rnd, {
    required bool windows,
  }) {
    final p = Paint()..color = color;
    final lit = Paint()..color = const Color(0xD9FFD27A);
    var x = -w * 0.02;
    while (x < w) {
      final bw = w * (0.04 + rnd.nextDouble() * 0.06);
      final bh = minH + rnd.nextDouble() * (maxH - minH);
      final r = Rect.fromLTWH(x, hy - bh, bw - 1, bh + 1);
      c.drawRect(r, p);
      if (windows && bw > 14) {
        final ws = math.max(2.0, bw * 0.12);
        for (var wy = r.top + ws; wy < hy - ws * 1.5; wy += ws * 2) {
          for (var wx = r.left + ws * 0.8; wx < r.right - ws; wx += ws * 2) {
            if (rnd.nextDouble() < 0.33) c.drawRect(Rect.fromLTWH(wx, wy, ws, ws * 0.9), lit);
          }
        }
      }
      x += bw;
    }
  }

  void _palm(Canvas c, Offset base, double height, double lean) {
    final top = base + Offset(lean * height * 0.18, -height);
    final trunk = Paint()
      ..color = const Color(0xFF0A0B16)
      ..strokeWidth = height * 0.045
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    c.drawPath(
      Path()
        ..moveTo(base.dx, base.dy)
        ..quadraticBezierTo(base.dx + lean * height * 0.02, base.dy - height * 0.6, top.dx, top.dy),
      trunk,
    );
    final leaf = Paint()..color = const Color(0xFF0A0B16);
    for (var i = 0; i < 7; i++) {
      final a = -math.pi + i * math.pi / 6;
      final len = height * (0.32 + (i.isEven ? 0.04 : 0));
      final tip = top + Offset(math.cos(a) * len, math.sin(a) * len * 0.5 + len * 0.35);
      final ctrl = top + Offset(math.cos(a) * len * 0.5, math.sin(a) * len * 0.6 - len * 0.12);
      final n = Offset(-(tip.dy - top.dy), tip.dx - top.dx) / (tip - top).distance * height * 0.03;
      c.drawPath(
        Path()
          ..moveTo(top.dx, top.dy)
          ..quadraticBezierTo(ctrl.dx + n.dx, ctrl.dy + n.dy, tip.dx, tip.dy)
          ..quadraticBezierTo(ctrl.dx - n.dx, ctrl.dy - n.dy, top.dx, top.dy),
        leaf,
      );
    }
  }

  void _trafficLight(Canvas c, Offset base, double height) {
    final pole = Paint()
      ..color = const Color(0xFF0A0B16)
      ..strokeWidth = height * 0.035;
    c.drawLine(base, base - Offset(0, height), pole);
    final bw = height * 0.16;
    final box = RRect.fromRectAndRadius(
      Rect.fromLTWH(base.dx - bw / 2, base.dy - height - bw * 2.6, bw, bw * 2.8),
      Radius.circular(bw * 0.25),
    );
    c.drawRRect(box, Paint()..color = const Color(0xFF111322));
    final r = bw * 0.3;
    final cx = box.center.dx;
    final lights = [const Color(0x55DC241F), const Color(0x55FBDE4A), const Color(0xFF2EE66B)];
    for (var i = 0; i < 3; i++) {
      final o = Offset(cx, box.top + bw * (0.48 + i * 0.9));
      if (i == 2) c.drawCircle(o, r * 2.6, Paint()..color = const Color(0x402EE66B));
      c.drawCircle(o, r, Paint()..color = lights[i]);
    }
  }

  void _car(Canvas c, double w, double h) {
    final cw = math.min(w * 0.3, h * 0.62);
    final ch = cw * 0.5;
    final cx = w * 0.5, bottom = h * 0.985;
    final body = Rect.fromLTWH(cx - cw / 2, bottom - ch * 0.62, cw, ch * 0.52);
    // Shadow.
    c.drawOval(
      Rect.fromCenter(center: Offset(cx, bottom), width: cw * 1.15, height: ch * 0.16),
      Paint()..color = Colors.black54,
    );
    // Wheels.
    final wheel = Paint()..color = const Color(0xFF07080F);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(body.left + cw * 0.05, bottom - ch * 0.2, cw * 0.17, ch * 0.2),
        Radius.circular(ch * 0.05),
      ),
      wheel,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(body.right - cw * 0.22, bottom - ch * 0.2, cw * 0.17, ch * 0.2),
        Radius.circular(ch * 0.05),
      ),
      wheel,
    );
    // Cabin.
    final cabin = Path()
      ..moveTo(body.left + cw * 0.16, body.top + 1)
      ..lineTo(body.left + cw * 0.26, body.top - ch * 0.4)
      ..lineTo(body.right - cw * 0.26, body.top - ch * 0.4)
      ..lineTo(body.right - cw * 0.16, body.top + 1)
      ..close();
    c.drawPath(cabin, Paint()..color = const Color(0xFF0E3F86));
    final glass = Path()
      ..moveTo(body.left + cw * 0.21, body.top - ch * 0.02)
      ..lineTo(body.left + cw * 0.285, body.top - ch * 0.34)
      ..lineTo(body.right - cw * 0.285, body.top - ch * 0.34)
      ..lineTo(body.right - cw * 0.21, body.top - ch * 0.02)
      ..close();
    c.drawPath(
      glass,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF2A46B), Color(0xFF243B6B)],
        ).createShader(glass.getBounds()),
    );
    // Body.
    c.drawRRect(
      RRect.fromRectAndRadius(body, Radius.circular(ch * 0.14)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2C74D8), brandBlue],
        ).createShader(body),
    );
    // Tail lights and plate.
    final tl = Paint()..color = const Color(0xFFFF3B30);
    final glow = Paint()..color = const Color(0x55FF3B30);
    for (final x in [body.left + cw * 0.04, body.right - cw * 0.17]) {
      final r = Rect.fromLTWH(x, body.top + ch * 0.1, cw * 0.13, ch * 0.11);
      c.drawRRect(RRect.fromRectAndRadius(r.inflate(ch * 0.06), Radius.circular(ch * 0.1)), glow);
      c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(ch * 0.04)), tl);
    }
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, body.top + ch * 0.3), width: cw * 0.26, height: ch * 0.12),
        Radius.circular(ch * 0.02),
      ),
      Paint()..color = const Color(0xFFEDEDED),
    );
  }

  @override
  bool shouldRepaint(_CityPainter old) => old.car != car;
}
