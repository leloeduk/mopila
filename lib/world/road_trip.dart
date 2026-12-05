import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;

import '../app_state.dart';
import '../drive/city_map.dart';
import 'regions.dart';

/// One leg of a national road (town to town), generated as a road map the
/// city engine can drive: the departure town, the national road through
/// savanna or forest with a village half-way, and the arrival town.
///
/// The real distance is compressed (a 60 km leg is driven in about 3 km) so
/// a leg takes a few minutes; the compass direction is the real one.
class TripLeg {
  const TripLeg(this.corridor, this.index);
  final Corridor corridor;
  final int index;

  Waypoint get from => corridor.stops[index];
  Waypoint get to => corridor.stops[index + 1];
  double get realKm => corridor.legKm(index);

  /// Length driven in the game, metres.
  double get length => (realKm * 32).clamp(2200.0, 4600.0);

  L get title => L('${from.name} → ${to.name}', '${from.name} → ${to.name}');

  static const _town = 520.0;

  /// The map, in the same JSON layout as assets/city/*.json.
  Map<String, dynamic> buildJson() => _TripBuilder(this).build();
}

int _dm(double v) => (v * 10).round();

class _TripBuilder {
  _TripBuilder(this.leg)
    : rng = math.Random(leg.corridor.id.hashCode * 31 + leg.index),
      total = leg.length {
    final f = leg.from, t = leg.to;
    final dx = (t.lon - f.lon) * math.cos(f.lat * math.pi / 180), dz = t.lat - f.lat;
    dir = vm.Vector2(dx, dz)..normalize();
    if (dir.length2 < 0.5) dir = vm.Vector2(0, 1);
    perp = vm.Vector2(dir.y, -dir.x);
    _phase = [for (var i = 0; i < 4; i++) rng.nextDouble() * math.pi * 2];
  }

  final TripLeg leg;
  final math.Random rng;
  final double total;
  late vm.Vector2 dir, perp;
  late final List<double> _phase;

  final nodes = <vm.Vector2>[];
  final names = <String>['RN', 'Rue du Marché', 'Avenue de la Gare', 'Rue de l\'École', 'Rue de l\'Église'];
  final edges = <List<dynamic>>[];
  final lights = <int>[];
  final stops = <List<int>>[];
  final buildings = <List<dynamic>>[];
  final areas = <List<dynamic>>[];
  final trees = <int>[];
  final pois = <List<dynamic>>[];
  final List<vm.Vector2> _obstacles = []; // building centres (keep trees out)

  int get townLimit => leg.corridor.country.townLimit;
  int get roadLimit => leg.corridor.country.roadLimit;

  bool inTown(double s) => s < TripLeg._town || s > total - TripLeg._town;
  bool inVillage(double s) => (s - total / 2).abs() < 190;
  /// The stretch into a "forest" town is forest; leaving one, the forest
  /// thins out after a while.
  bool forestAt(double s) => leg.to.forest || (leg.from.forest && s < total * 0.4);

  /// Winding of the road: 0 in towns, smooth bends in the countryside.
  double _offset(double s) {
    double ramp(double x) => (x / 350).clamp(0.0, 1.0);
    final k = math.min(ramp(s - TripLeg._town), ramp(total - TripLeg._town - s));
    final v = math.min(1.0, (s - total / 2).abs() / 260);
    final w = 70 * math.sin(s / 900 * math.pi * 2 + _phase[0]) +
        28 * math.sin(s / 340 * math.pi * 2 + _phase[1]) +
        10 * math.sin(s / 150 * math.pi * 2 + _phase[2]);
    return w * k * (0.35 + 0.65 * v);
  }

  vm.Vector2 at(double s) => dir * s + perp * _offset(s);

  vm.Vector2 tangent(double s) => (at(s + 2) - at(s - 2)).normalized();

  int node(vm.Vector2 p) {
    nodes.add(p);
    return nodes.length - 1;
  }

  void edge(int a, int b, List<vm.Vector2> inner, double width, int rank, int name, int vmax) {
    edges.add([
      a,
      b,
      [for (final p in inner) ...[_dm(p.x), _dm(p.y)]],
      width,
      rank,
      name,
      0,
      0,
      0,
      vmax,
      1,
    ]);
  }

