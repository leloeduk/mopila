import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../exam/road_signs.dart';
import 'city_map.dart';
import 'mesh_acc.dart';

PhysicallyBasedMaterial pbr(
  double r,
  double g,
  double b, {
  double rough = 0.8,
  double metal = 0,
  int layer = 0,
}) => PhysicallyBasedMaterial()
  ..baseColorFactor = vm.Vector4(r, g, b, 1)
  ..roughnessFactor = rough
  ..metallicFactor = metal
  ..depthLayer = layer;

/// Textures for road signs, rasterised once.
class SignTextures {
  final Map<Sign, Texture2D> _tex = {};
  final Map<Sign, PhysicallyBasedMaterial> _mat = {};

  Future<void> prepare(Iterable<Sign> signs) async {
    for (final s in signs) {
      if (_tex.containsKey(s)) continue;
      final (w, h, px) = await rasterizeSign(s);
      _tex[s] = Texture2D.fromPixels(Uint8List.fromList(px), w, h);
    }
  }

  PhysicallyBasedMaterial material(Sign s) => _mat.putIfAbsent(
    s,
    () => PhysicallyBasedMaterial()
      ..baseColorTexture = _tex[s]
      ..alphaMode = AlphaMode.mask
      ..alphaCutoff = 0.5
      ..roughnessFactor = 0.45
      ..emissiveFactor = vm.Vector4(0.12, 0.12, 0.12, 1)
      ..emissiveTexture = _tex[s],
  );
}

/// A vertical square facing local +Z, centred at the origin, side [size].
/// The texture reads correctly for a viewer standing on the +Z side.
MeshGeometry signQuad(double size) {
  final s = size / 2;
  final acc = MeshAcc();
  final a = acc.vert(-s, -s, 0, 0, 0, 1, 1, 1);
  final b = acc.vert(s, -s, 0, 0, 0, 1, 0, 1);
  final c = acc.vert(s, s, 0, 0, 0, 1, 0, 0);
  final d = acc.vert(-s, s, 0, 0, 0, 1, 1, 0);
  acc
    ..tri(a, b, c)
    ..tri(a, c, d);
  // Grey back so the sign is not invisible from behind.
  final e = acc.vert(-s, -s, -0.01, 0, 0, -1);
  final f = acc.vert(s, -s, -0.01, 0, 0, -1);
  final g = acc.vert(s, s, -0.01, 0, 0, -1);
  final h = acc.vert(-s, s, -0.01, 0, 0, -1);
  acc
    ..tri(e, g, f)
    ..tri(e, h, g);
  return acc.build()!;
}

/// Rotation turning local +Z toward [dir] (x-east, z-north).
vm.Quaternion facing(vm.Vector2 dir) =>
    vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), math.atan2(dir.x, dir.y));

/// Shared materials for the drive scenes.
class DriveMaterials {
  DriveMaterials() {
    _windowTexture();
  }

  final ground = pbr(0.36, 0.3, 0.22, rough: 1);
  final asphalt = pbr(0.11, 0.11, 0.12, rough: 0.9, layer: 3);
  final sandRoad = pbr(0.5, 0.42, 0.3, rough: 1, layer: 2);
  final paint = pbr(0.9, 0.9, 0.88, rough: 0.6, layer: 4);
  final yellow = pbr(0.95, 0.72, 0.1, rough: 0.6, layer: 4);
  final rail = pbr(0.3, 0.25, 0.22, rough: 1, layer: 2);
  final grass = pbr(0.2, 0.38, 0.12, rough: 1, layer: 1);
  final park = pbr(0.14, 0.32, 0.1, rough: 1, layer: 1);
  final pitch = pbr(0.18, 0.45, 0.15, rough: 1, layer: 1);
  final sandArea = pbr(0.82, 0.74, 0.58, rough: 1, layer: 1);
  final lot = pbr(0.42, 0.4, 0.37, rough: 1, layer: 1);
  final water = pbr(0.03, 0.16, 0.25, rough: 0.08, metal: 0.1, layer: 1);
  final walls = pbr(1, 1, 1, rough: 0.9);
  final roofs = pbr(1, 1, 1, rough: 0.7, metal: 0.2);
  final pole = pbr(0.35, 0.36, 0.38, rough: 0.4, metal: 0.8);
  final darkBox = pbr(0.04, 0.04, 0.045, rough: 0.5);
  final trunk = pbr(0.33, 0.24, 0.15, rough: 1);
  final palm = pbr(0.12, 0.3, 0.08, rough: 0.9);
  final leafy = pbr(0.1, 0.24, 0.07, rough: 0.9);
  final concrete = pbr(0.62, 0.6, 0.56, rough: 0.9);
  final cone = pbr(1, 0.3, 0.02, rough: 0.6);
  final coneWhite = pbr(0.95, 0.95, 0.95, rough: 0.6);
  final routeGlow = PhysicallyBasedMaterial()
    ..baseColorFactor = vm.Vector4(0.1, 0.6, 1, 1)
    ..emissiveFactor = vm.Vector4(0.2, 1.2, 3, 1)
    ..depthLayer = 5;
  final goal = PhysicallyBasedMaterial()
    ..baseColorFactor = vm.Vector4(0.1, 1, 0.3, 1)
    ..emissiveFactor = vm.Vector4(0.3, 3, 0.6, 1)
    ..depthLayer = 5;

