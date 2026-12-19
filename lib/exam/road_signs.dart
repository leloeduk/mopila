import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import '../drive/gpu_queue.dart';

/// Road signs drawn in code (Vienna convention, used in Congo).
enum Sign {
  stop,
  giveWay,
  priorityRoad,
  endPriority,
  priorityRight,
  noEntry,
  noOvertaking,
  speed30,
  speed50,
  speed80,
  noParking,
  noStopping,
  oneWay,
  roundaboutAhead,
  roundaboutMandatory,
  pedestrianCrossing,
  pedestrianDanger,
  noLeftTurn,
  noUTurn,
  turnRight,
  straightOnly,
  trafficLightsAhead,
  lightRed,
  lightAmber,
  lightGreen,
  lightFlashingAmber,
  bendRight,
  roadNarrows,
  childrenAhead,
  noHorn,
}

const _red = Color(0xFFD0161B);
const _blue = Color(0xFF1155B5);
const _white = Color(0xFFFFFFFF);
const _black = Color(0xFF151515);
const _yellow = Color(0xFFF5C400);

/// Paints [sign] centred in the canvas.
class SignPainter extends CustomPainter {
  const SignPainter(this.sign);
  final Sign sign;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    canvas.save();
    canvas.translate((size.width - s) / 2, (size.height - s) / 2);
    canvas.scale(s / 100);
    paintSign(canvas, sign);
    canvas.restore();
  }

  @override
  bool shouldRepaint(SignPainter old) => old.sign != sign;
}

