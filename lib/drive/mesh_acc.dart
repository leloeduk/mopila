import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'ground.dart';

/// Growable float buffer.
class _F {
  Float32List data = Float32List(1024);
  int length = 0;
  void add(double v) {
    if (length == data.length) {
      final n = Float32List(data.length * 2)..setAll(0, data);
      data = n;
    }
    data[length++] = v;
  }

  Float32List view() => Float32List.sublistView(data, 0, length);
}

/// Accumulates raw triangles for one big static mesh. Faster than
/// [GeometryBuilder] for tens of thousands of vertices (no dedup hashing).
///
/// Winding: the front face of triangle (p, q, r) is the side that
/// `(q - p) x (r - p)` points to, matching the engine's built-in primitives.
class MeshAcc {
  /// [ground]: world-space geometry laid on the ground (roads, areas,
  /// buildings): every vertex is raised by the ground height (Ground.at).
  MeshAcc({this.ground = false});
  final bool ground;
  final _p = _F(), _n = _F(), _uv = _F(), _c = _F();
  final List<int> _i = [];
  double _r = 1, _g = 1, _b = 1, _a = 1;

  int get vertexCount => _p.length ~/ 3;
  bool get isEmpty => _i.isEmpty;

  void color(double r, double g, double b, [double a = 1]) {
    _r = r;
    _g = g;
    _b = b;
    _a = a;
  }

  int vert(
    double x,
    double y,
    double z,
    double nx,
    double ny,
    double nz, [
    double u = 0,
    double v = 0,
  ]) {
    final i = vertexCount;
    if (ground && !Ground.flat) y += Ground.at(x, z);
    _p
      ..add(x)
      ..add(y)
      ..add(z);
    _n
      ..add(nx)
      ..add(ny)
      ..add(nz);
    _uv
      ..add(u)
      ..add(v);
    _c
      ..add(_r)
      ..add(_g)
      ..add(_b)
      ..add(_a);
    return i;
  }

  void tri(int a, int b, int c) => _i
    ..add(a)
    ..add(b)
    ..add(c);

  /// Adds a triangle wound so it faces up (+Y), whatever order is given.
  void triUp(int a, int b, int c) {
    final d = _p.data;
    final ax = d[a * 3], az = d[a * 3 + 2];
    final bx = d[b * 3] - ax, bz = d[b * 3 + 2] - az;
    final cx = d[c * 3] - ax, cz = d[c * 3 + 2] - az;
    // y of (b - a) x (c - a)
    final y = bz * cx - bx * cz;
    if (y >= 0) {
      tri(a, b, c);
    } else {
      tri(a, c, b);
    }
  }

  /// Flat horizontal quad at height [y] (corners in any consistent order).
  void flatQuad(vm.Vector2 a, vm.Vector2 b, vm.Vector2 c, vm.Vector2 d, double y,
      {double uScale = 0, double vScale = 0}) {
    final i0 = vert(a.x, y, a.y, 0, 1, 0, a.x * uScale, a.y * vScale);
    final i1 = vert(b.x, y, b.y, 0, 1, 0, b.x * uScale, b.y * vScale);
    final i2 = vert(c.x, y, c.y, 0, 1, 0, c.x * uScale, c.y * vScale);
    final i3 = vert(d.x, y, d.y, 0, 1, 0, d.x * uScale, d.y * vScale);
    triUp(i0, i1, i2);
    triUp(i0, i2, i3);
  }

  /// Flat polygon from a triangulated ring.
  void flatPoly(List<vm.Vector2> ring, List<int> tris, double y,
      {double uvScale = 0.25}) {
    final base = vertexCount;
    for (final p in ring) {
      vert(p.x, y, p.y, 0, 1, 0, p.x * uvScale, p.y * uvScale);
    }
    for (var t = 0; t + 2 < tris.length; t += 3) {
      triUp(base + tris[t], base + tris[t + 1], base + tris[t + 2]);
    }
  }

  /// Flat disc (for junctions and road ends).
  void disc(vm.Vector2 c, double r, double y, {int segments = 14}) {
    final centre = vert(c.x, y, c.y, 0, 1, 0, c.x * 0.25, c.y * 0.25);
    final first = vertexCount;
    for (var i = 0; i < segments; i++) {
      final a = i / segments * 6.283185307;
      final x = c.x + r * math.cos(a), z = c.y + r * math.sin(a);
      vert(x, y, z, 0, 1, 0, x * 0.25, z * 0.25);
    }
    for (var i = 0; i < segments; i++) {
      triUp(centre, first + i, first + (i + 1) % segments);
    }
  }

  /// Vertical quad from [a] to [b] (ground positions) between heights [y0]
  /// and [y1], facing [n] (x, z); both faces when [twoSided].
  void wall(vm.Vector2 a, vm.Vector2 b, double y0, double y1, double nx, double nz, {bool twoSided = false}) {
    final i0 = vert(a.x, y0, a.y, nx, 0, nz, 0, 1);
    final i1 = vert(b.x, y0, b.y, nx, 0, nz, 1, 1);
    final i2 = vert(b.x, y1, b.y, nx, 0, nz, 1, 0);
    final i3 = vert(a.x, y1, a.y, nx, 0, nz, 0, 0);
    // tri(i0, i1, i2) faces (-tz, tx) horizontally (t = b - a): keep that
    // winding when it agrees with n, else reverse it.
    final tx = b.x - a.x, tz = b.y - a.y;
    final agrees = -tz * nx + tx * nz > 0;
    if (agrees || twoSided) {
      tri(i0, i1, i2);
      tri(i0, i2, i3);
    }
    if (!agrees || twoSided) {
      tri(i0, i2, i1);
      tri(i0, i3, i2);
    }
  }

  /// Box of [w] (along [dir]) by [d] (across) from height [y0] to [y1],
  /// centred on [c]: four walls and a top.
  void box(vm.Vector2 c, vm.Vector2 dir, double w, double d, double y0, double y1) {
    final n = vm.Vector2(dir.y, -dir.x);
    final hw = dir * (w / 2), hd = n * (d / 2);
    final p = [c - hw - hd, c + hw - hd, c + hw + hd, c - hw + hd];
    final ns = [-n, dir, n, -dir];
    for (var i = 0; i < 4; i++) {
      wall(p[i], p[(i + 1) % 4], y0, y1, ns[i].x, ns[i].y);
    }
    flatQuad(p[0], p[1], p[2], p[3], y1);
  }

  /// Upright prism with [sides] faces (a tank, a pillar) of radius [r].
  void prism(vm.Vector2 c, double r, double y0, double y1, {int sides = 8}) {
    for (var i = 0; i < sides; i++) {
      final a0 = i / sides * 6.283185307, a1 = (i + 1) / sides * 6.283185307;
      final am = (a0 + a1) / 2;
      wall(c + vm.Vector2(math.cos(a0), math.sin(a0)) * r, c + vm.Vector2(math.cos(a1), math.sin(a1)) * r, y0, y1, math.cos(am), math.sin(am));
    }
    disc(c, r, y1, segments: sides);
  }

  MeshGeometry? build() {
    if (_i.isEmpty) return null;
    return MeshGeometry.fromArrays(
      positions: _p.view(),
      normals: _n.view(),
      texCoords: _uv.view(),
      colors: _c.view(),
      indices: _i,
      retainCpuData: false,
    );
  }
}