  // Traffic light bulbs.
  final redOn = pbr(1, 0.05, 0.03, rough: 0.2)
    ..emissiveFactor = vm.Vector4(14, 0.6, 0.3, 1);
  final redOff = pbr(0.18, 0.02, 0.02, rough: 0.2);
  final amberOn = pbr(1, 0.6, 0.05, rough: 0.2)
    ..emissiveFactor = vm.Vector4(12, 6, 0.4, 1);
  final amberOff = pbr(0.2, 0.12, 0.02, rough: 0.2);
  final greenOn = pbr(0.05, 1, 0.3, rough: 0.2)
    ..emissiveFactor = vm.Vector4(0.5, 12, 3, 1);
  final greenOff = pbr(0.02, 0.15, 0.06, rough: 0.2);

  void _windowTexture() {
    // One storey (3.1 m) by 3.5 m of facade: plaster with a window.
    const w = 64, h = 64;
    final px = Uint8List(w * h * 4);
    final r = math.Random(3);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final u = x / w, v = y / h;
        var c = 0.92 + (r.nextDouble() - 0.5) * 0.05;
        final win = u > 0.28 && u < 0.72 && v > 0.25 && v < 0.68;
        final frame = u > 0.25 && u < 0.75 && v > 0.22 && v < 0.71;
        if (frame && !win) c = 0.75;
        if (win) c = 0.13 + (v - 0.25) * 0.15;
        if (v > 0.95) c *= 0.8; // slab line
        final i = (y * w + x) * 4;
        final b = (c.clamp(0.0, 1.0) * 255).round();
        px[i] = b;
        px[i + 1] = b;
        px[i + 2] = win ? (b * 1.25).clamp(0, 255).round() : b;
        px[i + 3] = 255;
      }
    }
    walls.baseColorTexture = Texture2D.fromPixels(px, w, h);
  }
}

/// One traffic light head; bulbs swap materials.
class LightHead {
  LightHead(this.node, this.group);
  final int node;
  final int group;
  final List<MeshPrimitive> red = [], amber = [], green = [];
  int shown = -1;
}

/// Traffic-light controller for one junction: two groups take turns.
class Junction {
  Junction(this.node, this.offset);
  final int node;
  final double offset;
  final Map<int, int> groupOfEdge = {};
  final List<LightHead> heads = [];

  static const green = 13.0, amber = 3.0, allRed = 2.0;
  static const cycle = 2 * (green + amber + allRed);

  /// 0 = red, 1 = amber, 2 = green for [group] at time [t].
  int state(int group, double t) {
    var p = (t + offset) % cycle;
    if (group == 1) p = (p + cycle / 2) % cycle;
    if (p < green) return 2;
    if (p < green + amber) return 1;
    return 0;
  }

  int stateFor(Edge e, double t) => state(groupOfEdge[e.id] ?? 0, t);
}

/// Builds the static city scene and owns its traffic lights.
class CityWorld {
  CityWorld(this.map, this.m, this.signs);
  final CityMap map;
  final DriveMaterials m;
  final SignTextures signs;
  final Node root = Node(name: 'city');
  final Map<int, Junction> junctions = {};

  /// Distance from a junction node to its stop line, per node.
  final Map<int, double> junctionRadius = {};

  static const chunk = 260.0;

  Future<void> build() async {
    await signs.prepare([
      Sign.stop,
      Sign.giveWay,
      Sign.noEntry,
      Sign.roundaboutMandatory,
      Sign.speed30,
      Sign.speed50,
    ]);
    for (var n = 0; n < map.nodes.length; n++) {
      final es = map.incident[n];
      if (es == null) continue;
      var r = 0.0;
      for (final e in es) {
        r = math.max(r, e.width / 2);
      }
      junctionRadius[n] = es.length >= 3 ? r + 1.5 : r;
    }
    _ground();
    _roads();
    _buildings();
    _trees();
    _controls();
  }

