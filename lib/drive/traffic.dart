import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../game/builders.dart';
import 'city_map.dart';
import 'ground.dart';
import 'city_world.dart';
import 'drive_game.dart';
import 'glb_models.dart';
import 'people.dart';

/// A place on an AI car's path where it may have to stop.
class Gate {
  Gate(this.s, this.node, this.edge, this.control);
  final double s; // path distance of the stop line
  final int node;
  final Edge edge;
  final Control control;
  bool cleared = false;
  double waited = 0;
}

class AiCar {
  AiCar(this.v, this.halfLength, this.kind);
  final Vehicle v;
  final double halfLength;
  final String kind;

  /// Half the body's width (m).
  double get halfWidth => switch (kind) { 'moto' || 'bike' => 0.5, 'bus' || 'truck' => 1.3, _ => 0.95 };
  bool active = false;
  final List<vm.Vector2> path = [];
  final List<double> cum = [];
  final List<Gate> gates = [];
  double s = 0, speed = 0, desired = 10, heading = 0, spin = 0;
  vm.Vector2 pos = vm.Vector2.zero();
  Edge? lastEdge;
  int lastNode = -1;
  int signal = 0;
  double stuck = 0;
  Node get node => v.root;

  /// A cyclist's legs, turned as the bike rolls.
  Pedaler? pedal;

  /// Police patrols: the light bar (flashing while [siren]).
  PhysicallyBasedMaterial? red, blue;
  bool siren = false;

  /// Two-wheelers lean into the bends (radians), from the turn rate.
  double lean = 0, lastHeading = 0;

  /// Node this car will reach next, and its distance.
  Gate? get nextGate {
    for (final g in gates) {
      if (!g.cleared) return g;
    }
    return null;
  }

  vm.Vector2 get forward => vm.Vector2(math.sin(heading), math.cos(heading));

  vm.Vector2 _at(double d) {
    if (path.isEmpty) return pos;
    d = d.clamp(0.0, cum.last);
    var i = 1;
    while (i < cum.length - 1 && cum[i] < d) {
      i++;
    }
    final seg = cum[i] - cum[i - 1];
    final f = seg <= 0 ? 0.0 : (d - cum[i - 1]) / seg;
    return path[i - 1] + (path[i] - path[i - 1]) * f;
  }

  void _append(vm.Vector2 p) {
    if (path.isNotEmpty) {
      final d = (p - path.last).length;
      if (d < 0.05) return;
      cum.add(cum.last + d);
    } else {
      cum.add(0);
    }
    path.add(p);
  }

  double get remaining => path.isEmpty ? 0 : cum.last - s;
}

/// City traffic: cars follow lanes on the OSM graph, obey lights and signs,
/// keep their distance and yield at junctions.
class Traffic {
  Traffic(this.game, this.world, {this.taxi, this.highway = false, this.people, this.density = 1});

  /// People crossing the road right now: every vehicle stops for them.
  List<vm.Vector2> Function()? crossers;
  final DriveGame game;
  final CityWorld world;

  /// City id: sets the local taxi colours.
  final String? taxi;

  /// National road: more trucks, fewer taxis.
  final bool highway;

  /// Puts a driver behind the wheel of every vehicle.
  final PeopleKit? people;

  /// How busy the streets are: 1 normal, 2 busy, 2.5+ rush hour (traffic
  /// jams at the lights and on the avenues).
  final double density;
  CityMap get map => world.map;
  final List<AiCar> cars = [];
  final _rng = math.Random(21);
  double _dt = 1 / 60;

