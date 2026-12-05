import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:flutter/services.dart' show rootBundle;
import 'package:vector_math/vector_math.dart' as vm;

/// How a junction is controlled for traffic arriving on one edge.
enum Control { none, light, stop, giveWay, roundabout }

/// A road between two graph nodes. Its points run from [a] to [b]; a one-way
/// road is driven only in that direction.
class Edge {
  Edge(
    this.id,
    this.a,
    this.b,
    this.pts,
    this.width,
    this.rank,
    this.name,
    this.oneWay,
    this.roundabout,
    this.sand,
    this.maxSpeed,
    this.drivable,
  ) {
    var len = 0.0;
    cum.add(0);
    for (var i = 1; i < pts.length; i++) {
      len += (pts[i] - pts[i - 1]).length;
      cum.add(len);
    }
    length = len;
  }

  final int id, a, b;
  final List<vm.Vector2> pts;
  final double width;
  final int rank;
  final String? name;
  final bool oneWay, roundabout, sand, drivable;

  /// Posted limit in km/h (OSM value, or the urban default).
  final int maxSpeed;
  final List<double> cum = [];
  late final double length;

  int other(int n) => n == a ? b : a;

  /// Lanes in each direction: one-way roads keep everything for one side.
  bool get twoWay => !oneWay;

  /// Point at distance [s] from node [a] (clamped).
  vm.Vector2 at(double s) {
    s = s.clamp(0.0, length);
    var i = 1;
    while (i < cum.length - 1 && cum[i] < s) {
      i++;
    }
    final seg = cum[i] - cum[i - 1];
    final f = seg <= 0 ? 0.0 : (s - cum[i - 1]) / seg;
    return pts[i - 1] + (pts[i] - pts[i - 1]) * f;
  }

  /// Unit direction (from a to b) at distance [s].
  vm.Vector2 dirAt(double s) {
    s = s.clamp(0.0, length);
    var i = 1;
    while (i < cum.length - 1 && cum[i] < s) {
      i++;
    }
    final d = pts[i] - pts[i - 1];
    return d.length2 > 0 ? d.normalized() : vm.Vector2(1, 0);
  }

  /// Closest point on the edge to [p]: distance along, signed lateral offset
  /// (positive = right side when travelling a→b) and distance.
  ({double s, double lateral, double dist}) project(vm.Vector2 p) {
    var best = double.infinity, bs = 0.0, bl = 0.0;
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], d = pts[i] - a;
      final l2 = d.length2;
      final t = l2 == 0 ? 0.0 : ((p - a).dot(d) / l2).clamp(0.0, 1.0);
      final q = a + d * t;
      final dist = (p - q).length;
      if (dist < best) {
        best = dist;
        bs = cum[i - 1] + math.sqrt(l2) * t;
        // Right of direction (dx, dz) in an x-east, z-north plane is
        // (dz, -dx).
        final rx = d.y, rz = -d.x;
        final cross = (p.x - q.x) * rx + (p.y - q.y) * rz;
        bl = cross >= 0 ? dist : -dist;
      }
    }
    return (s: bs, lateral: bl, dist: best);
  }
}

class Building {
  Building(this.height, this.style, this.ring, this.tris) {
    var x0 = double.infinity, z0 = double.infinity;
    var x1 = -double.infinity, z1 = -double.infinity;
    for (final p in ring) {
      x0 = math.min(x0, p.x);
      z0 = math.min(z0, p.y);
      x1 = math.max(x1, p.x);
      z1 = math.max(z1, p.y);
    }
    min = vm.Vector2(x0, z0);
    max = vm.Vector2(x1, z1);
  }
  final double height;
  final int style;
  final List<vm.Vector2> ring;
  final List<int> tris;
  late final vm.Vector2 min, max;

  vm.Vector2 get centre => (min + max) * 0.5;
}

class AreaPoly {
  AreaPoly(this.kind, this.ring, this.tris);
  final String kind;
  final List<vm.Vector2> ring;
  final List<int> tris;
}

class Poi {
  Poi(this.name, this.kind, this.pos);
  final String name, kind;
  final vm.Vector2 pos;
}

/// One step of a route: drive [edge] from node [from] to node [to].
class RouteStep {
  RouteStep(this.edge, this.from, this.to);
  final Edge edge;
  final int from, to;
}

/// The city loaded from `assets/city/*.json` (see tool/osm_to_city.py).
class CityMap {
  CityMap._();

  late final String name, attribution;
  late final vm.Vector2 boundsMin, boundsMax;
  final List<vm.Vector2> nodes = [];
  final List<Edge> edges = [];
  final Map<int, List<Edge>> incident = {};
  final Set<int> lightNodes = {};

  /// Control at node for traffic arriving on an edge: key = edgeId * 100000 + node.
  final Map<int, Control> _control = {};
  final List<Building> buildings = [];
  final List<AreaPoly> areas = [];
  AreaPoly? sea;
  final List<List<vm.Vector2>> rails = [];
  final List<vm.Vector2> trees = [];
  final List<Poi> pois = [];