  double stopLineDistance(int node) => junctionRadius[node] ?? 4;

  void _ground() {
    final c = (map.boundsMin + map.boundsMax) * 0.5;
    final size = map.boundsMax - map.boundsMin;
    root.add(
      Node(
        mesh: Mesh(
          PlaneGeometry(width: size.x + 2400, depth: size.y + 2400),
          m.ground,
        ),
      )..position = vm.Vector3(c.x, 0, c.y),
    );
    final byKind = <String, MeshAcc>{};
    for (final a in map.areas) {
      byKind.putIfAbsent(a.kind, MeshAcc.new).flatPoly(a.ring, a.tris, 0);
    }
    final sea = map.sea;
    if (sea != null) byKind.putIfAbsent('water', MeshAcc.new).flatPoly(sea.ring, sea.tris, 0);
    for (final e in byKind.entries) {
      final mat = switch (e.key) {
        'grass' => m.grass,
        'park' => m.park,
        'pitch' => m.pitch,
        'sand' => m.sandArea,
        'water' || 'pool' => m.water,
        _ => m.lot,
      };
      final g = e.value.build();
      if (g != null) root.add(Node(mesh: Mesh(g, mat)));
    }
    final rails = MeshAcc();
    for (final r in map.rails) {
      _ribbon(rails, r, 2.6, 0);
    }
    final g = rails.build();
    if (g != null) root.add(Node(mesh: Mesh(g, m.rail)));
  }

  /// Ribbon of [width] along polyline [pts] (miter joints, clamped).
  static void _ribbon(MeshAcc acc, List<vm.Vector2> pts, double width, double y) {
    if (pts.length < 2) return;
    final h = width / 2;
    final left = <vm.Vector2>[], right = <vm.Vector2>[];
    for (var i = 0; i < pts.length; i++) {
      final d0 = i > 0 ? (pts[i] - pts[i - 1]).normalized() : null;
      final d1 = i < pts.length - 1 ? (pts[i + 1] - pts[i]).normalized() : null;
      var d = (d0 ?? d1!) + (d1 ?? d0!);
      if (d.length2 < 1e-6) d = d0 ?? d1!;
      d.normalize();
      final n = vm.Vector2(d.y, -d.x); // right of travel
      final ref = d1 ?? d0!;
      final cosA = n.dot(vm.Vector2(ref.y, -ref.x)).abs().clamp(0.5, 1.0);
      right.add(pts[i] + n * (h / cosA));
      left.add(pts[i] - n * (h / cosA));
    }
    for (var i = 1; i < pts.length; i++) {
      acc.flatQuad(left[i - 1], right[i - 1], right[i], left[i], y, uScale: 0.25, vScale: 0.25);
    }
  }

  int _chunkKey(vm.Vector2 p) {
    final cx = (p.x / chunk).floor(), cz = (p.y / chunk).floor();
    return (cx + 100) * 1000 + cz + 100;
  }

  void _roads() {
    final asphalt = <int, MeshAcc>{};
    final sand = <int, MeshAcc>{};
    final paint = <int, MeshAcc>{};
    for (final e in map.edges) {
      final k = _chunkKey(e.at(e.length / 2));
      final acc = (e.sand ? sand : asphalt).putIfAbsent(k, MeshAcc.new);
      _ribbon(acc, e.pts, e.width, 0);
      if (e.twoWay && e.rank >= 2 && !e.sand && e.length > 12) {
        // Dashed centre line, kept clear of the junction areas.
        final p = paint.putIfAbsent(k, MeshAcc.new);
        final ra = stopLineDistance(e.a) + 1, rb = stopLineDistance(e.b) + 1;
        for (var s = ra; s + 3 < e.length - rb; s += 9) {
          final a = e.at(s), b = e.at(s + 3);
          _ribbon(p, [a, b], 0.14, 0);
        }
      }
    }
    // Junction and dead-end caps.
    for (var n = 0; n < map.nodes.length; n++) {
      final es = map.incident[n];
      if (es == null) continue;
      final anyAsphalt = es.any((e) => !e.sand);
      var r = 0.0;
      for (final e in es) {
        r = math.max(r, e.width / 2);
      }
      final pos = map.nodes[n];
      (anyAsphalt ? asphalt : sand)
          .putIfAbsent(_chunkKey(pos), MeshAcc.new)
          .disc(pos, r * (es.length >= 3 ? 1.15 : 1.0), 0);
    }
    for (final (accs, mat) in [(asphalt, m.asphalt), (sand, m.sandRoad), (paint, m.paint)]) {
      for (final acc in accs.values) {
        final g = acc.build();
        if (g != null) root.add(Node(mesh: Mesh(g, mat)));
      }
    }
  }

