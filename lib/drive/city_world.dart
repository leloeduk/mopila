import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../exam/road_signs.dart';
import '../services/agences.dart';
import 'city_map.dart';
import 'glb_models.dart';
import 'labels.dart';
import 'ground.dart';
import 'mesh_acc.dart';
import 'gpu_queue.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;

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

  /// Bare laterite: the ground of Dolisie, "la ville rouge" of the Niari,
  /// whose earth is red-ochre, terracotta (assets/textures/piste_laterite.jpg).
  final lateriteGround = pbr(1, 1, 1, rough: 1);
  final asphalt = pbr(0.11, 0.11, 0.12, rough: 0.9, layer: 3);
  final sandRoad = pbr(0.5, 0.42, 0.3, rough: 1, layer: 2);
  final paint = pbr(0.97, 0.97, 0.95, rough: 0.55, layer: 4);
  final yellow = pbr(0.95, 0.72, 0.1, rough: 0.6, layer: 4);
  final rail = pbr(0.3, 0.25, 0.22, rough: 1, layer: 2);
  final grass = pbr(0.2, 0.38, 0.12, rough: 1, layer: 1);
  final park = pbr(0.14, 0.32, 0.1, rough: 1, layer: 1);
  final pitch = pbr(0.18, 0.45, 0.15, rough: 1, layer: 1);
  final sandArea = pbr(0.82, 0.74, 0.58, rough: 1, layer: 1);
  final lot = pbr(0.42, 0.4, 0.37, rough: 1, layer: 1);
  final water = pbr(0.03, 0.16, 0.25, rough: 0.08, metal: 0.1, layer: 1);
  final walls = pbr(1, 1, 1, rough: 0.9);

  /// Untextured parts coloured per vertex: awnings, balconies, parapets,
  /// gables, plinths, water tanks.
  final solid = pbr(1, 1, 1, rough: 0.8);

  /// Facades with a ground floor and upper storeys (assets/textures/facade_*.jpg):
  /// house, two shop rows, flats, colonial. See [facadeBay] for their width.
  final facades = [for (var i = 0; i < 5; i++) pbr(1, 1, 1, rough: 0.9)];
  static const facadeNames = [
    'facade_maison',
    'facade_boutique',
    'facade_boutique2',
    'facade_immeuble',
    'facade_colonial',
  ];

  /// Metres of wall one texture width covers (shops: two 3.5 m units).
  static const facadeBay = [3.5, 7.0, 7.0, 3.5, 3.5];
  bool facadesReady = false;
  final roofs = pbr(1, 1, 1, rough: 0.7, metal: 0.2);
  final pole = pbr(0.35, 0.36, 0.38, rough: 0.4, metal: 0.8);
  final darkBox = pbr(0.04, 0.04, 0.045, rough: 0.5);
  final trunk = pbr(0.33, 0.24, 0.15, rough: 1);
  final palm = pbr(0.12, 0.3, 0.08, rough: 0.9);
  final leafy = pbr(0.1, 0.24, 0.07, rough: 0.9);
  final concrete = pbr(0.62, 0.6, 0.56, rough: 0.9);

  /// Top of the boulevards' central reservations: light paving, no grass.
  final median = pbr(0.7, 0.68, 0.63, rough: 0.9, layer: 1);

  /// Red-and-white curb blocks of the roundabout islands
  /// (assets/textures/bordure_rouge_blanc.png, 2 m per texture width).
  final curb = pbr(0.85, 0.84, 0.8, rough: 0.8);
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

  /// Textures of the city (assets/textures; sources and licences in
  /// assets/ASSET_LICENSES.md): sandy ground and laterite tracks as in
  /// Pointe-Noire, asphalt, corrugated tin roofs, plastered facades. They
  /// are pre-levelled so the factors stay white; walls and roofs keep their
  /// per-building vertex colours on top. Without them, the flat colours
  /// above remain.
  Future<void> loadTextures() async {
    const dir = 'assets/textures/';
    const names = [
      'asphalte', 'piste_laterite', 'sol_sable', 'plage', 'herbe', 'parc', //
      'terrain_sport', 'paves', 'ocean', 'facade', 'toit_tole',
    ];
    final List<Texture2D> t;
    try {
      t = await Future.wait([
        for (final n in names) GpuQueue.run(() => Texture2D.fromAsset('$dir$n.jpg'), urgent: true),
      ]);
    } catch (e) {
      debugPrint('City textures not loaded: $e');
      return;
    }
    final white = vm.Vector4(1, 1, 1, 1);
    for (final (mat, tex) in [
      (asphalt, t[0]),
      (sandRoad, t[1]),
      (ground, t[2]),
      (lateriteGround, t[1]),
      (sandArea, t[3]),
      (grass, t[4]),
      (park, t[5]),
      (pitch, t[6]),
      (lot, t[7]),
      (water, t[8]),
      (walls, t[9]),
      (roofs, t[10]),
    ]) {
      mat
        ..baseColorTexture = tex
        ..baseColorFactor = white;
    }
    water.baseColorFactor = vm.Vector4(0.9, 0.95, 1, 1);
    // Dolisie's bare earth: the laterite texture pushed toward the red ochre
    // that gives the town its name of "ville rouge" (terracotta, ~#B5532E).
    lateriteGround.baseColorFactor = vm.Vector4(1.12, 0.62, 0.45, 1);
    // Fresh black bitumen, so the white markings stand out.
    asphalt
      ..baseColorFactor = vm.Vector4(0.38, 0.38, 0.4, 1)
      ..roughnessFactor = 0.85;
    median
      ..baseColorTexture = t[7]
      ..baseColorFactor = vm.Vector4(1.15, 1.12, 1.08, 1);
    try {
      curb
        ..baseColorTexture = await Texture2D.fromAsset(
          '${dir}bordure_rouge_blanc.png',
        )
        ..baseColorFactor = white;
    } catch (e) {
      debugPrint('Curb texture not loaded (plain curb kept): $e');
    }
    try {
      final f = await Future.wait([
        for (final n in facadeNames) Texture2D.fromAsset('$dir$n.jpg'),
      ]);
      for (var i = 0; i < f.length; i++) {
        facades[i]
          ..baseColorTexture = f[i]
          ..baseColorFactor = white;
      }
      facadesReady = true;
    } catch (e) {
      debugPrint('Facade textures not loaded (plain walls kept): $e');
    }
  }

  /// [src] for a [PlaneGeometry] of [w]×[d] m (its UVs span 0..1), with the
  /// texture repeated every [tile] m.
  PhysicallyBasedMaterial plane(
    PhysicallyBasedMaterial src,
    double w,
    double d, {
    double tile = 8,
  }) {
    if (src.baseColorTexture == null) return src;
    return PhysicallyBasedMaterial()
      ..baseColorTexture = src.baseColorTexture
      ..baseColorFactor = src.baseColorFactor
      ..roughnessFactor = src.roughnessFactor
      ..metallicFactor = src.metallicFactor
      ..depthLayer = src.depthLayer
      ..baseColorTextureTransform = TextureTransform(
        scale: vm.Vector2(w / tile, d / tile),
      );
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
  CityWorld(this.map, this.m, this.signs, {this.agences = const []});

  /// Stations placed by an administrator on this city ([AgenceService]).
  final List<AgencePlace> agences;
  final CityMap map;
  final DriveMaterials m;
  final SignTextures signs;
  final Node root = Node(name: 'city');
  final Map<int, Junction> junctions = {};

  /// Distance from a junction node to its stop line, per node.
  final Map<int, double> junctionRadius = {};

  /// The city is built in square tiles around the car: [tileSize] m (the
  /// map's own tiles for a whole city), within [keepRadius] m; tiles past
  /// [dropRadius] m are removed. Roads, signs, lights, buildings and trees
  /// live in the tiles; the ground, areas, sea and rails are built once.
  late final double tileSize = map.tiled ? map.tileSize : 400.0;
  /// Phones (fast graphics): build a smaller ring of tiles around the car;
  /// set by the game before the city is built.
  static bool lite = false;
  static double get keepRadius => lite ? 450.0 : 650.0;
  static double get dropRadius => lite ? 650.0 : 900.0;

  final Map<int, _Tile> _tiles = {};
  final Set<int> _loading = {};
  final Map<int, List<Edge>> _edgesOf = {};
  final Map<int, List<int>> _nodesOf = {};
  final Map<int, List<Building>> _buildingsOf = {}; // maps that are not tiled
  final Map<int, List<vm.Vector2>> _treesOf = {};
  final Map<int, List<Poi>> _poisOf = {};
  final labels = LabelTextures();
  bool _disposed = false;

  static int _key(int ix, int iz) => (ix + 5000) * 10000 + (iz + 5000);
  int _keyAt(vm.Vector2 p) =>
      _key((p.x / tileSize).floor(), (p.y / tileSize).floor());

  // ------------------------------------------------ solid props (collisions)

  /// Poles, trees, lamps and billboard legs, on a 16 m grid: the vehicle
  /// stops against them. Keyed by position so a rebuilt tile does not add
  /// them twice.
  final Map<int, Map<int, (vm.Vector2, double)>> _props = {};
  static const _propCell = 16.0;
  static int _cell(double x, double z) =>
      ((x / _propCell).floor() + 20000) * 40000 +
      (z / _propCell).floor() +
      20000;

  void addProp(vm.Vector2 p, double radius) {
    final id = (p.x * 10).round() * 100003 + (p.y * 10).round();
    (_props[_cell(p.x, p.y)] ??= {})[id] = (p.clone(), radius);
  }

  /// Props in the cells around [p].
  Iterable<(vm.Vector2, double)> propsNear(vm.Vector2 p) sync* {
    final cx = (p.x / _propCell).floor(), cz = (p.y / _propCell).floor();
    for (var dx = -1; dx <= 1; dx++) {
      for (var dz = -1; dz <= 1; dz++) {
        final c = _props[(cx + dx + 20000) * 40000 + cz + dz + 20000];
        if (c != null) yield* c.values;
      }
    }
  }

  /// Whether [p] lies on a carriageway (or within [margin] m of one): signs
  /// and poles must never stand there.
  bool onRoad(vm.Vector2 p, {double margin = 0.3}) {
    final seen = <int>{};
    for (final e in map.edgesNear(p, 30)) {
      if (e.project(p).dist < e.width / 2 + margin) return true;
      // Junction caps are a little wider than the roads meeting there.
      for (final n in [e.a, e.b]) {
        if (!seen.add(n)) continue;
        final es = map.incident[n] ?? const <Edge>[];
        if (es.length < 3) continue;
        var r = 0.0;
        for (final x in es) {
          r = math.max(r, x.width / 2);
        }
        if ((map.nodes[n] - p).length < r * 1.15 + margin) return true;
      }
    }
    return false;
  }

  /// How far [p] sits inside a drivable carriageway (0 when it is off every
  /// road), and the direction that leads out of it the shortest way.
  ({double depth, vm.Vector2 out}) _roadDepth(
    vm.Vector2 p, {
    double margin = 0.4,
  }) {
    var depth = 0.0;
    var out = vm.Vector2.zero();
    for (final e in map.edgesNear(p, 30)) {
      if (!e.drivable) continue;
      final pr = e.project(p);
      final d = e.width / 2 + margin - pr.dist;
      if (d <= depth) continue;
      final o = p - e.at(pr.s);
      if (o.length < 1e-3) {
        final t = e.dirAt(pr.s);
        o.setValues(t.y, -t.x);
      }
      depth = d;
      out = o..normalize();
    }
    return (depth: depth, out: out);
  }

  /// [b] kept clear of the roads: OpenStreetMap draws buildings against the
  /// road axis plus its nominal width, and the roads are drawn wider than
  /// that ([CityMap] widens them), so a front may stick into the carriageway.
  /// Corners that do are pushed back to the kerb; a building the road runs
  /// through (its middle, or most of it, on the roadway) is left out (null).
  Building? _clearOfRoads(Building b) {
    if (_roadDepth(b.centre, margin: 0).depth > 0) return null;
    final size = math.min(b.max.x - b.min.x, b.max.y - b.min.y);
    var moved = false;
    final ring = <vm.Vector2>[];
    for (final v in b.ring) {
      var p = v.clone();
      for (var i = 0; i < 3; i++) {
        final r = _roadDepth(p);
        if (r.depth <= 0) break;
        p += r.out * (r.depth + 0.05);
        moved = true;
      }
      // A corner pushed back by more than ~half the building: the road
      // crosses it, not just its front.
      if ((p - v).length > math.max(2.5, size * 0.45)) return null;
      ring.add(p);
    }
    // A road may also cross a side between two corners that are both clear.
    for (var i = 0; i < ring.length; i++) {
      final mid = (ring[i] + ring[(i + 1) % ring.length]) * 0.5;
      if (_roadDepth(mid, margin: 0).depth > 0.6) return null;
    }
    return moved ? Building(b.height, b.style, ring, b.tris) : b;
  }

  /// [at] moved off the roadway: pushed further along [out] (away from the
  /// road it belongs to) until it is clear, or null if no spot is clear.
  vm.Vector2? clearSpot(vm.Vector2 at, vm.Vector2 out) {
    for (final k in [0.0, 0.8, 1.6, 2.6, 3.8]) {
      final p = at + out * k;
      if (!onRoad(p)) return p;
    }
    return null;
  }

  /// Number of tiles currently built (for tests and the debug overlay).
  int get tileCount => _tiles.length;

  Future<void> build() async {
    await signs.prepare([
      Sign.stop,
      Sign.giveWay,
      Sign.priorityRight,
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
    _index();
    _junctions();
    _findGare();
    _gare();
    _monuments();
    _peage();
    _roundabouts();
    _port();
    await _lifebuoys();
    Ground.liftTree(root);
  }

  // ------------------------------------------------- roundabout islands

  /// Raised islands in the middle of the roundabouts, as in Pointe-Noire:
  /// red-and-white curb, grass on top, and the black obelisk on the one in
  /// front of the CFCO station. Each island is the largest circle that fits
  /// inside the ring road.
  void _roundabouts() {
    final ring = [
      for (final e in map.edges)
        if (e.roundabout) e,
    ];
    final byNode = <int, List<Edge>>{};
    for (final e in ring) {
      byNode.putIfAbsent(e.a, () => []).add(e);
      byNode.putIfAbsent(e.b, () => []).add(e);
    }
    final seen = <Edge>{};
    for (final start in ring) {
      if (seen.contains(start)) continue;
      final comp = <Edge>[];
      final stack = [start];
      while (stack.isNotEmpty) {
        final e = stack.removeLast();
        if (!seen.add(e)) continue;
        comp.add(e);
        stack
          ..addAll(byNode[e.a]!)
          ..addAll(byNode[e.b]!);
      }
      final pts = [for (final e in comp) ...e.pts];
      final c = vm.Vector2.zero();
      for (final p in pts) {
        c.add(p);
      }
      c.scale(1 / pts.length);
      var rMin = double.infinity, w = 0.0;
      for (final p in pts) {
        rMin = math.min(rMin, (p - c).length);
      }
      for (final e in comp) {
        w = math.max(w, e.width);
      }
      final r = rMin - w / 2 - 0.5;
      if (r >= 2.5) _island(c, r);
    }
  }

  void _island(vm.Vector2 c, double r) {
    const h = 0.42; // curb height (tall painted blocks, as in Pointe-Noire)
    final tex = m.curb.baseColorTexture;
    final curb = tex == null
        ? m.concrete
        : (PhysicallyBasedMaterial()
            ..baseColorTexture = tex
            ..roughnessFactor = 0.8
            ..metallicFactor = 0
            // One texture width = 2 m of curb (a red and a white block).
            ..baseColorTextureTransform = TextureTransform(
              scale: vm.Vector2((math.pi * r).roundToDouble(), 1),
            ));
    final island = Node(name: 'ilot')..position = vm.Vector3(c.x, 0, c.y);
    island
      ..add(
        Node(
          mesh: Mesh(
            CylinderGeometry(
              bottomRadius: r,
              topRadius: r,
              height: h,
              radialSegments: 48,
            ),
            curb,
          ),
        )..position = vm.Vector3(0, h / 2, 0),
      )
      ..add(
        Node(
          mesh: Mesh(
            CylinderGeometry(
              bottomRadius: r - 0.3,
              topRadius: r - 0.3,
              height: 0.04,
              radialSegments: 48,
            ),
            m.plane(m.park, 2 * r, 2 * r, tile: 4),
          ),
        )..position = vm.Vector3(0, h + 0.02, 0),
      );
    final obelisk = GlbModels.obelisk, gare = _gareAt;
    if (obelisk != null && gare != null && (c - gare).length < 120) {
      // The model's basin is 4.6 m wide in radius; shrink it on a small island.
      island.add(
        obelisk.clone()
          ..position = vm.Vector3(0, h + 0.04, 0)
          ..scale = vm.Vector3.all(math.min(1.0, (r - 0.4) / 4.6)),
      );
    }
    root.add(island);
  }

  // ------------------------------------------------------------ the port

  static bool _inside(List<vm.Vector2> ring, vm.Vector2 p) {
    var c = false;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final a = ring[i], b = ring[j];
      if ((a.y > p.y) != (b.y > p.y) &&
          p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x)
        c = !c;
    }
    return c;
  }

  static double _segDist(vm.Vector2 p, vm.Vector2 a, vm.Vector2 b) {
    final d = b - a;
    final l2 = d.length2;
    final t = l2 == 0 ? 0.0 : ((p - a).dot(d) / l2).clamp(0.0, 1.0);
    return (p - (a + d * t)).length;
  }

  /// Distance from [p] to the coastline (the sea polygon's edge).
  double _toSea(vm.Vector2 p) {
    final ring = map.sea?.ring;
    if (ring == null) return double.infinity;
    var best = double.infinity;
    for (var i = 0; i < ring.length; i++) {
      best = math.min(best, _segDist(p, ring[i], ring[(i + 1) % ring.length]));
    }
    return best;
  }

  /// The port (Port Autonome de Pointe-Noire): OSM port areas, or large
  /// industrial lots on the shore, get stacked containers, ship-to-shore
  /// gantry cranes on the quay and a container ship moored alongside.
  void _port() {
    if (map.sea == null) return;
    final ports = <AreaPoly>[];
    for (final a in map.areas) {
      if (a.kind == 'port') {
        ports.add(a);
      } else if (a.kind == 'lot') {
        var area = 0.0, near = 0;
        for (var i = 0; i < a.ring.length; i++) {
          final p = a.ring[i], q = a.ring[(i + 1) % a.ring.length];
          area += p.x * q.y - q.x * p.y;
          if (_toSea(p) < 120) near++;
        }
        if (area.abs() / 2 > 25000 && near >= a.ring.length * 0.25)
          ports.add(a);
      }
    }
    if (ports.isEmpty) return;
    final box = CuboidGeometry(vm.Vector3(12.2, 2.6, 2.45));
    final stacks = InstancedMesh(
      geometry: box,
      material: pbr(1, 1, 1, rough: 0.7),
      cullInstances: true,
    );
    const colours = [
      (0.75, 0.12, 0.08),
      (0.1, 0.3, 0.6),
      (0.85, 0.6, 0.1),
      (0.15, 0.45, 0.25), //
      (0.85, 0.85, 0.82),
      (0.5, 0.18, 0.1),
      (0.2, 0.55, 0.7),
      (0.55, 0.55, 0.58),
    ];
    final rng = math.Random(44);
    var count = 0;
    for (final a in ports) {
      var x0 = double.infinity,
          x1 = -double.infinity,
          z0 = double.infinity,
          z1 = -double.infinity;
      for (final p in a.ring) {
        x0 = math.min(x0, p.x);
        x1 = math.max(x1, p.x);
        z0 = math.min(z0, p.y);
        z1 = math.max(z1, p.y);
      }
      // Container yard: blocks of rows with aisles for the straddle carriers.
      // A big port keeps only part of its blocks, spread over the whole yard.
      var polyArea = 0.0;
      for (var i = 0; i < a.ring.length; i++) {
        final p = a.ring[i], q = a.ring[(i + 1) % a.ring.length];
        polyArea += p.x * q.y - q.x * p.y;
      }
      final keep = math.min(1.0, 1100 / (polyArea.abs() / 2 / (3.4 * 13.4)));
      for (var z = z0 + 10; z < z1 - 10 && count < 3000; z += 3.4) {
        final rz = ((z - z0) / 3.4).floor();
        if (rz % 7 == 6) continue;
        for (var x = x0 + 10; x < x1 - 10 && count < 3000; x += 13.4) {
          final rx = ((x - x0) / 13.4).floor();
          if (rx % 6 == 5) continue;
          final block = ((rx ~/ 6) * 73856093) ^ ((rz ~/ 7) * 19349663);
          if ((block.abs() % 1000) / 1000 >= keep) continue;
          final p = vm.Vector2(x, z);
          if (!_inside(a.ring, p) || _toSea(p) < 45) continue;
          final road = map.nearestEdge(p, radius: 14);
          if (road != null && road.dist < road.edge.width / 2 + 3) continue;
          if (_inBuilding(p, 1)) continue;
          final h = 1 + rng.nextInt(4);
          for (var k = 0; k < h; k++) {
            final c = colours[rng.nextInt(colours.length)];
            stacks.addInstance(
              vm.Matrix4.compose(
                vm.Vector3(x, 1.3 + k * 2.6, z),
                vm.Quaternion.identity(),
                vm.Vector3.all(1),
              ),
              color: vm.Vector4(c.$1, c.$2, c.$3, 1),
            );
            count++;
          }
        }
      }
      // Quay: the port's long edges on the water get cranes and a ship.
      final ring = a.ring;
      for (var i = 0; i < ring.length; i++) {
        final p = ring[i], q = ring[(i + 1) % ring.length];
        final len = (q - p).length;
        if (len < 90) continue;
        final mid = (p + q) * 0.5;
        if (_toSea(mid) > 25) continue;
        final d = (q - p) / len;
        var n = vm.Vector2(d.y, -d.x); // toward the sea
        if (_toSea(mid + n * 30) > _toSea(mid - n * 30)) n = -n;
        for (var s = 35.0; s < len - 35; s += 75) {
          root.add(_crane(p + d * s, n));
        }
        if (len > 200) root.add(_ship(mid + n * 38, d, rng));
      }
    }
    if (stacks.instanceCount > 0)
      root.add(
        Node(name: 'conteneurs')..addComponent(InstancedMeshComponent(stacks)),
      );
  }

  /// Ship-to-shore gantry crane: legs on the quay, boom over the water ([n]).
  Node _crane(vm.Vector2 at, vm.Vector2 n) {
    final steel = pbr(0.85, 0.22, 0.12, rough: 0.6);
    final white = pbr(0.92, 0.92, 0.9, rough: 0.6);
    Node part(
      double w,
      double h,
      double d,
      double x,
      double y,
      double z,
      PhysicallyBasedMaterial mat,
    ) =>
        Node(mesh: Mesh(CuboidGeometry(vm.Vector3(w, h, d)), mat))
          ..position = vm.Vector3(x, y, z);
    final node = Node(name: 'portique')
      ..position = vm.Vector3(at.x, 0, at.y)
      ..rotation = facing(n);
    for (final x in [-8.0, 8.0]) {
      for (final z in [-6.0, 8.0]) {
        node.add(part(1.2, 34, 1.2, x, 17, z, steel));
      }
      node.add(part(1, 1, 15, x, 12, 1, steel));
    }
    node
      // Boom reaching 45 m over the water and 15 m back over the quay.
      ..add(part(4, 2.4, 70, 0, 35, 20, steel))
      ..add(part(17.2, 1.6, 1.6, 0, 33.5, -6, steel))
      ..add(part(17.2, 1.6, 1.6, 0, 33.5, 8, steel))
      // Machinery house and the A-frame on top.
      ..add(part(7, 4, 9, 0, 38.2, -4, white))
      ..add(part(1, 14, 1, -3, 43, 2, steel))
      ..add(part(1, 14, 1, 3, 43, 2, steel))
      // Trolley, cables and spreader over the ship.
      ..add(part(4.5, 2, 4, 0, 33, 32, white))
      ..add(part(0.15, 14, 0.15, 0, 25, 32, m.darkBox))
      ..add(part(2.6, 0.6, 12.4, 0, 18, 32, steel));
    return node;
  }

  /// Container ship moored along [d], centred on [at].
  Node _ship(vm.Vector2 at, vm.Vector2 d, math.Random rng) {
    final hull = pbr(0.12, 0.16, 0.3, rough: 0.5);
    final red = pbr(0.55, 0.1, 0.08, rough: 0.6);
    final white = pbr(0.93, 0.93, 0.9, rough: 0.5);
    Node part(
      double w,
      double h,
      double dd,
      double x,
      double y,
      double z,
      PhysicallyBasedMaterial mat,
    ) =>
        Node(mesh: Mesh(CuboidGeometry(vm.Vector3(w, h, dd)), mat))
          ..position = vm.Vector3(x, y, z);
    final node = Node(name: 'navire')
      ..position = vm.Vector3(at.x, 0, at.y)
      ..rotation = facing(d)
      ..add(part(26, 4, 170, 0, -1, 0, red))
      ..add(part(26, 9, 170, 0, 5.5, 0, hull))
      ..add(part(20, 6, 22, 0, 6, 91, hull))
      // Bridge at the stern.
      ..add(part(24, 16, 12, 0, 18, -70, white))
      ..add(part(30, 2.5, 8, 0, 27, -70, white))
      ..add(part(4, 8, 4, 0, 30, -77, red));
    // Containers on deck, in bays.
    final deck = InstancedMesh(
      geometry: CuboidGeometry(vm.Vector3(2.45, 2.6, 12.2)),
      material: pbr(1, 1, 1, rough: 0.7),
    );
    const colours = [
      (0.75, 0.12, 0.08),
      (0.1, 0.3, 0.6),
      (0.85, 0.6, 0.1),
      (0.15, 0.45, 0.25),
      (0.85, 0.85, 0.82),
    ];
    for (var z = -55.0; z < 78; z += 13) {
      for (var x = -10.0; x <= 10.1; x += 2.5) {
        final h = 2 + rng.nextInt(4);
        for (var k = 0; k < h; k++) {
          final c = colours[rng.nextInt(colours.length)];
          deck.addInstance(
            vm.Matrix4.compose(
              vm.Vector3(x, 11.3 + k * 2.6, z),
              vm.Quaternion.identity(),
              vm.Vector3.all(1),
            ),
            color: vm.Vector4(c.$1, c.$2, c.$3, 1),
          );
        }
      }
    }
    node.add(Node()..addComponent(InstancedMeshComponent(deck)));
    return node;
  }

  // -------------------------------------------------------- street lamps

  /// Double-armed lamps along the main avenues of tile [k] (rank 3 and up),
  /// every 34 m, alternating sides on two-way roads, clear of junctions and
  /// buildings. Their arms reach over the road and the pavement.
  void _lampsOf(int k, Node into) {
    if (GlbModels.lampParts.isEmpty) return;
    final batches = GlbModels.batches(GlbModels.lampParts);
    var count = 0;
    for (final e in _edgesOf[k] ?? const <Edge>[]) {
      if (e.rank < 3 || e.sand || e.roundabout || e.length < 30) continue;
      final ra = stopLineDistance(e.a) + 6, rb = stopLineDistance(e.b) + 6;
      var side = 1.0;
      for (var s = ra; s < e.length - rb; s += 34) {
        final dir = e.dirAt(s);
        final right = vm.Vector2(dir.y, -dir.x);
        final at = e.at(s) + right * ((e.width / 2 + 1.3) * side);
        if (!e.oneWay) side = -side;
        if (_inBuilding(at, 0.6) || onRoad(at, margin: 0.2)) continue;
        addProp(at, 0.22);
        final t = vm.Matrix4.compose(
          vm.Vector3(at.x, Ground.atV(at), at.y),
          facing(dir),
          vm.Vector3.all(1),
        );
        for (final b in batches) {
          b.addInstance(t);
        }
        count++;
      }
    }
    if (count == 0) return;
    for (final b in batches) {
      into.add(
        Node(name: 'lampadaires')..addComponent(InstancedMeshComponent(b)),
      );
    }
  }

  // ---------------------------------------------------- landmark buildings

  /// The Blender building standing on [b]'s footprint, or null for an
  /// ordinary extruded block. Tall buildings get one (towers from 16 m,
  /// offices from 9 m when large and on a main road). The model is fitted
  /// to the footprint's oriented box, faces the nearest road and follows the
  /// OSM height. The pick hashes the footprint, so it never changes.
  /// Landmarks already put up (model, footprint centre).
  final List<(LandmarkFit, vm.Vector2)> _placed = [];

  Node? _landmark(Building b) {
    final models = GlbModels.landmarks;
    if (models.isEmpty || b.height < 9 || b.ring.length < 4) return null;
    // Oriented box along the longest wall.
    final ring = b.ring;
    var ax = vm.Vector2(1, 0), longest = 0.0;
    for (var i = 0; i < ring.length; i++) {
      final d = ring[(i + 1) % ring.length] - ring[i];
      if (d.length > longest) {
        longest = d.length;
        ax = d.normalized();
      }
    }
    final ay = vm.Vector2(-ax.y, ax.x);
    var u0 = double.infinity,
        u1 = -double.infinity,
        v0 = double.infinity,
        v1 = -double.infinity;
    for (final p in ring) {
      final u = p.dot(ax), v = p.dot(ay);
      u0 = math.min(u0, u);
      u1 = math.max(u1, u);
      v0 = math.min(v0, v);
      v1 = math.max(v1, v);
    }
    final lu = u1 - u0, lv = v1 - v0;
    final area = lu * lv;
    if (area < 220 || math.min(lu, lv) < 9) return null;
    final c = ax * ((u0 + u1) / 2) + ay * ((v0 + v1) / 2);
    final road = map.nearestEdge(c, drivableOnly: true, radius: 70);
    if (road == null) return null;
    final h = b.height;
    final mainRoad = road.edge.rank >= 3 && road.dist < 45;
    if (h < 16 && !(area > 650 && mainRoad)) return null;
    // Front axis: the box axis pointing most toward the road.
    final toRoad = road.edge.at(road.s) - c;
    final alongV = toRoad.dot(ay).abs() >= toRoad.dot(ax).abs();
    final front = alongV ? ay * toRoad.dot(ay).sign : ax * toRoad.dot(ax).sign;
    final width = alongV ? lu : lv, depth = alongV ? lv : lu;
    final ratio = width / depth;
    final fits = [
      for (final f in models.keys)
        if (h >= f.minH &&
            h <= f.maxH &&
            (!f.wide || ratio >= 1.35) &&
            (f.wide || ratio < 1.8))
          f,
    ];
    if (fits.isEmpty) return null;
    final hash =
        ((c.x * 7.13).round() * 73856093) ^ ((c.y * 3.71).round() * 19349663);
    var f = fits[hash.abs() % fits.length];
    // Pointe-Noire has one of each, not a forest of copies: the same model
    // at most once every 1.5 km, and never two landmarks side by side. A
    // footprint that already got one (its tile was rebuilt) keeps it.
    final again = _placed.where((p) => (p.$2 - c).length < 1).firstOrNull;
    if (again != null) {
      f = again.$1;
    } else {
      final free = [
        for (var i = 0; i < fits.length; i++)
          if (!_placed.any(
            (p) =>
                (p.$2 - c).length < 160 ||
                (identical(p.$1, fits[(hash.abs() + i) % fits.length]) &&
                    (p.$2 - c).length < 1500),
          ))
            fits[(hash.abs() + i) % fits.length],
      ];
      if (free.isEmpty) return null;
      f = free.first;
      _placed.add((f, c));
    }
    final sy = (h / f.body).clamp(0.6, 1.35);
    return Node(name: f.file)
      ..position = vm.Vector3(c.x, 0, c.y)
      ..rotation = facing(front.length2 > 0 ? front : vm.Vector2(0, 1))
      ..add(
        GlbModels.front(
          models[f]!.clone()
            ..scale = vm.Vector3(
              width * 0.97 / f.width,
              sy,
              depth * 0.97 / f.depth,
            ),
        ),
      );
  }

  /// Whether [p] (grown by [margin] m) falls in a building's bounding box.
  bool _inBuilding(vm.Vector2 p, double margin) {
    for (final b in map.buildingsNear(p)) {
      if (p.x > b.min.x - margin &&
          p.x < b.max.x + margin &&
          p.y > b.min.y - margin &&
          p.y < b.max.y + margin) {
        return true;
      }
    }
    return false;
  }

  // ------------------------------------------------------- CFCO station

  /// Where the generated CFCO station stands (Pointe-Noire only, when
  /// assets/models/gare_cfco.glb is there): just past the west end of the
  /// Boulevard du Général Charles de Gaulle, its front toward the boulevard.
  vm.Vector2? _gareAt, _gareDir;
  static const _gareClear = 32.0; // plain blocks hidden around it (m)

  void _findGare() {
    if (GlbModels.gare == null || !map.name.contains('Pointe-Noire')) return;
    vm.Vector2? west, next;
    for (final e in map.edges) {
      if (!(e.name ?? '').contains('Charles de Gaulle')) continue;
      final p = e.pts;
      for (var i = 0; i < p.length; i++) {
        if (west == null || p[i].x < west.x) {
          west = p[i];
          next = p[i == 0 ? 1 : i - 1];
        }
      }
    }
    if (west == null || next == null) return;
    final d = (next - west)..normalize();
    _gareDir = d;
    _gareAt = west - d * GareFit.setBack;
  }

  void _gare() {
    final at = _gareAt, d = _gareDir, model = GlbModels.gare;
    if (at == null || d == null || model == null) return;
    _clear.add((at: at, r: _gareClear));
    root.add(
      Node(name: 'gare-cfco')
        ..position = vm.Vector3(at.x, 0, at.y)
        ..rotation =
            facing(d) *
            vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), GareFit.yaw)
        ..add(
          GlbModels.front(
            model.clone()
              ..scale = vm.Vector3.all(GareFit.scale)
              ..position = vm.Vector3(0, GareFit.lift, 0),
          ),
        ),
    );
    _train(at);
  }

  /// A CFCO train (locomotive and three wagons) waiting on the tracks behind
  /// the station: on the rail line nearest to [gare], along a stretch long
  /// enough for the whole train.
  void _train(vm.Vector2 gare) {
    final model = GlbModels.train;
    if (model == null) return;
    const half = 28.5;
    (vm.Vector2, vm.Vector2)? best;
    var bestD = 260.0;
    for (final r in map.rails) {
      // Distance along the line of each point.
      final acc = <double>[0];
      for (var i = 1; i < r.length; i++) {
        acc.add(acc.last + (r[i] - r[i - 1]).length);
      }
      final total = acc.last;
      vm.Vector2 at(double s) {
        for (var i = 1; i < r.length; i++) {
          if (acc[i] >= s) {
            final t = (s - acc[i - 1]) / math.max(1e-6, acc[i] - acc[i - 1]);
            return r[i - 1] + (r[i] - r[i - 1]) * t;
          }
        }
        return r.last;
      }

      for (var s = half; s <= total - half; s += 10) {
        final c = at(s);
        final d = (c - gare).length;
        if (d >= bestD || d < 25) continue;
        final a = at(s - half), b = at(s + half);
        // Straight enough: the chord nearly as long as the train.
        if ((b - a).length < half * 1.9) continue;
        bestD = d;
        best = (c, (b - a)..normalize());
      }
    }
    if (best == null) return;
    final (c, dir) = best;
    root.add(
      Node(name: 'train-cfco')
        ..position = vm.Vector3(c.x, 0.15, c.y)
        ..rotation = facing(dir)
        ..add(GlbModels.front(model.clone())),
    );
  }

  // ------------------------------------------------- monuments et agences

  /// Zones kept clear of plain blocks: the places where a monument or a bus
  /// station now stands (centre, radius), filled before the tiles stream in.
  final _clear = <({vm.Vector2 at, double r})>[];

  bool _underClear(Building b) =>
      _clear.any((z) => (b.centre - z.at).length < z.r);

  /// The real monuments, placed by their OpenStreetMap coordinates when their
  /// model loaded: the Tour Nabemba in Brazzaville (its foot at 4°16'20"S
  /// 15°17'21"E), and the bus stations the map knows about.
  void _monuments() {
    // Real landmarks only stand on the real map, not on generated trip legs.
    final osm = map.attribution.contains('OpenStreetMap');
    final tower = GlbModels.tourNabemba;
    if (tower != null && osm && map.name.contains('Brazzaville')) {
      final at = map.toLocal(-4.27212, 15.2891);
      if (map.contains(at)) {
        var dir = vm.Vector2(-1, 0); // the boulevard along the river
        final near = map.nearestEdge(at, drivableOnly: true, radius: 90);
        if (near != null) {
          final d = near.edge.at(near.s) - at;
          if (d.length > 0.5) dir = d..normalize();
        }
        root.add(
          Node(name: 'tour-nabemba')
            ..position = vm.Vector3(at.x, 0, at.y)
            ..rotation = facing(dir)
            ..add(GlbModels.front(tower.clone())),
        );
        _clear.add((at: at, r: 22));
      }
    }
    _gares();
  }

  /// A bus station standing on each "bus_station" place of the map that names
  /// a line we have a model for (the Ocean du Nord agency in Pointe-Noire is
  /// OSM node 5558733323). The building is set back from the nearest road,
  /// its entrance toward it. In Brazzaville the coaches stop at the bus
  /// station by the CFCO railway station, which takes the Ocean frontage
  /// until the company's own address is known.
  void _gares() {
    // OSM cities, and the towns of the national roads (road_trip.dart).
    if (!map.attribution.contains('OpenStreetMap') &&
        map.attribution != 'Mopila')
      return;
    const setBack = 15.0;
    final brazzaville = map.name.contains('Brazzaville');
    for (final p in map.pois) {
      if (p.kind != 'bus_station') continue;
      final n = p.name.toLowerCase();
      var model = n.contains('nzoko')
          ? GlbModels.gareNzoko
          : (n.contains('océan') || n.contains('ocean'))
          ? GlbModels.gareOcean
          : null;
      if (model == null && map.attribution == 'Mopila') {
        model = GlbModels.gareNzoko ?? GlbModels.gareOcean;
      }
      if (model == null && brazzaville && n.contains('gare cfco')) {
        model = GlbModels.gareOcean;
      }
      if (model == null || !map.contains(p.pos)) continue;
      var at = p.pos;
      var dir = vm.Vector2(0, -1);
      if (map.attribution == 'Mopila') {
        // National-road legs: the station stands exactly behind its yard
        // (road_trip.dart), entrance toward the national road, never
        // snapped onto the yard lane.
        ({Edge edge, double s, double lateral, double dist})? road;
        for (final e in map.edgesNear(p.pos, 90)) {
          if (e.rank < 4) continue;
          final pr = e.project(p.pos);
          if (road == null || pr.dist < road.dist) road = (edge: e, s: pr.s, lateral: pr.lateral, dist: pr.dist);
        }
        if (road != null) dir = (road.edge.at(road.s) - at)..normalize();
        if (_clear.any((z) => (z.at - at).length < 40)) continue;
        _clear.add((at: at, r: 26));
        _addGare(model, at, dir, 'gare-routiere');
        continue;
      }
      final near = map.nearestEdge(p.pos, drivableOnly: true, radius: 80);
      if (near != null) {
        final e = near.edge;
        final along = e.dirAt(near.s);
        final right = vm.Vector2(along.y, -along.x);
        final side = near.lateral >= 0 ? 1.0 : -1.0;
        at = e.at(near.s) + right * (side * (e.width / 2 + setBack));
        dir = right * -side; // entrance toward the road
      }
      if (_clear.any((z) => (z.at - at).length < 40)) continue;
      _clear.add((at: at, r: 26)); // the model is 34 x 27 m
      _addGare(model, at, dir, 'gare-routiere');
    }
    // Stations placed by an administrator, where the map has none.
    for (final a in agences) {
      placeAgence(a);
    }
  }

  final Map<String, Node> _agenceNodes = {};

  void _addGare(Node model, vm.Vector2 at, vm.Vector2 dir, String name) {
    final n = Node(name: name)
      ..position = vm.Vector3(at.x, 0, at.y)
      ..rotation = facing(dir)
      ..add(GlbModels.front(model.clone()));
    // The company's coaches parked on both sides of its station (in the
    // cities; on the national roads the coaches have their own yard).
    if (map.attribution != 'Mopila') {
      final coach = identical(model, GlbModels.gareOcean)
          ? GlbModels.oceanBus ?? GlbModels.bus
          : GlbModels.nzokoBus ?? GlbModels.bus;
      if (coach != null) {
        for (final x in const [-21.0, 21.0]) {
          n.add(Node(name: 'coach-parked')
            ..position = vm.Vector3(x, 0, 0)
            ..add(GlbModels.front(coach.clone())));
        }
      }
    }
    root.add(n);
    if (name.startsWith('agence:')) _agenceNodes[name] = n;
  }

  /// Puts the station [a] in the city (or moves it there), its entrance
  /// toward [AgencePlace.facing]. Blocks already built on the spot stay
  /// until their tile is built again; new tiles leave the spot clear.
  bool placeAgence(AgencePlace a) {
    final model = switch (a.brand) {
      AgenceBrand.nzoko => GlbModels.gareNzoko,
      AgenceBrand.ocean => GlbModels.gareOcean,
    };
    if (model == null) return false;
    final name = 'agence:${a.id}';
    final old = _agenceNodes.remove(name);
    if (old != null) root.remove(old);
    _clear.add((at: a.at, r: 20));
    _addGare(model, a.at, a.facing, name);
    return true;
  }

  /// The RN1 toll plaza: the map carries a "toll" place ("Péage de Lifoula")
  /// and the model stands across the road there, its sign toward the driver
  /// arriving (see tool/blender/make_rn1.py).
  void _peage() {
    for (final p in map.pois) {
      if (p.kind != 'toll') continue;
      final model = GlbModels.peageOf(p.name);
      if (model == null) continue;
      final near = map.nearestEdge(p.pos, drivableOnly: true, radius: 60);
      if (near == null) continue;
      final dir = near.edge.dirAt(near.s);
      final at = near.edge.at(near.s);
      root.add(
        Node(name: 'peage')
          ..position = vm.Vector3(at.x, 0, at.y)
          ..rotation = facing(vm.Vector2(-dir.x, -dir.y))
          ..add(GlbModels.front(model.clone())),
      );
    }
  }

  /// Sorts what is built per tile: edges by their middle, junction caps,
  /// signs and lights by their node, buildings by their centre.
  void _index() {
    for (final e in map.edges) {
      _edgesOf.putIfAbsent(_keyAt(e.at(e.length / 2)), () => []).add(e);
    }
    for (var n = 0; n < map.nodes.length; n++) {
      if (map.incident[n] == null) continue;
      _nodesOf.putIfAbsent(_keyAt(map.nodes[n]), () => []).add(n);
    }
    for (final p in map.pois) {
      _poisOf.putIfAbsent(_keyAt(p.pos), () => []).add(p);
    }
    if (!map.tiled) {
      for (final b in map.buildings) {
        _buildingsOf.putIfAbsent(_keyAt(b.centre), () => []).add(b);
      }
      for (final t in map.trees) {
        _treesOf.putIfAbsent(_keyAt(t), () => []).add(t);
      }
    }
  }

  /// Distance from [p] to the square of tile ([ix], [iz]).
  double _tileDist(vm.Vector2 p, int ix, int iz) {
    final x0 = ix * tileSize, z0 = iz * tileSize;
    final dx = math.max(0.0, math.max(x0 - p.x, p.x - (x0 + tileSize)));
    final dz = math.max(0.0, math.max(z0 - p.y, p.y - (z0 + tileSize)));
    return math.sqrt(dx * dx + dz * dz);
  }

  /// Tiles within [radius] of [p] not built yet, nearest first.
  List<(int, int)> _missing(vm.Vector2 p, double radius) {
    final out = <(double, int, int)>[];
    final x0 = ((p.x - radius) / tileSize).floor(),
        x1 = ((p.x + radius) / tileSize).floor();
    final z0 = ((p.y - radius) / tileSize).floor(),
        z1 = ((p.y + radius) / tileSize).floor();
    for (var ix = x0; ix <= x1; ix++) {
      for (var iz = z0; iz <= z1; iz++) {
        final k = _key(ix, iz);
        if (_tiles.containsKey(k) || _loading.contains(k)) continue;
        final d = _tileDist(p, ix, iz);
        if (d <= radius) out.add((d, ix, iz));
      }
    }
    out.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final t in out) (t.$2, t.$3)];
  }

  /// Builds every tile around [p] (before the drive starts).
  Future<void> loadAround(vm.Vector2 p) async {
    for (final (ix, iz) in _missing(p, keepRadius)) {
      await _buildTile(ix, iz);
    }
  }

  /// Called every frame with the car position: builds the nearest missing
  /// tile (one at a time, so driving stays smooth) and drops far tiles.
  void stream(vm.Vector2 p) {
    if (_loading.isEmpty) {
      final next = _missing(p, keepRadius);
      if (next.isNotEmpty) unawaited(_buildTile(next.first.$1, next.first.$2, smooth: true));
    }
    final far = [
      for (final t in _tiles.values)
        if (_tileDist(p, t.ix, t.iz) > dropRadius) t,
    ];
    for (final t in far) {
      _tiles.remove(_key(t.ix, t.iz));
      _unload(t);
    }
  }

  /// While driving ([smooth]) a tile is built in steps, one per frame, so
  /// the frame rate does not drop each time a block of the city appears.
  Future<void> _buildTile(int ix, int iz, {bool smooth = false}) async {
    Future<void> breathe() async {
      if (smooth && !_disposed) await SchedulerBinding.instance.endOfFrame;
    }

    final k = _key(ix, iz);
    _loading.add(k);
    try {
      var bs = _buildingsOf[k] ?? const <Building>[];
      var ts = _treesOf[k] ?? const <vm.Vector2>[];
      final tile = _Tile(ix, iz, Node(name: 'tile $ix,$iz'));
      if (map.tiled) {
        try {
          final data = await map.loadTile(ix, iz);
          if (data != null) {
            bs = data.buildings;
            ts = data.trees;
          }
        } catch (e) {
          debugPrint('City tile $ix,$iz not loaded: $e');
        }
        if (_disposed) return;
        // Before collisions and meshes: no front stands on the roadway.
        bs = [for (final b in bs) ?_clearOfRoads(b)];
        map.addBuildings(bs);
        tile.buildings = bs;
      } else {
        bs = [for (final b in bs) ?_clearOfRoads(b)];
      }
      await breathe();
      if (_disposed) return;
      _roadsOf(k, tile.node);
      _lampsOf(k, tile.node);
      await breathe();
      if (_disposed) return;
      final plain = <Building>[];
      for (final b in bs) {
        if (_underClear(b)) continue;
        final lm = _landmark(b);
        if (lm != null) {
          tile.node.add(lm);
        } else {
          plain.add(b);
        }
      }
      _buildingsMesh(plain, k, tile.node);
      await breathe();
      if (_disposed) return;
      _treesMesh(ts, tile.node);
      _crowdOf(k, tile.node);
      await breathe();
      if (_disposed) return;
      _controlsOf(k, tile);
      _tiles[k] = tile;
      Ground.liftTree(tile.node);
      root.add(tile.node);
      // Name plates come a moment later, one tile after the other, so they
      // never hold up the start of the drive.
      _labelChain = _labelChain
          .then((_) async {
            if (_disposed || _tiles[k] != tile) return;
            await _labelsOf(k, tile.node);
            Ground.liftTree(tile.node);
          })
          .catchError((Object e) => debugPrint('City labels $k: $e'));
    } finally {
      _loading.remove(k);
    }
  }

  void _unload(_Tile t) {
    t.node.detach();
    map.removeBuildings(t.buildings);
    for (final (j, h) in t.heads) {
      j.heads.remove(h);
    }
  }

  /// Stops loading tiles (the drive is over).
  void dispose() => _disposed = true;

  /// Lifebuoy posts along the seafront, where a road runs by the sea
  /// (Pointe-Noire: Côte Sauvage, port). Model: "Lifebuoy" by Hank Kaamura,
  /// Poly Haven, CC0 (assets/models/lifebuoy.glb, see assets/ASSET_LICENSES.md).
  Future<void> _lifebuoys() async {
    final sea = map.sea;
    if (sea == null) return; // inland city
    final Node model;
    try {
      model = await GpuQueue.run(() => loadScene('assets/models/lifebuoy.glb'));
    } catch (e) {
      debugPrint('Lifebuoy model not loaded: $e');
      return;
    }
    const maxCount = 14, spacing = 250.0;
    final placed = <vm.Vector2>[];
    final ring = sea.ring;
    for (var i = 0; i < ring.length && placed.length < maxCount; i++) {
      final a = ring[i], b = ring[(i + 1) % ring.length];
      final len = (b - a).length;
      if (len < 0.1) continue;
      for (var t = 0.0; t < len && placed.length < maxCount; t += 20) {
        final p = a + (b - a) * (t / len);
        if (placed.any((q) => (q - p).length < spacing)) continue;
        final near = map.nearestEdge(p, drivableOnly: true, radius: 40);
        if (near == null || near.dist < 8 || near.dist > 35) continue;
        final dir = (near.edge.at(near.s) - p)..normalize(); // towards the road
        final at = p + dir * 3;
        final inBuilding = map
            .buildingsNear(at)
            .any(
              (bd) =>
                  at.x > bd.min.x &&
                  at.x < bd.max.x &&
                  at.y > bd.min.y &&
                  at.y < bd.max.y,
            );
        if (inBuilding) continue;
        placed.add(p);
        root.add(
          Node(name: 'lifebuoy-post')
            ..position = vm.Vector3(at.x, 0, at.y)
            ..rotation = facing(dir)
            ..add(
              Node(mesh: Mesh(_poleGeo, m.pole))
                ..position = vm.Vector3(0, 0.9, 0)
                ..scale = vm.Vector3(1.4, 1.8, 1.4),
            )
            ..add(model.clone()..position = vm.Vector3(0, 1.3, 0.12)),
        );
      }
    }
  }

  double stopLineDistance(int node) => junctionRadius[node] ?? 4;

  void _ground() {
    final c = (map.boundsMin + map.boundsMax) * 0.5;
    final size = map.boundsMax - map.boundsMin;
    final w = size.x + 2400, d = size.y + 2400;
    // Dolisie stands on laterite: its bare ground is red earth, not the
    // grey-brown sand of the coast.
    final soil = map.name.contains('Dolisie') ? m.lateriteGround : m.ground;
    final plane = Node(
      mesh: Mesh(
        PlaneGeometry(width: w, depth: d),
        m.plane(soil, w, d, tile: 6),
      ),
    )..position = vm.Vector3(c.x, Ground.flat ? 0 : -0.3, c.y);
    Ground.pin(plane); // stays at sea level under the hills
    root.add(plane);
    final byKind = <String, MeshAcc>{};
    for (final a in map.areas) {
      // On a national road a river runs in its valley, below the bridge.
      final y = a.kind == 'water' && !Ground.flat ? -2.4 : 0.0;
      byKind.putIfAbsent(a.kind, () => MeshAcc(ground: true)).flatPoly(a.ring, a.tris, y);
    }
    final sea = map.sea;
    if (sea != null)
      byKind.putIfAbsent('water', () => MeshAcc(ground: true)).flatPoly(sea.ring, sea.tris, 0);
    for (final e in byKind.entries) {
      final mat = switch (e.key) {
        'grass' => m.grass,
        'park' => m.park,
        'pitch' => m.pitch,
        'sand' => m.sandArea,
        'water' || 'pool' => m.water,
        'port' => m.concrete,
        _ => m.lot,
      };
      final g = e.value.build();
      if (g != null) root.add(Node(mesh: Mesh(g, mat)));
    }
    final rails = MeshAcc(ground: true);
    for (final r in map.rails) {
      _ribbon(rails, r, 2.6, 0);
    }
    final g = rails.build();
    if (g != null) root.add(Node(mesh: Mesh(g, m.rail)));
  }

  /// Ribbon of [width] along polyline [pts] (miter joints, clamped).
  static void _ribbon(
    MeshAcc acc,
    List<vm.Vector2> pts,
    double width,
    double y,
  ) {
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
      acc.flatQuad(
        left[i - 1],
        right[i - 1],
        right[i],
        left[i],
        y,
        uScale: 0.25,
        vScale: 0.25,
      );
    }
  }

  /// Roads, white markings and junction caps of tile [k]: black asphalt,
  /// centre lines (dashed in the streets, solid on the avenues), edge lines,
  /// lane lines on the wide roads, a raised central strip on the two-way
  /// boulevards and a kerb along the inner side of divided boulevards.
  void _roadsOf(int k, Node into) {
    final asphalt = MeshAcc(ground: true),
        sand = MeshAcc(ground: true),
        paint = MeshAcc(ground: true),
        curbs = MeshAcc(ground: true),
        lawn = MeshAcc(ground: true);
    for (final e in _edgesOf[k] ?? const <Edge>[]) {
      _ribbon(e.sand ? sand : asphalt, e.pts, e.width, 0);
      if (e.sand || e.length < 8) continue;
      final ra = stopLineDistance(e.a) + 1, rb = stopLineDistance(e.b) + 1;
      if (e.length - ra - rb < 3) continue;
      // Lines at [off] m right of the centre line, dashed or solid.
      void line(double off, {required bool dashed, double w = 0.14}) {
        final step = dashed ? 9.0 : 4.0, len = dashed ? 3.0 : 4.0;
        for (var s = ra; s + 0.5 < e.length - rb; s += step) {
          final s1 = math.min(s + len, e.length - rb);
          final a = e.at(s), b = e.at(s1);
          final d = e.dirAt((s + s1) / 2);
          final r = vm.Vector2(d.y, -d.x) * off;
          _ribbon(paint, [a + r, b + r], w, 0);
        }
      }

      final half = e.width / 2;
      if (e.rank >= 2 && e.width >= 6) {
        // Edge lines, 30 cm in from the kerb.
        line(half - 0.35, dashed: false, w: 0.12);
        line(-(half - 0.35), dashed: false, w: 0.12);
      }
      if (map.trip && e.twoWay && e.rank >= 4) {
        // National road: no central strip, a dashed white line between the
        // two directions (overtaking allowed when the way is clear), long
        // dashes as on the RN, and the edge lines above.
        for (var s = ra; s + 0.5 < e.length - rb; s += 12) {
          final s1 = math.min(s + 5, e.length - rb);
          _ribbon(paint, [e.at(s), e.at((s + s1) / 2), e.at(s1)], 0.18, 0);
        }
      } else if (_hasMedian(e)) {
        // Wide two-way boulevard: a raised central strip, red-and-white curb
        // and paving, one way on each side, lane lines on each side.
        final ma = stopLineDistance(e.a) + 3, mb = stopLineDistance(e.b) + 3;
        if (e.length - ma - mb > 8) _median(curbs, lawn, e, ma, e.length - mb);
        final side = half - medianWidth / 2;
        if (side >= 6.4) {
          line(medianWidth / 2 + side / 2, dashed: true);
          line(-(medianWidth / 2 + side / 2), dashed: true);
        }
      } else if (e.twoWay) {
        // Centre line: solid on the main avenues (no overtaking), dashed in
        // the streets; two lanes each way get lane lines too.
        line(0, dashed: e.rank < 3, w: e.rank >= 3 ? 0.16 : 0.13);
        if (half >= 6.4) {
          line(half / 2, dashed: true);
          line(-half / 2, dashed: true);
        }
      } else if (!e.roundabout) {
        if (e.width >= 6.5) line(0, dashed: true);
        // A divided boulevard is two one-way roads: a kerb along the inner
        // (left) side marks the central reservation.
        if (e.rank >= 3 && e.length > 25)
          _kerb(curbs, e, -half, ra + 2, e.length - rb - 2);
      }
    }
    // Junction and dead-end caps.
    for (final n in _nodesOf[k] ?? const <int>[]) {
      final es = map.incident[n]!;
      final anyAsphalt = es.any((e) => !e.sand);
      var r = 0.0;
      for (final e in es) {
        r = math.max(r, e.width / 2);
      }
      (anyAsphalt ? asphalt : sand).disc(
        map.nodes[n],
        r * (es.length >= 3 ? 1.15 : 1.0),
        0,
      );
    }
    for (final (acc, mat) in [
      (asphalt, m.asphalt),
      (sand, m.sandRoad),
      (paint, m.paint),
      (curbs, m.curb),
      (lawn, m.median),
    ]) {
      final g = acc.build();
      if (g != null) into.add(Node(mesh: Mesh(g, mat)));
    }
  }

  /// Low red-and-white kerb (25 cm) along [e] at lateral offset [off], from
  /// [s0] to [s1].
  void _kerb(MeshAcc curbs, Edge e, double off, double s0, double s1) {
    if (s1 - s0 < 2) return;
    const h = 0.25, w = 0.3;
    final n = math.max(1, ((s1 - s0) / 2).ceil());
    vm.Vector2 at(double s, double o) {
      final d = e.dirAt(s);
      return e.at(s) + vm.Vector2(d.y, -d.x) * o;
    }

    for (var i = 1; i <= n; i++) {
      final sa = s0 + (s1 - s0) * (i - 1) / n, sb = s0 + (s1 - s0) * i / n;
      for (final (o, sign) in [(off, 1.0), (off - w * off.sign, -1.0)]) {
        final a = at(sa, o), b = at(sb, o);
        final t = b - a;
        final len = t.length;
        if (len < 1e-4) continue;
        final nx = -t.y / len * sign * off.sign,
            nz = t.x / len * sign * off.sign;
        final i0 = curbs.vert(a.x, 0, a.y, nx, 0, nz, sa / 2, 1);
        final i1 = curbs.vert(b.x, 0, b.y, nx, 0, nz, sb / 2, 1);
        final i2 = curbs.vert(b.x, h, b.y, nx, 0, nz, sb / 2, 0);
        final i3 = curbs.vert(a.x, h, a.y, nx, 0, nz, sa / 2, 0);
        curbs
          ..tri(i0, i1, i2)
          ..tri(i0, i2, i3)
          ..tri(i0, i2, i1)
          ..tri(i0, i3, i2);
      }
      final a0 = at(sa, off),
          b0 = at(sb, off),
          a1 = at(sa, off - w * off.sign),
          b1 = at(sb, off - w * off.sign);
      curbs.flatQuad(a0, b0, b1, a1, h, uScale: 0.25, vScale: 0.25);
    }
  }

  /// Central strip width and height on the wide two-way boulevards.
  static const medianWidth = 1.8, medianHeight = 0.42;

  /// Whether [e] gets a central strip (lanes keep [medianWidth] / 2 clear).
  static bool _hasMedian(Edge e) =>
      e.twoWay &&
      !e.sand &&
      !e.roundabout &&
      e.length > 30 &&
      (e.width >= 12.5 || (e.rank >= 4 && e.width >= 11));

  /// Raised strip along [e] from [s0] to [s1]: curb sides (2 m of curb per
  /// texture width: a red and a white block) and a grass top.
  void _median(MeshAcc curbs, MeshAcc lawn, Edge e, double s0, double s1) {
    const w = medianWidth / 2, h = medianHeight;
    final n = math.max(1, ((s1 - s0) / 2).ceil());
    final l = <vm.Vector2>[], r = <vm.Vector2>[], ss = <double>[];
    for (var i = 0; i <= n; i++) {
      final s = s0 + (s1 - s0) * i / n;
      final p = e.at(s), d = e.dirAt(s);
      final right = vm.Vector2(d.y, -d.x);
      l.add(p - right * w);
      r.add(p + right * w);
      ss.add(s);
    }
    void side(List<vm.Vector2> line, double sign) {
      for (var i = 1; i < line.length; i++) {
        final a = line[i - 1], b = line[i];
        final t = b - a;
        final nx = t.y * sign, nz = -t.x * sign;
        final len = math.sqrt(nx * nx + nz * nz);
        final u0 = ss[i - 1] / 2, u1 = ss[i] / 2;
        final i0 = curbs.vert(a.x, 0, a.y, nx / len, 0, nz / len, u0, 1);
        final i1 = curbs.vert(b.x, 0, b.y, nx / len, 0, nz / len, u1, 1);
        final i2 = curbs.vert(b.x, h, b.y, nx / len, 0, nz / len, u1, 0);
        final i3 = curbs.vert(a.x, h, a.y, nx / len, 0, nz / len, u0, 0);
        curbs
          ..tri(i0, i1, i2)
          ..tri(i0, i2, i3)
          ..tri(i0, i2, i1)
          ..tri(i0, i3, i2);
      }
    }

    side(r, 1);
    side(l, -1);
    // End caps.
    for (final i in [0, n]) {
      final a = l[i], b = r[i];
      final i0 = curbs.vert(a.x, 0, a.y, 0, 0, 1, 0, 1);
      final i1 = curbs.vert(b.x, 0, b.y, 0, 0, 1, 0.9, 1);
      final i2 = curbs.vert(b.x, h, b.y, 0, 0, 1, 0.9, 0);
      final i3 = curbs.vert(a.x, h, a.y, 0, 0, 1, 0, 0);
      curbs
        ..tri(i0, i1, i2)
        ..tri(i0, i2, i3)
        ..tri(i0, i2, i1)
        ..tri(i0, i3, i2);
    }
    for (var i = 1; i <= n; i++) {
      lawn.flatQuad(
        l[i - 1],
        r[i - 1],
        r[i],
        l[i],
        h + 0.01,
        uScale: 0.25,
        vScale: 0.25,
      );
    }
  }

  static const _wallColors = <(double, double, double)>[
    (0.95, 0.93, 0.88), // white plaster
    (0.93, 0.86, 0.68), // cream
    (0.88, 0.72, 0.55), // sand
    (0.75, 0.83, 0.9), // sky blue
    (0.95, 0.78, 0.7), // salmon
    (0.8, 0.88, 0.75), // pale green
    (0.85, 0.65, 0.45), // ochre
    (0.97, 0.97, 0.97), // white
    (0.98, 0.72, 0.8), // pink
    (0.55, 0.85, 0.82), // turquoise
    (0.98, 0.85, 0.45), // yellow
    (0.72, 0.9, 0.55), // lime
    (0.7, 0.55, 0.85), // lilac
    (0.9, 0.5, 0.35), // terracotta
    (0.6, 0.7, 0.95), // blue
  ];

  /// Shop awnings and painted trims: bright colours of the street.
  static const _brightColors = <(double, double, double)>[
    (0.85, 0.12, 0.1), (0.1, 0.35, 0.8), (0.0, 0.6, 0.3), (0.95, 0.75, 0.05), //
    (0.95, 0.45, 0.05), (0.5, 0.15, 0.55), (0.05, 0.55, 0.65), (0.9, 0.9, 0.9),
  ];

  /// Walls and roofs of [bs] (tile [seed]: colours stay the same each time
  /// the tile is rebuilt). With the facade textures, each building gets a
  /// facade type and its walls are cut storey by storey: the ground floor
  /// (lower half of the texture) differs from the storeys above (upper half),
  /// and windows are never cut at corners.
  ///
  /// Every house looks different: wall colour, height, roof (hipped, gabled
  /// with painted gables, flat with a parapet and a water tank), shop
  /// awnings over the street, balconies on the upper floors, and painted
  /// plinths at the foot of the walls.
  void _buildingsMesh(List<Building> bs, int seed, Node into) {
    final plain = MeshAcc(ground: true),
        earthWalls = MeshAcc(ground: true),
        timberWalls = MeshAcc(ground: true),
        rf = MeshAcc(ground: true),
        thatch = MeshAcc(ground: true),
        solid = MeshAcc(ground: true);
    final fac = [for (var i = 0; i < 5; i++) MeshAcc(ground: true)];
    final rng = math.Random(seed);
    for (final b in bs) {
      final wc = switch (b.style) {
        9 => (0.58, 0.3, 0.16), // red earth / adobe
        10 => (0.42, 0.29, 0.17), // timber and woven walls
        5 => (0.95, 0.9, 0.6), // schools: yellow
        7 => (0.98, 0.98, 0.96), // churches: white
        8 => (0.95, 0.95, 0.95),
        6 => (0.7, 0.72, 0.74), // industrial
        _ => _wallColors[rng.nextInt(_wallColors.length)],
      };
      final ring = b.ring;
      // Heights vary from house to house (OSM gives most of them the same
      // default): bungalows, one or two storeys, the odd three-storey block.
      var h = b.height;
      if ((b.style == 9 || b.style == 10) && h <= 7) {
        h = 2.45 + rng.nextDouble() * 0.75;
      } else if (b.style != 6 && h <= 7) {
        final r0 = rng.nextDouble();
        h = r0 < 0.45
            ? 3.3 + rng.nextDouble() * 0.6
            : (r0 < 0.85 ? 6.3 + rng.nextDouble() * 0.5 : 9.4);
      }
      final floors = math.max(1, (h / 3.1).round());
      // Facade type: 0 house, 1-2 shops, 3 flats, 4 colonial; -1 plain walls.
      final r = rng.nextDouble();
      final type =
          !m.facadesReady || b.style == 6 || b.style == 9 || b.style == 10
          ? -1
          : (b.style == 5 || b.style == 7 || b.style == 8)
          ? 4
          : floors == 1
          ? (r < 0.6 ? 0 : (r < 0.8 ? 1 : 2))
          : (r < 0.4
                ? 3
                : r < 0.6
                ? 1
                : r < 0.8
                ? 2
                : (floors <= 3 ? 4 : 3));
      final w = b.style == 9
          ? earthWalls
          : b.style == 10
          ? timberWalls
          : type < 0
          ? plain
          : fac[type];
      w.color(wc.$1, wc.$2, wc.$3);
      // Signed area: > 0 means counter-clockwise with x east, z north.
      var area = 0.0;
      for (var i = 0; i < ring.length; i++) {
        final p = ring[i], q = ring[(i + 1) % ring.length];
        area += p.x * q.y - q.x * p.y;
      }
      final ccw = area > 0;
      // The wall facing the street (for awnings and balconies).
      final road = map.nearestEdge(b.centre, drivableOnly: true, radius: 40);
      var frontWall = -1;
      if (road != null) {
        final rp = road.edge.at(road.s);
        var best = 0.2;
        for (var i = 0; i < ring.length; i++) {
          final p = ring[i], q = ring[(i + 1) % ring.length];
          final d = q - p;
          final len = d.length;
          if (len < 3) continue;
          var n = vm.Vector2(d.y / len, -d.x / len);
          if (!ccw) n = -n;
          final to = rp - (p + q) * 0.5;
          final score = n.dot(to.normalized()) * math.min(1.0, len / 6);
          if (score > best) {
            best = score;
            frontWall = i;
          }
        }
      }
      // Painted plinth along the foot of the walls on one house in two.
      final plinth = b.style == 9 || b.style == 10
          ? null
          : rng.nextDouble() < 0.5
          ? _brightColors[rng.nextInt(_brightColors.length)]
          : null;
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
        final cross = _crossDir(p, q, h);
        final front = cross.$1 * nx + cross.$2 * nz > 0;
        void quad(double y0, double y1, double u1, double vBot, double vTop) {
          final a = w.vert(p.x, y0, p.y, nx, 0, nz, 0, vBot);
          final bq = w.vert(q.x, y0, q.y, nx, 0, nz, u1, vBot);
          final c = w.vert(q.x, y1, q.y, nx, 0, nz, u1, vTop);
          final dd = w.vert(p.x, y1, p.y, nx, 0, nz, 0, vTop);
          if (front) {
            w
              ..tri(a, bq, c)
              ..tri(a, c, dd);
          } else {
            w
              ..tri(a, c, bq)
              ..tri(a, dd, c);
          }
        }

        if (plinth != null && type != 1 && type != 2) {
          solid.color(plinth.$1 * 0.8, plinth.$2 * 0.8, plinth.$3 * 0.8);
          final o = vm.Vector2(nx, nz) * 0.03;
          solid.wall(p + o, q + o, 0, 0.55, nx, nz);
        }
        if (type < 0) {
          quad(0, h, len / 3.5, h / 3.1, 0);
        } else {
          // Whole bays (half a bay for shop rows) so windows fit the wall.
          final bay = DriveMaterials.facadeBay[type];
          final u1 = math.max(0.5, (len / bay * 2).round() / 2);
          final fh = h / floors;
          quad(0, fh, u1, 0.998, 0.502); // ground floor: lower half
          for (var f = 1; f < floors; f++) {
            quad(f * fh, (f + 1) * fh, u1, 0.498, 0.002); // storey: upper half
          }
        }
        if (i != frontWall || len < 3) continue;
        final t = d / len, n = vm.Vector2(nx, nz);
        if (type == 1 || type == 2 || (type == 0 && rng.nextDouble() < 0.35)) {
          // Shop awning: a sloping coloured canopy over the pavement.
          final c = _brightColors[rng.nextInt(_brightColors.length)];
          final y = math.min(2.9, h / floors - 0.2);
          final a0 = p + t * 0.3, b0 = q - t * 0.3;
          final a1 = a0 + n * 1.6, b1 = b0 + n * 1.6;
          solid.color(c.$1, c.$2, c.$3);
          final i0 = solid.vert(a0.x, y, a0.y, n.x * 0.4, 0.9, n.y * 0.4);
          final i1 = solid.vert(b0.x, y, b0.y, n.x * 0.4, 0.9, n.y * 0.4);
          final i2 = solid.vert(
            b1.x,
            y - 0.45,
            b1.y,
            n.x * 0.4,
            0.9,
            n.y * 0.4,
          );
          final i3 = solid.vert(
            a1.x,
            y - 0.45,
            a1.y,
            n.x * 0.4,
            0.9,
            n.y * 0.4,
          );
          solid
            ..tri(i0, i1, i2)
            ..tri(i0, i2, i3)
            ..tri(i0, i2, i1)
            ..tri(i0, i3, i2);
          // Valance (the hanging front strip), lighter.
          solid
            ..color(
              math.min(1, c.$1 + 0.3),
              math.min(1, c.$2 + 0.3),
              math.min(1, c.$3 + 0.3),
            )
            ..wall(a1, b1, y - 0.75, y - 0.45, n.x, n.y, twoSided: true);
        }
        if (floors >= 2 && b.style != 6 && rng.nextDouble() < 0.7) {
          // Balconies on every upper floor: slab and a railing.
          final fh = h / floors;
          final bw = len * (0.45 + rng.nextDouble() * 0.35);
          final mid = (p + q) * 0.5 + n * 0.55;
          final rc = rng.nextBool() ? (0.95, 0.95, 0.95) : (0.15, 0.15, 0.17);
          for (var f = 1; f < floors; f++) {
            final y = f * fh;
            solid
              ..color(0.82, 0.8, 0.76)
              ..box(mid, t, bw, 1.1, y - 0.15, y)
              ..color(rc.$1, rc.$2, rc.$3)
              ..wall(
                mid + n * 0.52 - t * (bw / 2),
                mid + n * 0.52 + t * (bw / 2),
                y,
                y + 1.0,
                n.x,
                n.y,
                twoSided: true,
              );
          }
        }
      }
      // Roof: hipped or gabled (tiles or tin) on small houses, flat slab with
      // a parapet otherwise.
      final pitched =
          (m.facadesReady || b.style == 9 || b.style == 10) &&
          floors <= 2 &&
          ring.length >= 3 &&
          ring.length <= 6 &&
          area.abs() / 2 < 320;
      final rc = b.style == 9
          ? switch (rng.nextInt(4)) {
              0 => (0.55, 0.39, 0.2),
              1 => (0.42, 0.29, 0.16),
              2 => (0.66, 0.49, 0.27),
              _ => (0.48, 0.34, 0.2),
            }
          : b.style == 10
          ? switch (rng.nextInt(4)) {
              0 => (0.55, 0.3, 0.22),
              1 => (0.6, 0.62, 0.64),
              2 => (0.45, 0.2, 0.15),
              _ => (0.66, 0.64, 0.6),
            }
          : pitched
          // Seen from the air, Pointe-Noire is a sea of orange tile roofs.
          ? switch (rng.nextInt(7)) {
              0 || 1 => (0.8, 0.36, 0.17), // bright orange tiles
              2 => (0.7, 0.27, 0.15), // red clay tiles
              3 => (0.86, 0.48, 0.24), // new terracotta
              4 => (0.55, 0.32, 0.22), // rusty tin
              5 => (0.2, 0.35, 0.6), // blue painted tin
              _ => (0.62, 0.64, 0.66), // galvanised tin
            }
          : switch (rng.nextInt(5)) {
              0 => (0.55, 0.3, 0.22), // rusty tin
              1 => (0.6, 0.62, 0.64), // galvanised
              2 => (0.45, 0.2, 0.15), // tiles
              _ => (0.66, 0.64, 0.6), // concrete slab
            };
      final roof = b.style == 9 ? thatch : rf;
      roof.color(rc.$1, rc.$2, rc.$3);
      if (pitched && ring.length == 4 && rng.nextDouble() < 0.55) {
        _gableRoof(roof, solid, ring, h, (wc.$1, wc.$2, wc.$3));
      } else if (pitched) {
        _hipRoof(roof, ring, h, math.sqrt(area.abs() / 2));
      } else {
        roof.flatPoly(ring, b.tris, h, uvScale: 0.4); // tin sheets, 2.5 m
        if (b.style != 6 && area.abs() / 2 < 2500) {
          // Parapet all round the flat roof.
          solid.color(wc.$1 * 0.92, wc.$2 * 0.92, wc.$3 * 0.92);
          for (var i = 0; i < ring.length; i++) {
            final p = ring[i], q = ring[(i + 1) % ring.length];
            final d = q - p;
            final len = d.length;
            if (len < 0.05) continue;
            var nx = d.y / len, nz = -d.x / len;
            if (!ccw) {
              nx = -nx;
              nz = -nz;
            }
            solid.wall(p, q, h, h + 0.6, nx, nz, twoSided: true);
          }
          if (rng.nextDouble() < 0.45) {
            // Water tank on the roof (black plastic or blue).
            final tc = rng.nextBool() ? (0.08, 0.08, 0.09) : (0.15, 0.3, 0.7);
            solid
              ..color(tc.$1, tc.$2, tc.$3)
              ..prism(
                b.centre +
                    vm.Vector2(rng.nextDouble() - 0.5, rng.nextDouble() - 0.5) *
                        2,
                0.6,
                h,
                h + 1.3,
              );
          }
        }
      }
    }
    final gw = plain.build(),
        ge = earthWalls.build(),
        gtWalls = timberWalls.build(),
        gr = rf.build(),
        gt = thatch.build(),
        gs = solid.build();
    if (gw != null) into.add(Node(mesh: Mesh(gw, m.walls)));
    if (ge != null) into.add(Node(mesh: Mesh(ge, m.solid)));
    if (gtWalls != null) into.add(Node(mesh: Mesh(gtWalls, m.solid)));
    for (var i = 0; i < fac.length; i++) {
      final g = fac[i].build();
      if (g != null) into.add(Node(mesh: Mesh(g, m.facades[i])));
    }
    if (gr != null) into.add(Node(mesh: Mesh(gr, m.roofs)));
    if (gt != null) into.add(Node(mesh: Mesh(gt, m.solid)));
    if (gs != null) into.add(Node(mesh: Mesh(gs, m.solid)));
  }

  /// Gabled roof on a four-sided house: the ridge runs along the long
  /// sides, the two short sides get painted triangular gables.
  static void _gableRoof(
    MeshAcc rf,
    MeshAcc solid,
    List<vm.Vector2> ring,
    double h,
    (double, double, double) wall,
  ) {
    final l0 = (ring[1] - ring[0]).length, l1 = (ring[2] - ring[1]).length;
    // Rotate so ring[0]→ring[1] is a long side.
    final r = l0 >= l1 ? ring : [ring[1], ring[2], ring[3], ring[0]];
    final short = math.min(l0, l1);
    final rise = (short * 0.32).clamp(1.0, 2.6);
    final y = h - 0.1, top = h + rise;
    final m0 = (r[0] + r[3]) * 0.5, m1 = (r[1] + r[2]) * 0.5; // ridge ends
    final c = (r[0] + r[1] + r[2] + r[3]) * 0.25;
    vm.Vector2 out(vm.Vector2 p) {
      final o = p - c;
      return p + o.normalized() * 0.4;
    }

    final a = out(r[0]), b = out(r[1]), cc = out(r[2]), d = out(r[3]);
    final e0 = m0 + (m0 - m1).normalized() * 0.4,
        e1 = m1 + (m1 - m0).normalized() * 0.4;
    void slope(vm.Vector2 p, vm.Vector2 q, vm.Vector2 rq, vm.Vector2 rp) {
      // p, q at the eave, rq, rp on the ridge.
      final ux = q.x - p.x, uz = q.y - p.y;
      final vx = rp.x - p.x, vy = top - y, vz = rp.y - p.y;
      var nx = 0 * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - 0 * vx;
      if (ny < 0) {
        nx = -nx;
        ny = -ny;
        nz = -nz;
      }
      final nl = math.sqrt(nx * nx + ny * ny + nz * nz);
      if (nl < 1e-6) return;
      final i0 = rf.vert(
        p.x,
        y,
        p.y,
        nx / nl,
        ny / nl,
        nz / nl,
        p.x * 0.4,
        p.y * 0.4,
      );
      final i1 = rf.vert(
        q.x,
        y,
        q.y,
        nx / nl,
        ny / nl,
        nz / nl,
        q.x * 0.4,
        q.y * 0.4,
      );
      final i2 = rf.vert(
        rq.x,
        top,
        rq.y,
        nx / nl,
        ny / nl,
        nz / nl,
        rq.x * 0.4,
        rq.y * 0.4,
      );
      final i3 = rf.vert(
        rp.x,
        top,
        rp.y,
        nx / nl,
        ny / nl,
        nz / nl,
        rp.x * 0.4,
        rp.y * 0.4,
      );
      rf
        ..triUp(i0, i1, i2)
        ..triUp(i0, i2, i3);
    }

    slope(a, b, e1, e0);
    slope(cc, d, e0, e1);
    // Gable triangles, in the wall colour, both faces.
    solid.color(wall.$1, wall.$2, wall.$3);
    for (final (p, q, m) in [(r[3], r[0], m0), (r[1], r[2], m1)]) {
      final n = (m - c).normalized();
      final i0 = solid.vert(p.x, h, p.y, n.x, 0, n.y);
      final i1 = solid.vert(q.x, h, q.y, n.x, 0, n.y);
      final i2 = solid.vert(m.x, top - 0.05, m.y, n.x, 0, n.y);
      solid
        ..tri(i0, i1, i2)
        ..tri(i0, i2, i1);
    }
  }

  /// Pyramid-style roof over [ring] at height [h]: one sloped face per wall,
  /// meeting at the centre, with a small overhang. [size] = sqrt(area).
  static void _hipRoof(
    MeshAcc rf,
    List<vm.Vector2> ring,
    double h,
    double size,
  ) {
    var cx = 0.0, cz = 0.0;
    for (final p in ring) {
      cx += p.x;
      cz += p.y;
    }
    cx /= ring.length;
    cz /= ring.length;
    final top = h + (size * 0.18).clamp(0.9, 2.4);
    for (var i = 0; i < ring.length; i++) {
      // Eaves pushed 0.35 m out from the centre for an overhang.
      vm.Vector2 eave(vm.Vector2 p) {
        final o = vm.Vector2(p.x - cx, p.y - cz);
        final l = o.length;
        return l < 1e-6 ? p : p + o * (0.35 / l);
      }

      final p = eave(ring[i]), q = eave(ring[(i + 1) % ring.length]);
      // Face normal of (p, q, apex), turned upward.
      final ux = q.x - p.x, uz = q.y - p.y;
      final vx = cx - p.x, vy = top - (h - 0.15), vz = cz - p.y;
      var nx = 0 * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - 0 * vx;
      if (ny < 0) {
        nx = -nx;
        ny = -ny;
        nz = -nz;
      }
      final nl = math.sqrt(nx * nx + ny * ny + nz * nz);
      if (nl < 1e-6) continue;
      nx /= nl;
      ny /= nl;
      nz /= nl;
      final y = h - 0.15;
      final i0 = rf.vert(p.x, y, p.y, nx, ny, nz, p.x * 0.4, p.y * 0.4);
      final i1 = rf.vert(q.x, y, q.y, nx, ny, nz, q.x * 0.4, q.y * 0.4);
      final i2 = rf.vert(cx, top, cz, nx, ny, nz, cx * 0.4, cz * 0.4);
      rf.triUp(i0, i1, i2);
    }
  }

  /// Horizontal part of (q - p) x (top - p) for the quad p, q, q+h, p+h.
  static (double, double) _crossDir(vm.Vector2 p, vm.Vector2 q, double h) {
    final bx = q.x - p.x, bz = q.y - p.y;
    final cx = q.x - p.x, cy = h, cz = q.y - p.y;
    // (bx, 0, bz) x (cx, cy, cz)
    return (0 * cz - bz * cy, bx * cy - 0 * cx);
  }

  late final _trunkGeo = CylinderGeometry(
    bottomRadius: 0.18,
    topRadius: 0.13,
    height: 1,
    radialSegments: 6,
  );
  late final _crownGeo = IcosphereGeometry(radius: 1);

  /// Palms and leafy trees of one tile.
  // ------------------------------------------------------------ crowd

  /// Bystanders standing on the pavements and in front of the buildings,
  /// children and grown-ups of every height, so the streets feel alive.
  /// Drawn as three instanced meshes per tile (legs, body, head: one draw
  /// each, whatever the number of people), every 1 to 2 m on a computer and
  /// a little sparser on phones. They do not move (the walking pedestrians
  /// are [Pedestrians]).
  static final _crowdLegs = CylinderGeometry(bottomRadius: 0.13, topRadius: 0.15, height: 0.85, radialSegments: 5);
  static final _crowdBody = CylinderGeometry(bottomRadius: 0.19, topRadius: 0.23, height: 0.64, radialSegments: 6);
  static final _crowdHead = CuboidGeometry(vm.Vector3(0.21, 0.25, 0.23));
  static final _crowdMat = PhysicallyBasedMaterial()
    ..baseColorFactor = vm.Vector4(1, 1, 1, 1)
    ..roughnessFactor = 0.85;
  static const _skin = [
    (0.22, 0.13, 0.08), (0.30, 0.18, 0.11), (0.16, 0.09, 0.06), (0.38, 0.24, 0.15), (0.45, 0.30, 0.20),
  ];
  static const _cloth = [
    (0.85, 0.12, 0.10), (0.95, 0.75, 0.10), (0.10, 0.55, 0.25), (0.12, 0.30, 0.75), (0.95, 0.95, 0.92),
    (0.55, 0.10, 0.55), (0.95, 0.45, 0.10), (0.20, 0.20, 0.22), (0.10, 0.65, 0.70), (0.85, 0.35, 0.55),
  ];
  static const _trousers = [(0.10, 0.10, 0.14), (0.15, 0.20, 0.35), (0.35, 0.28, 0.20), (0.55, 0.50, 0.42)];

  void _crowdOf(int k, Node into) {
    final edges = _edgesOf[k];
    if (edges == null || edges.isEmpty) return;
    final legs = InstancedMesh(geometry: _crowdLegs, material: _crowdMat, cullInstances: true, sortTransparentInstances: false);
    final bodies = InstancedMesh(geometry: _crowdBody, material: _crowdMat, cullInstances: true, sortTransparentInstances: false);
    final heads = InstancedMesh(geometry: _crowdHead, material: _crowdMat, cullInstances: true, sortTransparentInstances: false);
    final rng = math.Random(k * 92821 + 7);
    // Phones: a little more space between bystanders.
    // Small phones: a lighter crowd (fewer figures to draw every frame).
    final (minGap, gapRange) = lite ? (3.5, 2.5) : (1.0, 1.0);
    vm.Vector4 col((double, double, double) c, double v) => vm.Vector4(c.$1 * v, c.$2 * v, c.$3 * v, 1);
    for (final e in edges) {
      // Town streets only: no crowd on the open national road.
      if (!e.drivable || e.roundabout || e.length < 24 || e.maxSpeed > 60) continue;
      for (final sgn in const [1.0, -1.0]) {
        var s = 7 + rng.nextDouble() * 3;
        while (s < e.length - 7) {
          // Groups and gaps, as on a real pavement.
          if (rng.nextDouble() < 0.18) {
            s += 6 + rng.nextDouble() * 10;
            continue;
          }
          final c = e.at(s), d = e.dirAt(s);
          final right = vm.Vector2(d.y, -d.x) * sgn;
          final at = c + right * (e.width / 2 + 1.2 + rng.nextDouble() * 2.2) + d * ((rng.nextDouble() - 0.5) * 0.6);
          s += minGap + rng.nextDouble() * gapRange;
          var blocked = false;
          for (final b in map.buildingsNear(at)) {
            if (at.x > b.min.x - 0.3 && at.x < b.max.x + 0.3 && at.y > b.min.y - 0.3 && at.y < b.max.y + 0.3) {
              blocked = true;
              break;
            }
          }
          if (blocked) continue;
          // Children (1.05 to 1.35 m) and grown-ups (1.55 to 2.0 m).
          final h = rng.nextDouble() < 0.25 ? 0.6 + rng.nextDouble() * 0.17 : 0.89 + rng.nextDouble() * 0.25;
          final w = h * (0.9 + rng.nextDouble() * 0.25);
          final gy = Ground.atV(at);
          // Mostly facing the street, some turned to each other.
          final look = -right + d * ((rng.nextDouble() - 0.5) * 1.6);
          final q = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), math.atan2(look.x, look.y));
          vm.Matrix4 part(double y) => vm.Matrix4.compose(vm.Vector3(at.x, gy + y * h, at.y), q, vm.Vector3(w, h, w));
          final skin = _skin[rng.nextInt(_skin.length)];
          final shade = 0.85 + rng.nextDouble() * 0.3;
          legs.addInstance(part(0.425), color: col(_trousers[rng.nextInt(_trousers.length)], shade));
          bodies.addInstance(part(1.17), color: col(_cloth[rng.nextInt(_cloth.length)], shade));
          heads.addInstance(part(1.62), color: col(skin, 1));
        }
      }
    }
    for (final im in [legs, bodies, heads]) {
      if (im.instanceCount == 0) continue;
      into.add(Node(name: 'foule')..addComponent(InstancedMeshComponent(im)));
    }
  }

  void _treesMesh(List<vm.Vector2> trees, Node into) {
    if (trees.isEmpty) return;
    final trunkGeo = _trunkGeo, crownGeo = _crownGeo;
    final palmTrunks = InstancedMesh(
      geometry: trunkGeo,
      material: m.trunk,
      cullInstances: true,
    );
    final palmCrowns = InstancedMesh(
      geometry: crownGeo,
      material: m.palm,
      cullInstances: true,
    );
    final trunks = InstancedMesh(
      geometry: trunkGeo,
      material: m.trunk,
      cullInstances: true,
    );
    final crowns = InstancedMesh(
      geometry: crownGeo,
      material: m.leafy,
      cullInstances: true,
    );
    // The Blender coconut palm (9.4 m), when assets/models/palmier.glb loaded.
    final palms = GlbModels.batches(GlbModels.palmParts);
    final rng = math.Random(trees.length * 7919 + (trees.first.x * 13).round());
    for (final t in trees) {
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
      addProp(t, 0.3);
      final s = 0.8 + rng.nextDouble() * 0.5;
      final gy = Ground.atV(t);
      if (palms.isNotEmpty && rng.nextDouble() < 0.55) {
        final t4 = vm.Matrix4.compose(
          vm.Vector3(t.x, gy, t.y),
          vm.Quaternion.axisAngle(
            vm.Vector3(0, 1, 0),
            rng.nextDouble() * 2 * math.pi,
          ),
          vm.Vector3.all(0.85 + rng.nextDouble() * 0.4),
        );
        for (final p in palms) {
          p.addInstance(t4);
        }
      } else if (palms.isEmpty && rng.nextDouble() < 0.45) {
        final h = 7 + rng.nextDouble() * 5;
        palmTrunks.addInstance(
          vm.Matrix4.compose(
            vm.Vector3(t.x, gy + h / 2, t.y),
            vm.Quaternion.identity(),
            vm.Vector3(s, h, s),
          ),
        );
        palmCrowns.addInstance(
          vm.Matrix4.compose(
            vm.Vector3(t.x, gy + h, t.y),
            vm.Quaternion.identity(),
            vm.Vector3(2.6 * s, 0.7 * s, 2.6 * s),
          ),
        );
      } else {
        trunks.addInstance(
          vm.Matrix4.compose(
            vm.Vector3(t.x, gy + 1.4, t.y),
            vm.Quaternion.identity(),
            vm.Vector3(s * 1.4, 2.8, s * 1.4),
          ),
        );
        crowns.addInstance(
          vm.Matrix4.compose(
            vm.Vector3(t.x, gy + 3.8 * s, t.y),
            vm.Quaternion.identity(),
            vm.Vector3(2.8 * s, 2.2 * s, 2.8 * s),
          ),
          color: vm.Vector4(
            0.8 + rng.nextDouble() * 0.4,
            0.85 + rng.nextDouble() * 0.3,
            0.8,
            1,
          ),
        );
      }
    }
    for (final im in [palmTrunks, palmCrowns, trunks, crowns, ...palms]) {
      if (im.instanceCount == 0) continue;
      into.add(Node()..addComponent(InstancedMeshComponent(im)));
    }
  }

  // ----------------------------------------------------- lights and signs

  late final _poleGeo = CylinderGeometry(
    bottomRadius: 0.07,
    topRadius: 0.07,
    height: 1,
    radialSegments: 8,
  );
  late final _headGeo = CuboidGeometry(vm.Vector3(0.36, 1.0, 0.25));
  late final _bulbGeo = CylinderGeometry(
    bottomRadius: 0.12,
    topRadius: 0.12,
    height: 0.06,
    radialSegments: 12,
  );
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

  /// Traffic-light controllers for the whole city (traffic and the
  /// examiner need them everywhere); the light heads are built per tile.
  void _junctions() {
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
    }
  }

  /// Light heads, signs and stop lines at the junctions of tile [k].
  void _controlsOf(int k, _Tile tile) {
    final into = tile.node;
    final paint = MeshAcc(ground: true);
    for (final n in _nodesOf[k] ?? const <int>[]) {
      final es = map.incident[n]!;
      final j = junctions[n];
      if (j != null) {
        for (final e in es) {
          if (e.oneWay && e.a == n) continue; // nobody arrives on this one
          final ap = approach(e, n);
          final right = vm.Vector2(ap.dir.y, -ap.dir.x);
          final at = clearSpot(ap.pos + right * (e.width / 2 + 0.6), right);
          if (at == null) continue;
          addProp(at, 0.15);
          final head = LightHead(n, j.groupOfEdge[e.id]!);
          final node = Node()
            ..position = vm.Vector3(at.x, 0, at.y)
            ..rotation = facing(-ap.dir);
          node
            ..add(
              Node(mesh: Mesh(_poleGeo, m.pole))
                ..position = vm.Vector3(0, 1.6, 0)
                ..scale = vm.Vector3(1, 3.2, 1),
            )
            ..add(
              Node(mesh: Mesh(_headGeo, m.darkBox))
                ..position = vm.Vector3(0, 3.6, 0),
            );
          for (final (y, list, mat) in [
            (3.92, head.red, m.redOff),
            (3.6, head.amber, m.amberOff),
            (3.28, head.green, m.greenOff),
          ]) {
            final mesh = Mesh(_bulbGeo, mat);
            list.add(mesh.primitives.first);
            node.add(
              Node(mesh: mesh)
                ..position = vm.Vector3(0, y, 0.14)
                ..rotation = _toFront,
            );
          }
          j.heads.add(head);
          tile.heads.add((j, head));
          into.add(node);
          _stopLine(paint, e, ap, dashed: false);
          _zebra(paint, e, ap);
        }
      }
      // A real crossing (three streets or more) with nothing to regulate it:
      // priority to the right, announced by its sign.
      final crossing = j == null && es.where((x) => x.drivable && !x.roundabout).length >= 3;
      for (final e in es) {
        final c = map.control(e, n);
        if (c == Control.stop ||
            c == Control.giveWay ||
            c == Control.roundabout) {
          if (!(e.oneWay && e.a == n)) {
            final ap = approach(e, n);
            _sign(into, e, ap, c == Control.stop ? Sign.stop : Sign.giveWay);
            if (c == Control.roundabout)
              _sign(into, e, ap, Sign.roundaboutMandatory, up: 0.9);
            _stopLine(paint, e, ap, dashed: c != Control.stop);
          }
        } else if (c == Control.none &&
            crossing &&
            e.drivable &&
            !e.roundabout &&
            e.length > 30 &&
            !(e.oneWay && e.a == n) &&
            // Phones: on the main streets only (fewer objects to draw).
            (!lite || e.rank >= 2)) {
          final ap = approach(e, n);
          // About 10 m before the junction, on the right-hand verge.
          final s = (ap.s + (e.b == n ? -10.0 : 10.0)).clamp(0.0, e.length);
          _sign(into, e, (pos: e.at(s), dir: ap.dir, s: s), Sign.priorityRight);
        }
        // No-entry at the far end of one-way streets.
        if (e.b == n &&
            e.a != n &&
            e.oneWay &&
            !e.roundabout &&
            e.drivable &&
            e.length > 20) {
          final s = e.length - math.min(stopLineDistance(e.b), e.length * 0.4);
          final dir = -e.dirAt(s);
          _sign(into, e, (pos: e.at(s), dir: dir, s: s), Sign.noEntry);
        }
      }
    }
    final g = paint.build();
    if (g != null) into.add(Node(mesh: Mesh(g, m.paint)));
  }

  // ------------------------------------------------- street and place names

  Future<void> _labelChain = Future.value();

  /// Blue name plates at the corners of the junctions of tile [k] (one per
  /// street, parallel to it, so drivers on the cross street read it) and a
  /// sign in front of every named place.
  Future<void> _labelsOf(int k, Node into) async {
    final todo = <(String, Node, double)>[];
    final plates = <vm.Vector2>[];
    for (final n in _nodesOf[k] ?? const <int>[]) {
      final es = map.incident[n]!;
      if (es.length < 3) continue;
      final done = <String>{};
      for (final e in es) {
        final name = e.name;
        if (name == null || !e.drivable || e.length < 18 || !done.add(name))
          continue;
        final ap = approach(e, n);
        final right = vm.Vector2(ap.dir.y, -ap.dir.x);
        final at = ap.pos + right * (e.width / 2 + 1.1) - ap.dir * 1.5;
        if (plates.any((p) => (p - at).length < 8) ||
            _inBuilding(at, 0.2) ||
            onRoad(at))
          continue;
        plates.add(at);
        addProp(at, 0.12);
        todo.add((
          LabelTextures.streetKey(name),
          Node(name: 'plaque')
            ..position = vm.Vector3(at.x, 0, at.y)
            ..rotation = facing(right)
            ..add(
              Node(mesh: Mesh(_poleGeo, m.pole))
                ..position = vm.Vector3(0, 1.45, 0)
                ..scale = vm.Vector3(0.8, 2.9, 0.8),
            ),
          3.0,
        ));
      }
    }
    final signs = <vm.Vector2>[];
    for (final p in _poisOf[k] ?? const <Poi>[]) {
      if (p.kind == 'address' || p.name.trim().isEmpty) continue;
      final near = map.nearestEdge(p.pos, drivableOnly: true, radius: 70);
      if (near == null) continue;
      final e = near.edge;
      final dir = e.dirAt(near.s);
      final right = vm.Vector2(dir.y, -dir.x);
      final side = near.lateral >= 0 ? 1.0 : -1.0;
      final at = e.at(near.s) + right * (side * (e.width / 2 + 2.6));
      if (signs.any((q) => (q - at).length < 22) ||
          plates.any((q) => (q - at).length < 4))
        continue;
      if (_inBuilding(at, 0.3) || onRoad(at, margin: 1.8)) continue;
      signs.add(at);
      final side2 = vm.Vector2(dir.x, dir.y);
      addProp(at + side2 * 1.5, 0.15);
      addProp(at - side2 * 1.5, 0.15);
      todo.add((
        LabelTextures.placeKey(p.name, p.kind),
        Node(name: 'lieu')
          ..position = vm.Vector3(at.x, 0, at.y)
          ..rotation = facing(dir)
          ..add(
            Node(mesh: Mesh(_poleGeo, m.pole))
              ..position = vm.Vector3(-1.5, 1.2, 0)
              ..scale = vm.Vector3(1.1, 2.4, 1.1),
          )
          ..add(
            Node(mesh: Mesh(_poleGeo, m.pole))
              ..position = vm.Vector3(1.5, 1.2, 0)
              ..scale = vm.Vector3(1.1, 2.4, 1.1),
          ),
        2.75,
      ));
    }
    if (todo.isEmpty) return;
    await labels.prepare([for (final t in todo) t.$1]);
    if (_disposed) return;
    for (final (key, node, y) in todo) {
      final l = labels[key];
      if (l == null) continue;
      into.add(
        node
          ..add(Node(mesh: Mesh(l.geo, l.mat))..position = vm.Vector3(0, y, 0)),
      );
    }
  }

  void _sign(
    Node into,
    Edge e,
    ({vm.Vector2 pos, vm.Vector2 dir, double s}) ap,
    Sign sign, {
    double up = 0,
  }) {
    final right = vm.Vector2(ap.dir.y, -ap.dir.x);
    // Never in the roadway (a cross street, a junction, the other
    // carriageway of a boulevard): moved back onto the verge, or dropped.
    final at = clearSpot(ap.pos + right * (e.width / 2 + 0.7), right);
    if (at == null) return;
    addProp(at, 0.12);
    into.add(
      Node()
        ..position = vm.Vector3(at.x, 0, at.y)
        ..rotation = facing(-ap.dir)
        ..add(
          Node(mesh: Mesh(_poleGeo, m.pole))
            ..position = vm.Vector3(0, 1.1 + up / 2, -0.03)
            ..scale = vm.Vector3(0.7, 2.2 + up, 0.7),
        )
        ..add(
          Node(mesh: Mesh(_signGeo, signs.material(sign)))
            ..position = vm.Vector3(0, 2.2 + up, 0.02),
        ),
    );
  }

  /// Pedestrian crossing (white bars) just past the stop line, across the
  /// whole road.
  void _zebra(
    MeshAcc acc,
    Edge e,
    ({vm.Vector2 pos, vm.Vector2 dir, double s}) ap,
  ) {
    final right = vm.Vector2(ap.dir.y, -ap.dir.x);
    final c = ap.pos + ap.dir * 2.2;
    final half = e.width / 2 - 0.4;
    for (var o = -half; o < half - 0.3; o += 1.1) {
      final a = c + right * (o + 0.3) - ap.dir * 1.3,
          b = c + right * (o + 0.3) + ap.dir * 1.3;
      _ribbon(acc, [a, b], 0.55, 0);
    }
  }

  void _stopLine(
    MeshAcc acc,
    Edge e,
    ({vm.Vector2 pos, vm.Vector2 dir, double s}) ap, {
    required bool dashed,
  }) {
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

/// One built tile of the city.
class _Tile {
  _Tile(this.ix, this.iz, this.node);
  final int ix, iz;
  final Node node;

  /// Buildings this tile added to the map's collision grid (whole cities).
  List<Building> buildings = const [];

  /// Light heads this tile added to the junction controllers.
  final List<(Junction, LightHead)> heads = [];
}