  void build() {
    final a = game.assets;
    final palette = [
      vm.Vector3(0.85, 0.85, 0.85),
      vm.Vector3(0.05, 0.05, 0.06),
      vm.Vector3(0.4, 0.41, 0.43),
      vm.Vector3(0.5, 0.05, 0.04),
      vm.Vector3(0.05, 0.12, 0.35),
      vm.Vector3(0.62, 0.62, 0.64),
      vm.Vector3(0.3, 0.2, 0.1),
    ].map(GameAssets.carPaint).toList();
    final taxiBlue = GameAssets.carPaint(vm.Vector3(0.02, 0.09, 0.36));
    final white = GameAssets.carPaint(vm.Vector3(0.9, 0.9, 0.9));
    final yellow = pbr(0.95, 0.75, 0.1, rough: 0.4);
    final shirts = [pbr(0.8, 0.2, 0.1), pbr(0.1, 0.4, 0.7), pbr(0.9, 0.85, 0.2)];
    void add(Vehicle v, double half, String kind) {
      v.root.visible = false;
      // The driver sits on the left (traffic keeps right): local -X.
      final kit = people;
      if (kit != null) {
        final seat = switch (kind) {
          'bus' => (-0.75, 1.5, half - 1.3),
          'truck' => (-0.6, 1.85, half - 1.1),
          'van' => (-0.42, 1.0, half - 1.3),
          'moto' || 'bike' => null, // the Blender riders are part of the model
          _ => (-0.36, 0.72, 0.1),
        };
        if (seat != null) v.root.add(kit.driver(seat.$1, seat.$2, seat.$3));
      }
      game.scene.add(v.root);
      cars.add(AiCar(v, half, kind));
    }

    // Local taxi colours: blue and white in Pointe-Noire, green and white in
    // Brazzaville, yellow in Kinshasa and the RDC cities.
    final (taxiBody, taxiRoof) = switch (taxi) {
      'brazzaville' || 'kinkala' => (GameAssets.carPaint(vm.Vector3(0.05, 0.45, 0.18)), white),
      'kinshasa' || 'matadi' || 'lubumbashi' => (GameAssets.carPaint(vm.Vector3(0.95, 0.72, 0.05)), GameAssets.carPaint(vm.Vector3(0.95, 0.72, 0.05))),
      _ => (taxiBlue, white),
    };
    // The generated taxi and foula-foula wear Pointe-Noire's colours.
    final pointeNoire = taxi == null || taxi == 'pointe_noire';
    // Phones get a lighter street: fewer cars to draw and simulate.
    final k = (GameAssets.mobile && !game.app.highQuality ? 0.5 : 1.0) * density;
    int n(int v) => math.max(1, (v * k).round());
    for (var i = 0; i < n(highway ? 2 : 9); i++) {
      final sign = Node()
        ..add(Node(mesh: Mesh(CuboidGeometry(vm.Vector3(0.5, 0.18, 0.25)), yellow))
          ..position = vm.Vector3(0, 0.09, 0));
      // Pointe-Noire: the realistic generated taxi when its model is there.
      final glb = pointeNoire ? GlbModels.taxi : null;
      add(
        glb != null ? GlbVehicle(a, glb, GlbFit.taxi) : CarModel(a, taxiBody, roofPaint: taxiRoof, roofSign: sign),
        glb != null ? GlbFit.taxi.halfLength : 2.3,
        'taxi',
      );
    }
    for (var i = 0; i < n(highway ? 7 : 10); i++) {
      add(CarModel(a, palette[i % palette.length]), 2.3, 'car');
    }
    for (var i = 0; i < n(4); i++) {
      final glb = pointeNoire ? GlbModels.foula : null;
      add(
        glb != null ? GlbVehicle(a, glb, GlbFit.foula) : VanModel(a, white, stripe: taxiBody),
        glb != null ? GlbFit.foula.halfLength : 2.5,
        'van',
      );
    }
    // Container trucks from the port: the Blender model when it loaded, one
    // in two (the plain trucks keep some colour variety).
    for (var i = 0; i < n(highway ? 5 : 3); i++) {
      final glb = i.isEven ? GlbModels.truck : null;
      if (glb != null) {
        add(GlbVehicle(a, glb, GlbFit.truck), GlbFit.truck.halfLength, 'truck');
      } else {
        add(TruckModel(a, palette[(i * 2 + 3) % palette.length]), 4.1, 'truck');
      }
    }
    // Intercity coaches: the two real lines of the Pointe-Noire–Brazzaville
    // corridor (Nzoko Transport, Ocean du Nord) when their models loaded, the
    // plain white-and-blue coach otherwise.
    final coaches = GlbModels.coaches;
    for (var i = 0; i < n(highway ? 3 : 2); i++) {
      final model = coaches.isEmpty ? GlbModels.bus : coaches[i % coaches.length];
      if (model == null) break;
      add(GlbVehicle(a, model, GlbFit.bus), GlbFit.bus.halfLength, 'bus');
    }
    for (var i = 0; i < n(5); i++) {
      final glb = i.isEven ? GlbModels.moto : null;
      if (glb != null) {
        add(GlbVehicle(a, glb, GlbFit.moto), GlbFit.moto.halfLength, 'moto');
      } else {
        add(MotoModel(a, palette[(i + 1) % palette.length], shirts[i % shirts.length], rider: people?.rider(0.82, -0.15)), 1.0, 'moto');
      }
    }
    // Police patrols in town (white, blue roof and band, light bar): one
    // of them answering a call, lights flashing.
    if (!highway) {
      for (var i = 0; i < n(2); i++) {
        final v = CarModel(a, GameAssets.carPaint(vm.Vector3(0.92, 0.93, 0.95)), roofPaint: GameAssets.carPaint(vm.Vector3(0.05, 0.16, 0.45)));
        final red = PhysicallyBasedMaterial()
          ..baseColorFactor = vm.Vector4(0.9, 0.05, 0.05, 1)
          ..emissiveFactor = vm.Vector4(0, 0, 0, 1);
        final blue = PhysicallyBasedMaterial()
          ..baseColorFactor = vm.Vector4(0.05, 0.2, 0.95, 1)
          ..emissiveFactor = vm.Vector4(0, 0, 0, 1);
        final bar = CuboidGeometry(vm.Vector3(0.55, 0.14, 0.26));
        v.root
          ..add(Node(mesh: Mesh(bar, red))..position = vm.Vector3(0.3, 1.55, -0.2))
          ..add(Node(mesh: Mesh(bar, blue))..position = vm.Vector3(-0.3, 1.55, -0.2))
          ..add(Node(mesh: Mesh(CuboidGeometry(vm.Vector3(1.86, 0.16, 3.2)), blue))..position = vm.Vector3(0, 0.78, 0));
        add(v, 2.3, 'police');
        cars.last
          ..red = red
          ..blue = blue
          ..siren = i == 0;
      }
    }
    if (GlbModels.bike != null && !highway) {
      for (var i = 0; i < n(3); i++) {
        // The bike without its still figure, and a cyclist who pedals.
        final kit = people, frame = GlbModels.bikeFrame;
        if (kit != null && frame != null) {
          final v = GlbVehicle(a, frame, GlbFit.bike);
          final rig = Pedaler();
          v.root.add(kit.cyclist(0.95, -0.2, rig));
          add(v, GlbFit.bike.halfLength, 'bike');
          cars.last.pedal = rig;
        } else {
          add(GlbVehicle(a, GlbModels.bike!, GlbFit.bike), GlbFit.bike.halfLength, 'bike');
        }
      }
    }
  }

