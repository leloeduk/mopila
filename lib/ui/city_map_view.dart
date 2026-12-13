import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../drive/city_map.dart';
import 'launch.dart' show poiStyle;

/// Map metres -> plan pixels: the whole city fitted in [size], north up,
/// leaving [bottom] px free under it.
class MapProjection {
  MapProjection(CityMap m, Size size, {double bottom = 0}) {
    final w = m.boundsMax.x - m.boundsMin.x, h = m.boundsMax.y - m.boundsMin.y;
    scale = math.min(size.width / w, (size.height - bottom) / h);
    origin = Offset((size.width - w * scale) / 2, (size.height - bottom - h * scale) / 2);
    _min = m.boundsMin;
    _maxY = m.boundsMax.y;
  }
  late final double scale, _maxY;
  late final vm.Vector2 _min;
  late final Offset origin;

  Offset of(vm.Vector2 v) => origin + Offset((v.x - _min.x) * scale, (_maxY - v.y) * scale);

  /// Plan position -> metres.
  vm.Vector2 world(Offset o) => vm.Vector2((o.dx - origin.dx) / scale + _min.x, _maxY - (o.dy - origin.dy) / scale);
}

/// The static plan (sea, areas, buildings, roads), recorded once.
ui.Picture recordPlan(CityMap m, MapProjection p) {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  Path poly(List<vm.Vector2> ring) {
    final path = Path();
    for (var i = 0; i < ring.length; i++) {
      final o = p.of(ring[i]);
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    return path..close();
  }

  if (m.sea != null) c.drawPath(poly(m.sea!.ring), Paint()..color = const Color(0xFF1E5A8A));
  for (final a in m.areas) {
    final color = switch (a.kind) {
      'water' || 'pool' => const Color(0xFF1E5A8A),
      'park' || 'grass' || 'pitch' => const Color(0xFF2A4A2C),
      'sand' => const Color(0xFF6A5E48),
      'port' => const Color(0xFF44403A),
      _ => const Color(0xFF262C36),
    };
    c.drawPath(poly(a.ring), Paint()..color = color);
  }
  final bPaint = Paint()..color = const Color(0xFF3B4250);
  for (final b in m.buildings) {
    c.drawPath(poly(b.ring), bPaint);
  }
  final road = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  for (final rankPass in [0, 1, 2, 3, 4, 5]) {
    for (final e in m.edges) {
      if (e.rank != rankPass) continue;
      road
        ..strokeWidth = math.max(0.8, e.width * p.scale)
        ..color = e.sand
            ? const Color(0xFF8A7A5C)
            : (e.rank >= 3 ? const Color(0xFFF2C94C) : (e.rank >= 1 ? const Color(0xFFD9DEE6) : const Color(0xFF8D96A3)));
      final path = Path()..moveTo(p.of(e.pts.first).dx, p.of(e.pts.first).dy);
      for (final q in e.pts.skip(1)) {
        final o = p.of(q);
        path.lineTo(o.dx, o.dy);
      }
      c.drawPath(path, road);
    }
  }
  return rec.endRecording();
}

/// Street and place names on a plan, kept the same size on screen whatever
/// the zoom: big roads first, small streets and places as you zoom in.
class MapLabels {
  MapLabels(this.m) {
    // One label per street name, on its longest piece.
    final best = <String, Edge>{};
    for (final e in m.edges) {
      final n = e.name;
      if (n == null || !e.drivable) continue;
      final b = best[n];
      if (b == null || e.length > b.length) best[n] = e;
    }
    for (final e in best.values) {
      final mid = e.at(e.length / 2);
      var d = e.dirAt(e.length / 2);
      if (d.x < 0) d = -d; // never upside down
      _streets.add((e.name!, mid, math.atan2(-d.y, d.x), e.rank, e.length));
    }
    _streets.sort((a, b) => b.$4 != a.$4 ? b.$4.compareTo(a.$4) : b.$5.compareTo(a.$5));
  }
  final CityMap m;
  final List<(String, vm.Vector2, double, int, double)> _streets = [];
  final Map<String, TextPainter> _cache = {};

  TextPainter _tp(String key, String text, TextStyle style) => _cache.putIfAbsent(
    key,
    () => TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout(),
  );

  /// Paints the labels inside [visible] (plan pixels) at [zoom].
  void paint(Canvas c, MapProjection p, double zoom, Rect visible) {
    final placed = <Rect>[];
    final inv = 1 / zoom;
    bool free(Rect r) {
      for (final o in placed) {
        if (o.overlaps(r)) return false;
      }
      placed.add(r);
      return true;
    }

    // Pixels per metre on screen.
    final ppm = p.scale * zoom;
    for (final (name, mid, ang, rank, len) in _streets) {
      final minRank = ppm > 1.2 ? 0 : (ppm > 0.6 ? 1 : (ppm > 0.3 ? 2 : 3));
      if (rank < minRank) continue;
      final o = p.of(mid);
      if (!visible.contains(o)) continue;
      final tp = _tp(
        's$name',
        name,
        TextStyle(
          fontSize: rank >= 3 ? 12.5 : 11,
          fontWeight: rank >= 3 ? FontWeight.w900 : FontWeight.w700,
          color: Colors.white,
          shadows: const [Shadow(blurRadius: 3, color: Colors.black), Shadow(blurRadius: 1, color: Colors.black)],
        ),
      );
      // Skip a name much longer than its street on screen.
      if (tp.width > len * ppm * 1.6 && rank < 3) continue;
      final half = math.max(tp.width, tp.height) * inv / 2;
      if (!free(Rect.fromCenter(center: o, width: half * 2, height: half * 2 * 0.5 + tp.height * inv))) continue;
      c
        ..save()
        ..translate(o.dx, o.dy)
        ..rotate(ang)
        ..scale(inv);
      tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
      c.restore();
    }
    // Places: a coloured dot, and the name once zoomed in.
    for (final poi in m.pois) {
      final o = p.of(poi.pos);
      if (!visible.contains(o)) continue;
      final (_, color) = poiStyle(poi.kind);
      c.drawCircle(o, 4.2 * inv, Paint()..color = Colors.black54);
      c.drawCircle(o, 3.2 * inv, Paint()..color = color);
      if (ppm < 0.45) continue;
      final tp = _tp(
        'p${poi.kind}${poi.name}',
        poi.name,
        TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
          shadows: const [Shadow(blurRadius: 3, color: Colors.black), Shadow(blurRadius: 1, color: Colors.black)],
        ),
      );
      final at = o + Offset(6 * inv, -tp.height / 2 * inv);
      if (!free(Rect.fromLTWH(at.dx, at.dy, tp.width * inv, tp.height * inv))) continue;
      c
        ..save()
        ..translate(at.dx, at.dy)
        ..scale(inv);
      tp.paint(c, Offset.zero);
      c.restore();
    }
  }
}

/// Plan rectangle seen through an [InteractiveViewer] of [size].
Rect visiblePlanRect(TransformationController tc, Size size) {
  final inv = Matrix4.inverted(tc.value);
  final a = MatrixUtils.transformPoint(inv, Offset.zero);
  final b = MatrixUtils.transformPoint(inv, Offset(size.width, size.height));
  return Rect.fromPoints(a, b).inflate(40);
}