  Map<String, dynamic> build() {
    // ---- Main road: split at side streets, at zone changes and every 180 m
    // (short edges let traffic spawn near the player).
    final cuts = <double>{0, total};
    final side = <double, int>{}; // s -> which sides get a street (1 right, -1 left, 2 both)
    for (final s in [130.0, 250.0, 380.0]) {
      side[s] = s == 250 ? 2 : (s == 130 ? 1 : -1);
      side[total - s] = s == 250 ? 2 : (s == 130 ? -1 : 1);
    }
    side[total / 2 - 90] = 1;
    side[total / 2 + 70] = -1;
    cuts.addAll(side.keys);
    cuts.addAll([TripLeg._town, total - TripLeg._town, total / 2 - 190, total / 2 + 190]);
    final sorted = cuts.toList()..sort();
    final fine = <double>[];
    for (var i = 0; i + 1 < sorted.length; i++) {
      fine.add(sorted[i]);
      final gap = sorted[i + 1] - sorted[i];
      final n = (gap / 180).floor();
      for (var k = 1; k <= n; k++) {
        if (gap * k / (n + 1) > 20) fine.add(sorted[i] + gap * k / (n + 1));
      }
    }
    fine.add(total);
    final nodeAt = <double, int>{};
    for (final s in fine) {
      nodeAt[s] = node(at(s));
    }
    for (var i = 0; i + 1 < fine.length; i++) {
      final s0 = fine[i], s1 = fine[i + 1];
      final inner = <vm.Vector2>[];
      for (var s = s0 + 15; s < s1 - 5; s += 15) {
        inner.add(at(s));
      }
      final mid = (s0 + s1) / 2;
      final limit = inTown(mid) || inVillage(mid) ? townLimit : roadLimit;
      edge(nodeAt[s0]!, nodeAt[s1]!, inner, inTown(mid) ? 11 : 9, 4, 0, limit);
    }

    // ---- Side streets (stop sign where they meet the national road).
    var street = 1;
    for (final e in side.entries) {
      final s = e.key;
      final n = nodeAt[s]!;
      final t = tangent(s);
      final normal = vm.Vector2(t.y, -t.x);
      final crossing = e.value == 2;
      for (final sgn in crossing ? [1, -1] : [e.value]) {
        final len = 80 + rng.nextDouble() * 60;
        final end = node(at(s) + normal * (len * sgn));
        final mid = at(s) + normal * (len * sgn * 0.5);
        edge(n, end, [mid], 6.5, 1, street, 30);
        final k = edges.length - 1;
        if (!crossing) stops.add([k, n]);
        _streetHouses(at(s), normal * sgn.toDouble(), len, t);
      }
      street = street % 4 + 1;
      if (crossing) lights.add(n);
    }

    // ---- Buildings along the road in towns and the village.
    for (final sgn in [1, -1]) {
      _rowAlong(0, TripLeg._town - 20, sgn, big: true);
      _rowAlong(total - TripLeg._town + 20, total, sgn, big: true);
      _rowAlong(total / 2 - 180, total / 2 + 180, sgn, big: false, sparse: true);
    }
    // A few farms in the countryside.
    for (var s = TripLeg._town + 200; s < total - TripLeg._town - 200; s += 260 + rng.nextDouble() * 300) {
      if (inVillage(s)) continue;
      final sgn = rng.nextBool() ? 1 : -1;
      final t = tangent(s);
      _box(at(s) + vm.Vector2(t.y, -t.x) * (sgn * (16 + rng.nextDouble() * 10)), t, 8, 6, 1, 1);
    }

    // ---- Landscape: grass or forest strips along the road, trees.
    for (var s = 0.0; s < total; s += 100) {
      final s1 = math.min(total, s + 100);
      final kind = inTown((s + s1) / 2) ? 'lot' : (forestAt(s) ? 'park' : 'grass');
      for (final sgn in [1, -1]) {
        final a0 = at(s), a1 = at(s1);
        final t0 = tangent(s), t1 = tangent(s1);
        final n0 = vm.Vector2(t0.y, -t0.x) * sgn.toDouble(), n1 = vm.Vector2(t1.y, -t1.x) * sgn.toDouble();
        final near = kind == 'lot' ? 7.0 : 6.5;
        final far = kind == 'lot' ? 30.0 : 220.0;
        final ring = [a0 + n0 * near, a1 + n1 * near, a1 + n1 * far, a0 + n0 * far];
        areas.add([
          kind,
          [for (final p in ring) ...[_dm(p.x), _dm(p.y)]],
          [0, 1, 2, 0, 2, 3],
        ]);
      }
    }
    _trees();

    // ---- Places.
    final a = at(0), b = at(total);
    pois
      ..add([leg.from.name, 'town', _dm(a.x), _dm(a.y)])
      ..add([leg.to.name, 'town', _dm(b.x), _dm(b.y)])
      ..add(['Station-service', 'fuel', _dm(at(300).x + perp.x * 14), _dm(at(300).y + perp.y * 14)])
      ..add(['Village', 'village', _dm(at(total / 2).x), _dm(at(total / 2).y)]);

    var x0 = double.infinity, z0 = double.infinity, x1 = -double.infinity, z1 = -double.infinity;
    for (final p in nodes) {
      x0 = math.min(x0, p.x);
      z0 = math.min(z0, p.y);
      x1 = math.max(x1, p.x);
      z1 = math.max(z1, p.y);
    }
    return {
      'name': '${leg.from.name} → ${leg.to.name}',
      'attribution': 'Mopila',
      'origin': [leg.from.lat, leg.from.lon],
      'bounds': [_dm(x0 - 60), _dm(z0 - 60), _dm(x1 + 60), _dm(z1 + 60)],
      'nodes': [for (final p in nodes) ...[_dm(p.x), _dm(p.y)]],
      'names': names,
      'edges': edges,
      'lights': lights,
      'lightSource': [for (final _ in lights) 'sim'],
      'stops': stops,
      'yields': <List<int>>[],
      'buildings': buildings,
      'areas': areas,
      'sea': <dynamic>[],
      'rails': <dynamic>[],
      'trees': trees,
      'pois': pois,
    };
  }