  void clear() {
    for (final c in cars) {
      c.active = false;
      c.node.visible = false;
    }
  }

  // ------------------------------------------------------------ planning

  /// Lane points for driving [e] from node [from], trimmed at the junctions.
  List<vm.Vector2> _lane(Edge e, int from) {
    final off = CityWorld.laneOffset(e);
    final r0 = math.min(world.stopLineDistance(from), e.length * 0.45);
    final r1 = math.min(world.stopLineDistance(e.other(from)), e.length * 0.45);
    final out = <vm.Vector2>[];
    final fwd = from == e.a;
    final n = (e.length / 8).ceil().clamp(1, 200);
    for (var i = 0; i <= n; i++) {
      final t = r0 + (e.length - r0 - r1) * i / n;
      final s = fwd ? t : e.length - t;
      var d = e.dirAt(s);
      if (!fwd) d = -d;
      out.add(e.at(s) + vm.Vector2(d.y, -d.x) * off);
    }
    return out;
  }

  Edge? _pickNext(Edge from, int node) {
    final options = <Edge>[];
    for (final e in map.incident[node] ?? const <Edge>[]) {
      if (identical(e, from) || !e.drivable || !map.canDrive(e, node)) continue;
      options.add(e);
    }
    if (options.isEmpty) {
      return map.canDrive(from, node) && from.drivable ? from : null; // U-turn at a dead end
    }
    // Bigger roads draw more traffic.
    final w = options.map((e) => 1.0 + e.rank * 1.5).toList();
    var r = _rng.nextDouble() * w.reduce((a, b) => a + b);
    for (var i = 0; i < options.length; i++) {
      r -= w[i];
      if (r <= 0) return options[i];
    }
    return options.last;
  }