  static const _wallColors = <(double, double, double)>[
    (0.95, 0.93, 0.88),
    (0.93, 0.86, 0.68),
    (0.88, 0.72, 0.55),
    (0.75, 0.83, 0.9),
    (0.95, 0.78, 0.7),
    (0.8, 0.88, 0.75),
    (0.85, 0.65, 0.45),
    (0.97, 0.97, 0.97),
  ];

  void _buildings() {
    final walls = <int, MeshAcc>{};
    final roofs = <int, MeshAcc>{};
    final rng = math.Random(11);
    for (final b in map.buildings) {
      final k = _chunkKey(b.centre);
      final w = walls.putIfAbsent(k, MeshAcc.new);
      final rf = roofs.putIfAbsent(k, MeshAcc.new);
      final wc = switch (b.style) {
        5 => (0.95, 0.9, 0.6), // schools: yellow
        7 => (0.98, 0.98, 0.96), // churches: white
        8 => (0.95, 0.95, 0.95),
        6 => (0.7, 0.72, 0.74), // industrial
        _ => _wallColors[rng.nextInt(_wallColors.length)],
      };
      w.color(wc.$1, wc.$2, wc.$3);
      final h = b.height;
      final ring = b.ring;
      // Signed area: > 0 means counter-clockwise with x east, z north.
      var area = 0.0;
      for (var i = 0; i < ring.length; i++) {
        final p = ring[i], q = ring[(i + 1) % ring.length];
        area += p.x * q.y - q.x * p.y;
      }
      final ccw = area > 0;
      for (var i = 0; i < ring.length; i++) {
        final p = ring[i], q = ring[(i + 1) % ring.length];
        final d = q - p;
        final len = d.length;
        if (len < 0.05) continue;
        // Outward normal: right of travel for a CCW ring.
        var nx = d.y / len, nz = -d.x / len;
        if (!ccw) {
          nx = -nx;
          nz = -nz;
        }
        final u1 = len / 3.5, vTop = 0.0, vBot = h / 3.1;
        final a = w.vert(p.x, 0, p.y, nx, 0, nz, 0, vBot);
        final bq = w.vert(q.x, 0, q.y, nx, 0, nz, u1, vBot);
        final c = w.vert(q.x, h, q.y, nx, 0, nz, u1, vTop);
        final dd = w.vert(p.x, h, p.y, nx, 0, nz, 0, vTop);
        // Front face must point along the outward normal.
        final cross = _crossDir(p, q, h);
        if (cross.$1 * nx + cross.$2 * nz > 0) {
          w
            ..tri(a, bq, c)
            ..tri(a, c, dd);
        } else {
          w
            ..tri(a, c, bq)
            ..tri(a, dd, c);
        }
      }
      final rc = switch (rng.nextInt(5)) {
        0 => (0.55, 0.3, 0.22), // rusty tin
        1 => (0.6, 0.62, 0.64), // galvanised
        2 => (0.45, 0.2, 0.15), // tiles
        _ => (0.66, 0.64, 0.6), // concrete slab
      };
      rf
        ..color(rc.$1, rc.$2, rc.$3)
        ..flatPoly(ring, b.tris, h, uvScale: 0);
    }
    for (final acc in walls.values) {
      final g = acc.build();
      if (g != null) root.add(Node(mesh: Mesh(g, m.walls)));
    }
    for (final acc in roofs.values) {
      final g = acc.build();
      if (g != null) root.add(Node(mesh: Mesh(g, m.roofs)));
    }
  }

  /// Horizontal part of (q - p) x (top - p) for the quad p, q, q+h, p+h.
  static (double, double) _crossDir(vm.Vector2 p, vm.Vector2 q, double h) {
    final bx = q.x - p.x, bz = q.y - p.y;
    final cx = q.x - p.x, cy = h, cz = q.y - p.y;
    // (bx, 0, bz) x (cx, cy, cz)
    return (0 * cz - bz * cy, bx * cy - 0 * cx);
  }