  // Spatial hash for edges and buildings (cell size in metres).
  static const cell = 40.0;
  final Map<int, List<Edge>> _edgeGrid = {};
  final Map<int, List<Building>> _bGrid = {};

  static int _key(int cx, int cz) => (cx + 5000) * 10000 + (cz + 5000);

  static Future<CityMap> load(String asset) async {
    final text = await rootBundle.loadString(asset);
    // Native: decode off the UI thread (big cities are over 1 MB of JSON).
    final j = (kIsWeb ? jsonDecode(text) : await compute(jsonDecode, text)) as Map<String, dynamic>;
    return CityMap._()..parse(j);
  }

  /// Builds the map from an already decoded JSON object.
  factory CityMap.fromJson(Map<String, dynamic> j) => CityMap._()..parse(j);

  void parse(Map<String, dynamic> j) {
    double d(num v) => v / 10.0;
    List<vm.Vector2> ring(List<dynamic> flat) => [
      for (var i = 0; i + 1 < flat.length; i += 2)
        vm.Vector2(d(flat[i] as num), d(flat[i + 1] as num)),
    ];

    name = j['name'] as String;
    attribution = j['attribution'] as String;
    final b = (j['bounds'] as List).cast<num>();
    boundsMin = vm.Vector2(d(b[0]), d(b[1]));
    boundsMax = vm.Vector2(d(b[2]), d(b[3]));
    nodes.addAll(ring(j['nodes'] as List));
    final names = (j['names'] as List).cast<String>();
    final rawEdges = j['edges'] as List;
    for (var i = 0; i < rawEdges.length; i++) {
      final e = rawEdges[i] as List;
      final a = e[0] as int, bb = e[1] as int;
      final pts = [nodes[a], ...ring(e[2] as List), nodes[bb]];
      final rank = e[4] as int;
      final v = e[9] as int;
      final edge = Edge(
        i,
        a,
        bb,
        pts,
        (e[3] as num).toDouble(),
        rank,
        (e[5] as int) >= 0 ? names[e[5] as int] : null,
        e[6] == 1,
        e[7] == 1,
        e[8] == 1,
        v > 0 ? v : (rank >= 3 ? 50 : (rank == 0 ? 30 : 40)),
        e[10] == 1,
      );
      edges.add(edge);
      incident.putIfAbsent(a, () => []).add(edge);
      incident.putIfAbsent(bb, () => []).add(edge);
    }
    for (final n in (j['lights'] as List).cast<int>()) {
      lightNodes.add(n);
      for (final e in incident[n] ?? const <Edge>[]) {
        _control[e.id * 100000 + n] = Control.light;
      }
    }
    for (final s in (j['stops'] as List)) {
      _control[(s[0] as int) * 100000 + (s[1] as int)] = Control.stop;
    }
    for (final s in (j['yields'] as List)) {
      final e = edges[s[0] as int];
      final n = s[1] as int;
      final ring = (incident[n] ?? const <Edge>[]).any((x) => x.roundabout);
      _control[e.id * 100000 + n] = ring ? Control.roundabout : Control.giveWay;
    }
    for (final raw in (j['buildings'] as List)) {
      final r = raw as List;
      buildings.add(
        Building(
          d(r[0] as num),
          r[1] as int,
          ring(r[2] as List),
          (r[3] as List).cast<int>(),
        ),
      );
    }
    for (final raw in (j['areas'] as List)) {
      final r = raw as List;
      areas.add(
        AreaPoly(r[0] as String, ring(r[1] as List), (r[2] as List).cast<int>()),
      );
    }
    final s = j['sea'] as List;
    if (s.length == 2) {
      sea = AreaPoly('sea', ring(s[0] as List), (s[1] as List).cast<int>());
    }
    for (final r in (j['rails'] as List)) {
      rails.add(ring(r as List));
    }
    trees.addAll(ring(j['trees'] as List));
    for (final raw in (j['pois'] as List)) {
      final r = raw as List;
      pois.add(
        Poi(
          r[0] as String,
          r[1] as String,
          vm.Vector2(d(r[2] as num), d(r[3] as num)),
        ),
      );
    }
    _index();
  }

  void _index() {
    for (final e in edges) {
      final pad = e.width / 2 + 2;
      var x0 = double.infinity, z0 = double.infinity;
      var x1 = -double.infinity, z1 = -double.infinity;
      for (final p in e.pts) {
        x0 = math.min(x0, p.x);
        z0 = math.min(z0, p.y);
        x1 = math.max(x1, p.x);
        z1 = math.max(z1, p.y);
      }
      for (var cx = ((x0 - pad) / cell).floor();
          cx <= ((x1 + pad) / cell).floor();
          cx++) {
        for (var cz = ((z0 - pad) / cell).floor();
            cz <= ((z1 + pad) / cell).floor();
            cz++) {
          _edgeGrid.putIfAbsent(_key(cx, cz), () => []).add(e);
        }
      }
    }
    for (final b in buildings) {
      for (var cx = (b.min.x / cell).floor(); cx <= (b.max.x / cell).floor(); cx++) {
        for (var cz = (b.min.y / cell).floor();
            cz <= (b.max.y / cell).floor();
            cz++) {
          _bGrid.putIfAbsent(_key(cx, cz), () => []).add(b);
        }
      }
    }
  }