  /// Appends the next road after the car's last one.
  bool _extend(AiCar c) {
    final e = c.lastEdge!, node = e.other(c.lastNode);
    final next = _pickNext(e, node);
    if (next == null) return false;
    // Stop line gate on arrival.
    final ctrl = map.control(e, node);
    c.gates.add(Gate(c.cum.last, node, e, ctrl));
    final lane = _lane(next, node);
    // Smooth connector across the junction.
    final p0 = c.path.last, p3 = lane.first;
    final d0 = c.path.length > 1 ? (p0 - c.path[c.path.length - 2]).normalized() : map.arriveDir(e, node);
    final d3 = lane.length > 1 ? (lane[1] - lane[0]).normalized() : map.leaveDir(next, node);
    final k = (p3 - p0).length * 0.4;
    final p1 = p0 + d0 * k, p2 = p3 - d3 * k;
    for (var i = 1; i < 6; i++) {
      final t = i / 6, u = 1 - t;
      c._append(p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t));
    }
    for (final p in lane) {
      c._append(p);
    }
    c.lastEdge = next;
    c.lastNode = node;
    return true;
  }

  /// Whether [q] is in front of the player (within the camera's view).
  bool _inView(vm.Vector2 q) {
    final d = q - game.pos;
    final dist = d.length;
    if (dist < 1) return true;
    return d.dot(game.forward) > dist * 0.25 && dist < 360;
  }

  bool _spawn(AiCar c) {
    final p = game.pos;
    // Only the streets around the car (a whole city has tens of thousands).
    final near = [
      for (final e in map.edgesNear(p, 260))
        if (e.drivable && e.length >= 25) e,
    ];
    if (near.isEmpty) return false;
    // Busy streets: cars also start closer, and queue on the main roads.
    final minD = density >= 1.6 ? 40.0 : 70.0;
    for (var tries = 0; tries < 16; tries++) {
      final e = near[_rng.nextInt(near.length)];
      if (density >= 1.6 && e.rank < 2 && _rng.nextDouble() < 0.6) continue;
      final mid = e.at(e.length / 2);
      final d = (mid - p).length;
      if (d < minD || d > 260) continue;
      // Never pop up right in front of the player.
      if (d < 200 && _inView(mid)) continue;
      var from = _rng.nextBool() ? e.a : e.b;
      if (!map.canDrive(e, from)) from = e.a;
      final lane = _lane(e, from);
      final start = lane[lane.length ~/ 2];
      if (cars.any((o) => o.active && (o.pos - start).length < 14)) continue;
      c.path.clear();
      c.cum.clear();
      c.gates.clear();
      for (final q in lane.sublist(lane.length ~/ 2)) {
        c._append(q);
      }
      if (c.path.length < 2) continue;
      c
        ..lastEdge = e
        ..lastNode = from
        ..s = 0
        ..pos = start.clone()
        ..stuck = 0
        ..active = true;
      final dir = c.path[1] - c.path[0];
      c.heading = math.atan2(dir.x, dir.y);
      final limit = e.maxSpeed / 3.6;
      c.desired = switch (c.kind) {
        'truck' || 'bus' => limit * 0.8,
        'moto' => limit * (0.9 + _rng.nextDouble() * 0.2),
        'bike' => math.min(limit, 4.0 + _rng.nextDouble() * 2.0), // 15 to 22 km/h
        _ => limit * (0.8 + _rng.nextDouble() * 0.2),
      };
      c.speed = c.desired * 0.7;
      c.node.visible = true;
      return true;
    }
    return false;
  }

  // ------------------------------------------------------------ update

  void update(double dt) {
    _dt = dt;
    final t = game.time;
    final p = game.pos;
    var active = 0;
    for (final c in cars) {
      if (c.active) active++;
    }
    for (final c in cars) {
      if (!c.active) {
        if (active < cars.length && _rng.nextDouble() < dt * 2 * density && _spawn(c)) active++;
        continue;
      }
      // Vehicles leave only where the player cannot see them go: far
      // away, or behind. A stuck one in plain sight just waits (it used to
      // vanish in front of the player).
      final far = (c.pos - p).length;
      final hidden = !_inView(c.pos) || far > 420;
      if ((far > 330 && hidden) || (c.stuck > 40 && hidden && far > 60)) {
        c.active = false;
        c.node.visible = false;
        continue;
      }
      while (c.remaining < 70) {
        if (!_extend(c)) break;
      }
      _drive(c, dt, t);
    }
    // Drop path points already driven, to keep lookups short.
    for (final c in cars) {
      if (!c.active || c.cum.length < 40) continue;
      var k = 0;
      while (k < c.cum.length - 2 && c.cum[k + 1] < c.s - 10) {
        k++;
      }
      if (k < 20) continue;
      final shift = c.cum[k];
      c.path.removeRange(0, k);
      c.cum.removeRange(0, k);
      for (var i = 0; i < c.cum.length; i++) {
        c.cum[i] -= shift;
      }
      c.s -= shift;
      c.gates.removeWhere((g) => g.cleared && g.s < shift);
      for (var i = 0; i < c.gates.length; i++) {
        final g = c.gates[i];
        c.gates[i] = Gate(g.s - shift, g.node, g.edge, g.control)
          ..cleared = g.cleared
          ..waited = g.waited;
      }
    }
  }

  /// Bumper gap to the nearest vehicle ahead in this car's way.
  ({double gap, double speed}) _leader(AiCar c) {
    var best = double.infinity, bs = 0.0;
    final f = c.forward;
    final r = vm.Vector2(f.y, -f.x);
    final look = _lookAhead(c);
    void consider(vm.Vector2 o, double oHalf, double oSpeed, vm.Vector2 of) {
      final d = o - c.pos;
      final along = d.dot(f);
      if (along <= 0 || along > 45) return;
      final lat = d.dot(r);
      // Use the path ahead for curves: compare with the path point.
      final pp = c._at(c.s + along);
      final off = (o - pp).length;
      if (off > 1.9 && lat.abs() > 1.6) return;
      if (of.dot(f) < -0.3 && off > 1.2) return; // oncoming, other lane
      final gap = along - c.halfLength - oHalf;
      if (gap < best) {
        best = gap;
        bs = oSpeed * math.max(0, of.dot(f));
      }
    }

    for (final o in cars) {
      if (!o.active || identical(o, c)) continue;
      consider(o.pos, o.halfLength, o.speed, o.forward);
    }
    // The player gets a wide berth: every part of their body (front, middle,
    // rear) counts, with a wider margin to the side, and whatever their
    // direction (crossing a junction, reversing, stopped across the lane).
    // The traffic must never run into the learner.
    final pf = game.forward;
    for (final k in [-0.8, 0.0, 0.8]) {
      final o = game.pos + pf * (game.halfLength * k);
      final d = o - c.pos;
      final along = d.dot(f);
      if (along <= 0 || along > 50) continue;
      final pp = c._at(c.s + along);
      final off = (o - pp).length;
      if (off > game.halfWidth + c.halfWidth + 1.6) continue;
      final gap = along - c.halfLength - 0.6;
      if (gap < best) {
        best = gap;
        bs = math.max(0.0, game.speed * pf.dot(f));
      }
    }
    final people = crossers?.call();
    if (people != null) {
      for (final p in people) {
        consider(p, 1.2, 0, f);
      }
    }
    if (look < best) {
      best = look;
      bs = 0;
    }
    return (gap: best, speed: bs);
  }

  /// Distance to where the car must stop (red light, stop sign, yield),
  /// or infinity.
  double _lookAhead(AiCar c) {
    for (final g in c.gates) {
      if (g.cleared) continue;
      final d = g.s - c.s;
      if (d > 60) return double.infinity;
      if (d < -1) {
        g.cleared = true;
        continue;
      }
      switch (g.control) {
        case Control.light:
          final j = world.junctions[g.node];
          final st = j?.stateFor(g.edge, game.time) ?? 2;
          if (st == 0 || (st == 1 && d > c.speed * 1.2 + 2)) return d - 0.5;
          g.cleared = d < 0.5;
        case Control.stop:
          if (g.waited < 1.2) {
            if (d < 1.0 && c.speed < 0.3) g.waited += _dt;
            return d - 0.3;
          }
          if (_junctionBusy(c, g)) return d - 0.3;
          g.cleared = true;
        case Control.giveWay || Control.roundabout:
          if (d < 12 && _junctionBusy(c, g)) {
            g.waited += _dt;
            if (g.waited < 6) return d - 0.3;
          }
          if (d < 0.5) g.cleared = true;
        case Control.none:
          if (d < 10 && _fromRight(c, g)) {
            g.waited += _dt;
            if (g.waited < 4) return d - 0.3;
          }
          if (d < 0.5) g.cleared = true;
      }
    }
    return double.infinity;
  }

  /// Someone is in the junction or about to enter it.
  bool _junctionBusy(AiCar c, Gate g) {
    final centre = map.nodes[g.node];
    final r = world.stopLineDistance(g.node);
    bool busy(vm.Vector2 p, vm.Vector2 f, double v) {
      final d = centre - p;
      final dist = d.length;
      if (dist < r + 1.5) return v.abs() > 0.3 || dist < r;
      return dist < r + 22 && v > 2 && d.dot(f) > dist * 0.7;
    }

    for (final o in cars) {
      if (!o.active || identical(o, c)) continue;
      if (identical(o.lastEdge, g.edge) && o.lastNode == c.lastNode) continue;
      if (busy(o.pos, o.forward, o.speed)) return true;
    }
    return busy(game.pos, game.forward, game.speed);
  }

  /// A vehicle is approaching [g]'s junction from this car's right.
  bool _fromRight(AiCar c, Gate g) {
    final centre = map.nodes[g.node];
    final mine = map.arriveDir(g.edge, g.node);
    bool right(vm.Vector2 p, vm.Vector2 f) {
      final d = centre - p;
      final dist = d.length;
      if (dist > 22 || dist < 2 || d.dot(f) < dist * 0.6) return false;
      return turnAngle(mine, f) < -1.0 && turnAngle(mine, f) > -2.2;
    }

    for (final o in cars) {
      if (!o.active || identical(o, c)) continue;
      if (right(o.pos, o.forward)) return true;
    }
    return right(game.pos, game.forward);
  }

  void _drive(AiCar c, double dt, double t) {
    final lead = _leader(c);
    const aMax = 1.8, b = 2.5;
    final v = c.speed;
    // Slow down for tight curves ahead.
    final ahead = c._at(c.s + 12) - c._at(c.s + 4);
    var desired = c.desired;
    if (ahead.length2 > 0.01) {
      final bend = turnAngle(c.forward, ahead.normalized()).abs();
      desired = math.min(desired, (14 - bend * 9).clamp(4.0, 30.0));
    }
    final dv = v - lead.speed;
    final sStar = 2.0 + v * 1.2 + v * dv / (2 * math.sqrt(aMax * b));
    final s = math.max(0.3, lead.gap);
    final inter = lead.gap.isFinite ? math.pow(math.max(0.0, sStar) / s, 2).toDouble() : 0.0;
    var acc = aMax * (1 - math.pow(v / math.max(desired, 0.1), 4) - inter);
    acc = acc.clamp(-8.0, aMax);
    c.speed = math.max(0, v + acc * dt);
    if (lead.gap < 0.2) c.speed = 0;
    c.stuck = c.speed < 0.2 ? c.stuck + dt : 0;
    c.s += c.speed * dt;
    final np = c._at(c.s);
    final dir = c._at(c.s + 2.5) - np;
    if (dir.length2 > 1e-4) {
      final h = math.atan2(dir.x, dir.y);
      var dh = h - c.heading;
      while (dh > math.pi) {
        dh -= 2 * math.pi;
      }
      while (dh < -math.pi) {
        dh += 2 * math.pi;
      }
      c.heading += dh * math.min(1, dt * 8);
    }
    c.pos = np;
    // Indicators before turning at the next junction.
    final g = c.nextGate;
    var signal = 0;
    if (g != null && g.s - c.s < 30) {
      final after = c._at(g.s + 14) - c._at(g.s);
      if (after.length2 > 0.01) {
        final a = turnAngle(map.arriveDir(g.edge, g.node), after.normalized());
        if (a.abs() > 0.6) signal = a > 0 ? 1 : -1;
      }
    }
    final blink = (t * 2.6).floor().isEven;
    c.v
      ..setBrake(acc < -0.6 || c.speed < 0.5)
      ..setIndicators(signal < 0 && blink, signal > 0 && blink);
    c.spin += c.speed * dt / 0.36;
    c.pedal?.roll(c.speed * dt);
    if (c.red != null) {
      final on = c.siren && (t * 4).floor().isEven;
      final off = c.siren && !on;
      c.red!.emissiveFactor = on ? vm.Vector4(3, 0.1, 0.1, 1) : vm.Vector4(0, 0, 0, 1);
      c.blue!.emissiveFactor = off ? vm.Vector4(0.1, 0.3, 3, 1) : vm.Vector4(0, 0, 0, 1);
    }
    c.v.setWheelSpin(c.spin);
    Ground.pose(c.node, c.pos, c.heading, reach: math.max(1.0, c.halfLength * 0.8));
    if (c.kind == 'moto' || c.kind == 'bike') {
      var dh = c.heading - c.lastHeading;
      while (dh > math.pi) {
        dh -= 2 * math.pi;
      }
      while (dh < -math.pi) {
        dh += 2 * math.pi;
      }
      final rate = dt > 0 ? dh / dt : 0.0;
      // Lateral acceleration v·ω over g: the lean of a real rider.
      final target = math.atan(c.speed * rate / 9.81).clamp(-0.5, 0.5);
      c.lean += (target - c.lean) * math.min(1.0, dt * 5);
      c.node.rotation = c.node.rotation * vm.Quaternion.axisAngle(vm.Vector3(0, 0, 1), -c.lean);
    }
    c.lastHeading = c.heading;
  }

  /// First car whose body overlaps the player's, if any.
  AiCar? hitPlayer() {
    for (final c in cars) {
      if (!c.active) continue;
      if ((c.pos - game.pos).length > c.halfLength + 5) continue;
      final f = c.forward;
      // Circles every 2 m or so along the body (a coach is 12 m, a truck 16.5 m).
      final half = math.max(0.0, c.halfLength - 1);
      final k = (half / 2).ceil();
      final pts = [for (var i = -k; i <= k; i++) c.pos + f * (k == 0 ? 0.0 : half * i / k)];
      final r = switch (c.kind) { 'moto' || 'bike' => 0.5, 'bus' || 'truck' => 1.3, _ => 0.95 };
      for (final q in pts) {
        for (final pc in game.bodyCircles) {
          if ((q - pc).length < game.bodyRadius + r) return c;
        }
      }
    }
    return null;
  }

  /// Whether [c] ran into the player (the player was ahead of it, in its
  /// way) rather than the player into it.
  bool atFault(AiCar c) {
    final d = game.pos - c.pos;
    final ahead = d.dot(c.forward) > c.halfLength * 0.3;
    final closing = c.speed - game.speed * game.forward.dot(c.forward);
    return ahead && (closing > 0.3 || game.speed.abs() < 0.5);
  }

  /// Moves [c] back along its way, out of the player's body, and holds it.
  void backOff(AiCar c) {
    c.speed = 0;
    for (var i = 0; i < 12 && hitPlayer() == c; i++) {
      c.s = math.max(0, c.s - 0.5);
      final np = c._at(c.s);
      c.pos = np;
    }
    c.stuck = 0;
  }

  /// Pushes the player's vehicle out of [c]'s body (solid collision).
  void separate(AiCar c) {
    final f = c.forward;
    final half = math.max(0.0, c.halfLength - 1);
    final k = (half / 2).ceil();
    final r = switch (c.kind) { 'moto' || 'bike' => 0.5, 'bus' || 'truck' => 1.3, _ => 0.95 };
    for (var pass = 0; pass < 3; pass++) {
      var moved = false;
      for (var i = -k; i <= k; i++) {
        final q = c.pos + f * (k == 0 ? 0.0 : half * i / k);
        for (final pc in game.bodyCircles) {
          final d = pc - q;
          final dist = d.length;
          final min = game.bodyRadius + r;
          if (dist >= min) continue;
          final dir = dist > 1e-4 ? d / dist : vm.Vector2(f.y, -f.x);
          game.pos += dir * (min - dist + 0.02);
          moved = true;
        }
      }
      if (!moved) break;
    }
  }

  /// A vehicle other than the player near [centre] heading into it.
  bool vehicleApproaching(vm.Vector2 centre, double radius) {
    for (final o in cars) {
      if (!o.active) continue;
      final d = centre - o.pos;
      final dist = d.length;
      if (dist < radius && (o.speed > 1.5 || dist < radius * 0.4) && d.dot(o.forward) > -1) return true;
    }
    return false;
  }

  /// Vehicles coming toward [centre] from the right of [mine].
  bool vehicleFromRight(vm.Vector2 centre, vm.Vector2 mine) {
    for (final o in cars) {
      if (!o.active) continue;
      final d = centre - o.pos;
      final dist = d.length;
      if (dist > 25 || dist < 3 || d.dot(o.forward) < dist * 0.6) continue;
      final a = turnAngle(mine, o.forward);
      if (a < -1.0 && a > -2.2) return true;
    }
    return false;
  }
}