  void _trees() {
    final trunkGeo = CylinderGeometry(
      bottomRadius: 0.18,
      topRadius: 0.13,
      height: 1,
      radialSegments: 6,
    );
    final crownGeo = IcosphereGeometry(radius: 1);
    final palmTrunks = InstancedMesh(geometry: trunkGeo, material: m.trunk, cullInstances: true);
    final palmCrowns = InstancedMesh(geometry: crownGeo, material: m.palm, cullInstances: true);
    final trunks = InstancedMesh(geometry: trunkGeo, material: m.trunk, cullInstances: true);
    final crowns = InstancedMesh(geometry: crownGeo, material: m.leafy, cullInstances: true);
    final rng = math.Random(5);
    for (final t in map.trees) {
      final near = map.nearestEdge(t);
      if (near != null && near.dist < near.edge.width / 2 + 1.2) continue;
      var inside = false;
      for (final b in map.buildingsNear(t)) {
        if (t.x > b.min.x && t.x < b.max.x && t.y > b.min.y && t.y < b.max.y) {
          inside = true;
          break;
        }
      }
      if (inside) continue;
      final s = 0.8 + rng.nextDouble() * 0.5;
      if (rng.nextDouble() < 0.45) {
        final h = 7 + rng.nextDouble() * 5;
        palmTrunks.addInstance(
          vm.Matrix4.compose(vm.Vector3(t.x, h / 2, t.y), vm.Quaternion.identity(), vm.Vector3(s, h, s)),
        );
        palmCrowns.addInstance(
          vm.Matrix4.compose(vm.Vector3(t.x, h, t.y), vm.Quaternion.identity(), vm.Vector3(2.6 * s, 0.7 * s, 2.6 * s)),
        );
      } else {
        trunks.addInstance(
          vm.Matrix4.compose(vm.Vector3(t.x, 1.4, t.y), vm.Quaternion.identity(), vm.Vector3(s * 1.4, 2.8, s * 1.4)),
        );
        crowns.addInstance(
          vm.Matrix4.compose(vm.Vector3(t.x, 3.8 * s, t.y), vm.Quaternion.identity(), vm.Vector3(2.8 * s, 2.2 * s, 2.8 * s)),
          color: vm.Vector4(0.8 + rng.nextDouble() * 0.4, 0.85 + rng.nextDouble() * 0.3, 0.8, 1),
        );
      }
    }
    for (final im in [palmTrunks, palmCrowns, trunks, crowns]) {
      root.add(Node()..addComponent(InstancedMeshComponent(im)));
    }
  }

  // ----------------------------------------------------- lights and signs