Paint _fill(Color c) => Paint()..color = c;
Paint _stroke(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

void _text(
  Canvas c,
  String t,
  double size,
  Color color, {
  Offset center = const Offset(50, 50),
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: t,
      style: TextStyle(
        color: color,
        fontSize: size,
        fontWeight: FontWeight.w900,
        fontFamily: 'Roboto',
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
}

void _roundProhibition(Canvas c, {Color fill = _white}) {
  c.drawCircle(const Offset(50, 50), 48, _fill(_red));
  c.drawCircle(const Offset(50, 50), 38, _fill(fill));
}

void _triangle(Canvas c, {bool down = false}) {
  Path tri(double inset) {
    final p = Path();
    if (down) {
      p
        ..moveTo(4 + inset * 1.7, 10 + inset)
        ..lineTo(96 - inset * 1.7, 10 + inset)
        ..lineTo(50, 90 - inset * 2);
    } else {
      p
        ..moveTo(50, 8 + inset * 2)
        ..lineTo(96 - inset * 1.7, 88 - inset)
        ..lineTo(4 + inset * 1.7, 88 - inset);
    }
    return p..close();
  }

  c.drawPath(tri(0), _fill(_red)..strokeJoin = StrokeJoin.round);
  c.drawPath(tri(9), _fill(_white));
}

void _blueRound(Canvas c) {
  c.drawCircle(const Offset(50, 50), 48, _fill(_white));
  c.drawCircle(const Offset(50, 50), 45, _fill(_blue));
}

Path _arrow({double len = 50, double w = 9, double head = 20}) {
  // Arrow pointing up, centred on x=0, from y=len/2 to -len/2.
  final h = len / 2;
  return Path()
    ..moveTo(-w / 2, h)
    ..lineTo(-w / 2, -h + head)
    ..lineTo(-head * 0.8, -h + head)
    ..lineTo(0, -h)
    ..lineTo(head * 0.8, -h + head)
    ..lineTo(w / 2, -h + head)
    ..lineTo(w / 2, h)
    ..close();
}

void _lights(Canvas c, {bool red = false, bool amber = false, bool green = false}) {
  final box = RRect.fromRectAndRadius(
    const Rect.fromLTWH(32, 4, 36, 92),
    const Radius.circular(8),
  );
  c.drawRRect(box, _fill(_black));
  const off = Color(0xFF3A3A3A);
  c.drawCircle(const Offset(50, 22), 11, _fill(red ? const Color(0xFFFF2A2A) : off));
  c.drawCircle(const Offset(50, 50), 11, _fill(amber ? const Color(0xFFFFB000) : off));
  c.drawCircle(const Offset(50, 78), 11, _fill(green ? const Color(0xFF22DD55) : off));
}

void _person(Canvas c, Offset at, double scale) {
  c.save();
  c.translate(at.dx, at.dy);
  c.scale(scale);
  final p = _stroke(_black, 5);
  c.drawCircle(const Offset(0, -18), 5, _fill(_black));
  c.drawLine(const Offset(0, -12), const Offset(-2, 4), p);
  c.drawLine(const Offset(-2, 4), const Offset(-9, 18), p);
  c.drawLine(const Offset(-2, 4), const Offset(7, 17), p);
  c.drawLine(const Offset(-1, -7), const Offset(-10, 0), p);
  c.drawLine(const Offset(-1, -7), const Offset(9, -1), p);
  c.restore();
}

/// Draws [sign] in a 100×100 box.
void paintSign(Canvas c, Sign sign) {
  switch (sign) {
    case Sign.stop:
      final p = Path();
      for (var i = 0; i < 8; i++) {
        final a = math.pi / 8 + i * math.pi / 4;
        final pt = Offset(50 + math.cos(a) * 49, 50 + math.sin(a) * 49);
        i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
      }
      p.close();
      c.drawPath(p, _fill(_white));
      c.save();
      c.translate(50, 50);
      c.scale(0.92);
      c.translate(-50, -50);
      c.drawPath(p, _fill(_red));
      c.restore();
      _text(c, 'STOP', 30, _white);
    case Sign.giveWay:
      _triangle(c, down: true);
    case Sign.priorityRoad:
      final d = Path()
        ..moveTo(50, 2)
        ..lineTo(98, 50)
        ..lineTo(50, 98)
        ..lineTo(2, 50)
        ..close();
      c.drawPath(d, _fill(_white));
      final i = Path()
        ..moveTo(50, 18)
        ..lineTo(82, 50)
        ..lineTo(50, 82)
        ..lineTo(18, 50)
        ..close();
      c.drawPath(i, _fill(_yellow));
    case Sign.endPriority:
      paintSign(c, Sign.priorityRoad);
      c.drawLine(const Offset(26, 74), const Offset(74, 26), _stroke(_black, 7));
    case Sign.priorityRight:
      _triangle(c);
      c.drawLine(const Offset(36, 44), const Offset(64, 76), _stroke(_black, 8));
      c.drawLine(const Offset(64, 44), const Offset(36, 76), _stroke(_black, 8));
    case Sign.noEntry:
      c.drawCircle(const Offset(50, 50), 48, _fill(_red));
      c.drawRect(const Rect.fromLTWH(18, 42, 64, 16), _fill(_white));
    case Sign.noOvertaking:
      _roundProhibition(c);
      void car(double x, Color col) {
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, 38, 18, 26),
            const Radius.circular(4),
          ),
          _fill(col),
        );
      }

      car(29, _red);
      car(53, _black);
    case Sign.speed30:
      _roundProhibition(c);
      _text(c, '30', 40, _black);
    case Sign.speed50:
      _roundProhibition(c);
      _text(c, '50', 40, _black);
    case Sign.speed80:
      _roundProhibition(c);
      _text(c, '80', 40, _black);
    case Sign.noParking:
      _roundProhibition(c, fill: _blue);
      c.drawLine(const Offset(23, 23), const Offset(77, 77), _stroke(_red, 9));
    case Sign.noStopping:
      _roundProhibition(c, fill: _blue);
      c.drawLine(const Offset(23, 23), const Offset(77, 77), _stroke(_red, 9));
      c.drawLine(const Offset(77, 23), const Offset(23, 77), _stroke(_red, 9));
    case Sign.oneWay:
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(2, 20, 96, 60),
          const Radius.circular(6),
        ),
        _fill(_blue),
      );
      c.save();
      c.translate(50, 50);
      c.rotate(math.pi / 2);
      c.drawPath(_arrow(len: 76, w: 12, head: 22), _fill(_white));
      c.restore();
    case Sign.roundaboutAhead:
      _triangle(c);
      _circleArrows(c, const Offset(50, 62), 15, _black, 4.5);
    case Sign.roundaboutMandatory:
      _blueRound(c);
      _circleArrows(c, const Offset(50, 50), 24, _white, 7);
    case Sign.pedestrianCrossing:
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(2, 2, 96, 96),
          const Radius.circular(8),
        ),
        _fill(_blue),
      );
      final tri = Path()
        ..moveTo(50, 12)
        ..lineTo(88, 84)
        ..lineTo(12, 84)
        ..close();
      c.drawPath(tri, _fill(_white));
      for (var i = 0; i < 4; i++) {
        c.drawRect(Rect.fromLTWH(24 + i * 14.0, 74, 8, 7), _fill(_black));
      }
      _person(c, const Offset(50, 52), 1.05);
    case Sign.pedestrianDanger:
      _triangle(c);
      _person(c, const Offset(50, 60), 0.95);
    case Sign.noLeftTurn:
      _roundProhibition(c);
      final p = Path()
        ..moveTo(58, 74)
        ..lineTo(58, 48)
        ..quadraticBezierTo(58, 38, 48, 38)
        ..lineTo(34, 38);
      c.drawPath(p, _stroke(_black, 9));
      c.drawPath(
        Path()
          ..moveTo(24, 38)
          ..lineTo(38, 26)
          ..lineTo(38, 50)
          ..close(),
        _fill(_black),
      );
      c.drawLine(const Offset(23, 23), const Offset(77, 77), _stroke(_red, 8));
    case Sign.noUTurn:
      _roundProhibition(c);
      final p = Path()
        ..moveTo(62, 74)
        ..lineTo(62, 44)
        ..arcToPoint(const Offset(38, 44), radius: const Radius.circular(12), clockwise: false)
        ..lineTo(38, 62);
      c.drawPath(p, _stroke(_black, 8));
      c.drawPath(
        Path()
          ..moveTo(38, 74)
          ..lineTo(27, 58)
          ..lineTo(49, 58)
          ..close(),
        _fill(_black),
      );
      c.drawLine(const Offset(23, 23), const Offset(77, 77), _stroke(_red, 8));
    case Sign.turnRight:
      _blueRound(c);
      final p = Path()
        ..moveTo(40, 78)
        ..lineTo(40, 52)
        ..quadraticBezierTo(40, 42, 50, 42)
        ..lineTo(62, 42);
      c.drawPath(p, _stroke(_white, 10));
      c.drawPath(
        Path()
          ..moveTo(78, 42)
          ..lineTo(60, 26)
          ..lineTo(60, 58)
          ..close(),
        _fill(_white),
      );
    case Sign.straightOnly:
      _blueRound(c);
      c.save();
      c.translate(50, 50);
      c.drawPath(_arrow(len: 62, w: 11, head: 22), _fill(_white));
      c.restore();
    case Sign.trafficLightsAhead:
      _triangle(c);
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(41, 36, 18, 42),
          const Radius.circular(4),
        ),
        _fill(_black),
      );
      c.drawCircle(const Offset(50, 45), 5, _fill(_red));
      c.drawCircle(const Offset(50, 57), 5, _fill(_yellow));
      c.drawCircle(const Offset(50, 69), 5, _fill(const Color(0xFF22AA44)));
    case Sign.lightRed:
      _lights(c, red: true);
    case Sign.lightAmber:
      _lights(c, amber: true);
    case Sign.lightGreen:
      _lights(c, green: true);
    case Sign.lightFlashingAmber:
      _lights(c, amber: true);
      final ray = _stroke(const Color(0xFFFFB000), 3);
      for (final dx in [-1.0, 1.0]) {
        c.drawLine(Offset(50 + dx * 20, 44), Offset(50 + dx * 28, 40), ray);
        c.drawLine(Offset(50 + dx * 20, 56), Offset(50 + dx * 28, 60), ray);
      }
    case Sign.bendRight:
      _triangle(c);
      final p = Path()
        ..moveTo(42, 78)
        ..lineTo(42, 62)
        ..quadraticBezierTo(42, 50, 54, 46)
        ..lineTo(56, 45);
      c.drawPath(p, _stroke(_black, 7));
      c.drawPath(
        Path()
          ..moveTo(64, 40)
          ..lineTo(50, 37)
          ..lineTo(56, 52)
          ..close(),
        _fill(_black),
      );
    case Sign.roadNarrows:
      _triangle(c);
      final s = _stroke(_black, 5);
      c.drawLine(const Offset(38, 80), const Offset(38, 66), s);
      c.drawLine(const Offset(38, 66), const Offset(44, 54), s);
      c.drawLine(const Offset(44, 54), const Offset(44, 40), s);
      c.drawLine(const Offset(62, 80), const Offset(62, 66), s);
      c.drawLine(const Offset(62, 66), const Offset(56, 54), s);
      c.drawLine(const Offset(56, 54), const Offset(56, 40), s);
    case Sign.childrenAhead:
      _triangle(c);
      _person(c, const Offset(42, 62), 0.85);
      _person(c, const Offset(60, 66), 0.65);
    case Sign.noHorn:
      _roundProhibition(c);
      c.drawPath(
        Path()
          ..moveTo(30, 44)
          ..lineTo(42, 44)
          ..lineTo(62, 32)
          ..lineTo(62, 68)
          ..lineTo(42, 56)
          ..lineTo(30, 56)
          ..close(),
        _fill(_black),
      );
      c.drawLine(const Offset(23, 23), const Offset(77, 77), _stroke(_red, 8));
  }
}