  Control control(Edge e, int node) =>
      _control[e.id * 100000 + node] ?? Control.none;

  /// Edges whose cell neighbourhood contains [p].
  Iterable<Edge> edgesNear(vm.Vector2 p, [double r = 0]) sync* {
    final seen = <int>{};
    final k = (r / cell).ceil();
    final cx = (p.x / cell).floor(), cz = (p.y / cell).floor();
    for (var x = cx - k; x <= cx + k; x++) {
      for (var z = cz - k; z <= cz + k; z++) {
        for (final e in _edgeGrid[_key(x, z)] ?? const <Edge>[]) {
          if (seen.add(e.id)) yield e;
        }
      }
    }
  }

  Iterable<Building> buildingsNear(vm.Vector2 p) =>
      _bGrid[_key((p.x / cell).floor(), (p.y / cell).floor())] ??
      const <Building>[];

  /// Nearest road to [p], with projection details.
  ({Edge edge, double s, double lateral, double dist})? nearestEdge(
    vm.Vector2 p, {
    bool drivableOnly = false,
    double radius = 0,
  }) {
    ({Edge edge, double s, double lateral, double dist})? best;
    for (final e in edgesNear(p, radius)) {
      if (drivableOnly && !e.drivable) continue;
      final pr = e.project(p);
      if (best == null || pr.dist < best.dist) {
        best = (edge: e, s: pr.s, lateral: pr.lateral, dist: pr.dist);
      }
    }
    return best;
  }

  /// Whether traffic may drive [e] starting from node [from].
  bool canDrive(Edge e, int from) => !e.oneWay || e.a == from;

  /// Shortest drivable route from node [start] to node [goal]. If
  /// [avoidFirst] is given, the route may not start along it.
  List<RouteStep>? route(int start, int goal, {Edge? avoidFirst}) {
    final dist = <int, double>{start: 0};
    final prev = <int, RouteStep>{};
    final queue = SplayTreeSet<(double, int)>((x, y) {
      final c = x.$1.compareTo(y.$1);
      return c != 0 ? c : x.$2.compareTo(y.$2);
    })..add((0, start));
    while (queue.isNotEmpty) {
      final cur = queue.first;
      queue.remove(cur);
      final n = cur.$2;
      if (n == goal) break;
      if (cur.$1 > (dist[n] ?? double.infinity)) continue;
      for (final e in incident[n] ?? const <Edge>[]) {
        if (!e.drivable || !canDrive(e, n)) continue;
        if (n == start && identical(e, avoidFirst)) continue;
        final m = e.other(n);
        // Prefer larger roads a little, like a sensible examiner would.
        final cost = e.length * (e.rank >= 3 ? 0.85 : (e.sand ? 1.4 : 1.0));
        final nd = cur.$1 + cost;
        if (nd < (dist[m] ?? double.infinity)) {
          dist[m] = nd;
          prev[m] = RouteStep(e, n, m);
          queue.add((nd, m));
        }
      }
    }
    if (!prev.containsKey(goal) && start != goal) return null;
    final steps = <RouteStep>[];
    var n = goal;
    while (n != start) {
      final s = prev[n]!;
      steps.add(s);
      n = s.from;
    }
    return steps.reversed.toList();
  }

  /// Graph node nearest to [p] that has at least one drivable edge.
  int nearestNode(vm.Vector2 p) {
    var best = -1;
    var bd = double.infinity;
    for (var i = 0; i < nodes.length; i++) {
      final es = incident[i];
      if (es == null || !es.any((e) => e.drivable)) continue;
      final d = (nodes[i] - p).length2;
      if (d < bd) {
        bd = d;
        best = i;
      }
    }
    return best;
  }

  /// Direction of travel when leaving [n] along [e].
  vm.Vector2 leaveDir(Edge e, int n) {
    if (n == e.a) return e.dirAt(math.min(6, e.length / 2));
    return -e.dirAt(math.max(0, e.length - 6));
  }

  /// Direction of travel when arriving at [n] along [e].
  vm.Vector2 arriveDir(Edge e, int n) {
    if (n == e.b) return e.dirAt(math.max(0, e.length - 6));
    return -e.dirAt(math.min(6, e.length / 2));
  }
}

/// Signed turn angle (radians, positive = right) from direction [a] to [b]
/// in the x-east, z-north plane.
double turnAngle(vm.Vector2 a, vm.Vector2 b) {
  // Right turn when heading north (0,1) to east (1,0): cross = a.y*b.x - a.x*b.y
  final cross = a.y * b.x - a.x * b.y;
  return math.atan2(cross, a.dot(b));
}