  late final _poleGeo = CylinderGeometry(bottomRadius: 0.07, topRadius: 0.07, height: 1, radialSegments: 8);
  late final _headGeo = CuboidGeometry(vm.Vector3(0.36, 1.0, 0.25));
  late final _bulbGeo = CylinderGeometry(bottomRadius: 0.12, topRadius: 0.12, height: 0.06, radialSegments: 12);
  late final _signGeo = signQuad(0.8);
  final _toFront = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), math.pi / 2);

  /// Position of the stop line for traffic arriving at [node] on [e], and
  /// the arrival direction.
  ({vm.Vector2 pos, vm.Vector2 dir, double s}) approach(Edge e, int node) {
    final d = math.min(stopLineDistance(node), e.length * 0.45);
    final s = node == e.b ? e.length - d : d;
    final dir = node == e.b ? e.dirAt(s) : -e.dirAt(s);
    return (pos: e.at(s), dir: dir, s: s);
  }

  /// Right-hand lane centre offset for an edge.
  static double laneOffset(Edge e) => e.oneWay ? 0 : e.width / 4;

  void _controls() {
    final paint = MeshAcc();
    final rng = math.Random(9);
    for (final n in map.lightNodes) {
      final es = map.incident[n] ?? const <Edge>[];
      if (es.length < 2) continue;
      final j = Junction(n, rng.nextDouble() * Junction.cycle);
      // Group approaches by axis: the biggest road and whatever runs
      // roughly opposite to it share a phase.
      final sorted = [...es]..sort((a, b) => b.rank.compareTo(a.rank));
      final ref = map.arriveDir(sorted.first, n);
      for (final e in es) {
        final d = map.arriveDir(e, n);
        j.groupOfEdge[e.id] = d.dot(ref).abs() > 0.6 ? 0 : 1;
      }
      junctions[n] = j;
      for (final e in es) {
        if (e.oneWay && e.a == n) continue; // nobody arrives on this one
        final ap = approach(e, n);
        final right = vm.Vector2(ap.dir.y, -ap.dir.x);
        final at = ap.pos + right * (e.width / 2 + 0.6);
        final head = LightHead(n, j.groupOfEdge[e.id]!);
        final node = Node()
          ..position = vm.Vector3(at.x, 0, at.y)
          ..rotation = facing(-ap.dir);
        node
          ..add(Node(mesh: Mesh(_poleGeo, m.pole))
            ..position = vm.Vector3(0, 1.6, 0)
            ..scale = vm.Vector3(1, 3.2, 1))
          ..add(Node(mesh: Mesh(_headGeo, m.darkBox))..position = vm.Vector3(0, 3.6, 0));
        for (final (y, list, mat) in [
          (3.92, head.red, m.redOff),
          (3.6, head.amber, m.amberOff),
          (3.28, head.green, m.greenOff),
        ]) {
          final mesh = Mesh(_bulbGeo, mat);
          list.add(mesh.primitives.first);
          node.add(Node(mesh: mesh)
            ..position = vm.Vector3(0, y, 0.14)
            ..rotation = _toFront);
        }
        j.heads.add(head);
        root.add(node);
        _stopLine(paint, e, ap, dashed: false);
      }
    }
    for (final e in map.edges) {
      for (final n in [e.a, e.b]) {
        final c = map.control(e, n);
        if (c != Control.stop && c != Control.giveWay && c != Control.roundabout) continue;
        if (e.oneWay && e.a == n) continue;
        final ap = approach(e, n);
        _sign(e, ap, c == Control.stop ? Sign.stop : Sign.giveWay);
        if (c == Control.roundabout) _sign(e, ap, Sign.roundaboutMandatory, up: 0.9);
        _stopLine(paint, e, ap, dashed: c != Control.stop);
      }
      // No-entry at the far end of one-way streets.
      if (e.oneWay && !e.roundabout && e.drivable && e.length > 20) {
        final s = e.length - math.min(stopLineDistance(e.b), e.length * 0.4);
        final dir = -e.dirAt(s);
        _sign(e, (pos: e.at(s), dir: dir, s: s), Sign.noEntry);
      }
    }
    final g = paint.build();
    if (g != null) root.add(Node(mesh: Mesh(g, m.paint)));
  }

  void _sign(Edge e, ({vm.Vector2 pos, vm.Vector2 dir, double s}) ap, Sign sign, {double up = 0}) {
    final right = vm.Vector2(ap.dir.y, -ap.dir.x);
    final at = ap.pos + right * (e.width / 2 + 0.7);
    root.add(
      Node()
        ..position = vm.Vector3(at.x, 0, at.y)
        ..rotation = facing(-ap.dir)
        ..add(Node(mesh: Mesh(_poleGeo, m.pole))
          ..position = vm.Vector3(0, 1.1 + up / 2, -0.03)
          ..scale = vm.Vector3(0.7, 2.2 + up, 0.7))
        ..add(Node(mesh: Mesh(_signGeo, signs.material(sign)))..position = vm.Vector3(0, 2.2 + up, 0.02)),
    );
  }

  void _stopLine(MeshAcc acc, Edge e, ({vm.Vector2 pos, vm.Vector2 dir, double s}) ap, {required bool dashed}) {
    final right = vm.Vector2(ap.dir.y, -ap.dir.x);
    final from = e.oneWay ? -e.width / 2 + 0.3 : 0.1;
    final to = e.width / 2 - 0.3;
    if (to <= from) return;
    final step = dashed ? 0.9 : to - from;
    for (var o = from; o < to - 0.05; o += step) {
      final o2 = math.min(to, o + (dashed ? 0.5 : step));
      final a = ap.pos + right * o, b = ap.pos + right * o2;
      _ribbon(acc, [a, b], dashed ? 0.3 : 0.45, 0);
    }
  }

  /// Updates the light bulbs at time [t].
  void updateLights(double t) {
    for (final j in junctions.values) {
      for (final h in j.heads) {
        final s = j.state(h.group, t);
        if (s == h.shown) continue;
        h.shown = s;
        for (final p in h.red) {
          p.material = s == 0 ? m.redOn : m.redOff;
        }
        for (final p in h.amber) {
          p.material = s == 1 ? m.amberOn : m.amberOff;
        }
        for (final p in h.green) {
          p.material = s == 2 ? m.greenOn : m.greenOff;
        }
      }
    }
  }
}