void _circleArrows(Canvas c, Offset o, double r, Color col, double w) {
  final p = _stroke(col, w);
  for (var i = 0; i < 3; i++) {
    final a0 = i * 2 * math.pi / 3 - math.pi / 2;
    c.drawArc(Rect.fromCircle(center: o, radius: r), a0 + 0.25, 1.5, false, p);
    final end = a0 + 0.25 + 1.5;
    final tip = o + Offset(math.cos(end), math.sin(end)) * r;
    final dir = Offset(-math.sin(end), math.cos(end));
    final nrm = Offset(math.cos(end), math.sin(end));
    c.drawPath(
      Path()
        ..moveTo(tip.dx + dir.dx * w * 1.4, tip.dy + dir.dy * w * 1.4)
        ..lineTo(tip.dx + nrm.dx * w * 1.2, tip.dy + nrm.dy * w * 1.2)
        ..lineTo(tip.dx - nrm.dx * w * 1.2, tip.dy - nrm.dy * w * 1.2)
        ..close(),
      _fill(col),
    );
  }
}

/// Renders [sign] to RGBA pixels (for 3D sign textures).
Future<(int, int, List<int>)> rasterizeSign(Sign sign, {int size = 128}) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.scale(size / 100);
  paintSign(c, sign);
  final pic = rec.endRecording();
  final data = await GpuQueue.run(() async {
    final img = await pic.toImage(size, size);
    final d = await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    img.dispose();
    return d;
  });
  pic.dispose();
  return (size, size, data!.buffer.asUint8List().toList());
}

/// A sign as a widget.
class SignView extends StatelessWidget {
  const SignView(this.sign, {super.key, this.size = 96});
  final Sign sign;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(painter: SignPainter(sign)),
  );
}