  /// A rectangular building centred at [c], facing along [t].
  void _box(vm.Vector2 c, vm.Vector2 t, double w, double d, int floors, int style) {
    final n = vm.Vector2(t.y, -t.x);
    final hw = t * (w / 2), hd = n * (d / 2);
    final ring = [c - hw - hd, c + hw - hd, c + hw + hd, c - hw + hd];
    // Counter-clockwise (x east, z north).
    var area = 0.0;
    for (var i = 0; i < 4; i++) {
      final p = ring[i], q = ring[(i + 1) % 4];
      area += p.x * q.y - q.x * p.y;
    }
    final r = area > 0 ? ring : ring.reversed.toList();
    final h = floors * 3.1 + rng.nextDouble() * 0.7;
    buildings.add([
      _dm(h),
      style,
      [for (final p in r) ...[_dm(p.x), _dm(p.y)]],
      [0, 1, 2, 0, 2, 3],
    ]);
    _obstacles.add(c);
  }

  /// Shops and houses lining the road between [s0] and [s1] on side [sgn].
  void _rowAlong(double s0, double s1, int sgn, {required bool big, bool sparse = false}) {
    var s = s0 + 8;
    while (s < s1 - 8) {
      final w = 8 + rng.nextDouble() * 7;
      final nearStreet = [130.0, 250.0, 380.0, total - 130, total - 250, total - 380, total / 2 - 90, total / 2 + 70]
          .any((j) => (j - s).abs() < w / 2 + 9);
      if (!nearStreet && (!sparse || rng.nextDouble() < 0.6)) {
        final t = tangent(s);
        final d = 8 + rng.nextDouble() * 6;
        final setback = (big ? 5.5 : 4.0) + 5.5 + d / 2 + rng.nextDouble() * 2;
        final c = at(s) + vm.Vector2(t.y, -t.x) * (setback * sgn);
        final floors = big ? 1 + rng.nextInt(rng.nextDouble() < 0.3 ? 4 : 2) : 1;
        final style = big ? [1, 3, 3, 2, 4][rng.nextInt(5)] : 1;
        _box(c, t, w, d, floors, style);
      }
      s += w + (sparse ? 10 + rng.nextDouble() * 18 : 2 + rng.nextDouble() * 5);
    }
  }

  /// Houses on both sides of a side street from [start] along [normal].
  void _streetHouses(vm.Vector2 start, vm.Vector2 normal, double len, vm.Vector2 roadDir) {
    for (var d = 22.0; d < len - 6; d += 16 + rng.nextDouble() * 6) {
      for (final sgn in [1, -1]) {
        if (rng.nextDouble() < 0.25) continue;
        final c = start + normal * d + roadDir * (sgn * (3.25 + 3 + 5));
        _box(c, normal, 9 + rng.nextDouble() * 3, 8, rng.nextDouble() < 0.2 ? 2 : 1, 1);
      }
    }
  }

  void _trees() {
    var count = 0;
    for (var s = 30.0; s < total - 30 && count < 2600; s += 1) {
      final town = inTown(s) || inVillage(s);
      final forest = forestAt(s);
      final density = town ? 0.04 : (forest ? 0.9 : 0.22);
      if (rng.nextDouble() > density) continue;
      final t = tangent(s);
      final n = vm.Vector2(t.y, -t.x);
      final sgn = rng.nextBool() ? 1 : -1;
      final dist = (town ? 9.0 : 11.0) + math.pow(rng.nextDouble(), forest ? 1.2 : 0.8) * (forest ? 120 : 160);
      final p = at(s) + n * (dist * sgn);
      if (_obstacles.any((o) => (o - p).length2 < 120)) continue;
      trees.addAll([_dm(p.x), _dm(p.y)]);
      count++;
    }
  }
}

/// Builds the drivable map of a leg.
CityMap tripMap(TripLeg leg) => CityMap.fromJson(leg.buildJson());
