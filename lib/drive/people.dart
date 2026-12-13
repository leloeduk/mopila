import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'city_map.dart';
import 'city_world.dart';

/// People of Pointe-Noire: walkers on the pavements and the drivers seen
/// through the windows. Human proportions (1.55-1.85 m), jointed limbs
/// (hips, knees, shoulders, elbows) for the walk, and clothes of the street:
/// wax-print pagnes and headwraps, shirts and trousers, caps, sandals.
/// Built from a few shared capsules and spheres so a crowd stays cheap.
class PeopleKit {
  PeopleKit();

  final _rng = math.Random(5);
  late final _thigh = CapsuleGeometry(radius: 0.075, height: 0.44, radialSegments: 8, capRings: 2);
  late final _shin = CapsuleGeometry(radius: 0.06, height: 0.44, radialSegments: 8, capRings: 2);
  late final _upperArm = CapsuleGeometry(radius: 0.05, height: 0.3, radialSegments: 8, capRings: 2);
  late final _foreArm = CapsuleGeometry(radius: 0.043, height: 0.3, radialSegments: 8, capRings: 2);
  late final _torso = CylinderGeometry(topRadius: 0.2, bottomRadius: 0.16, height: 0.5, radialSegments: 10);
  late final _pelvis = CylinderGeometry(topRadius: 0.16, bottomRadius: 0.17, height: 0.16, radialSegments: 10);
  late final _neck = CylinderGeometry(topRadius: 0.05, bottomRadius: 0.055, height: 0.1, radialSegments: 8);
  late final _head = SphereGeometry(radius: 0.105, segments: 12, rings: 9);
  late final _hairCap = SphereGeometry(radius: 0.11, segments: 12, rings: 6);
  late final _wrap = CylinderGeometry(topRadius: 0.13, bottomRadius: 0.115, height: 0.15, radialSegments: 12);
  late final _cap = CylinderGeometry(topRadius: 0.1, bottomRadius: 0.115, height: 0.07, radialSegments: 12);
  late final _visor = CuboidGeometry(vm.Vector3(0.16, 0.015, 0.1));
  late final _skirt = CylinderGeometry(topRadius: 0.17, bottomRadius: 0.27, height: 0.75, radialSegments: 12);
  late final _shoe = CuboidGeometry(vm.Vector3(0.09, 0.06, 0.24));
  late final _hand = SphereGeometry(radius: 0.045, segments: 8, rings: 6);
  late final _bowl = CylinderGeometry(topRadius: 0.24, bottomRadius: 0.13, height: 0.14, radialSegments: 12);

  static PhysicallyBasedMaterial _m(double r, double g, double b, {double rough = 0.85}) => PhysicallyBasedMaterial()
    ..baseColorFactor = vm.Vector4(r, g, b, 1)
    ..roughnessFactor = rough;

  late final _skins = [
    _m(0.22, 0.13, 0.08, rough: 0.6), _m(0.3, 0.18, 0.11, rough: 0.6), //
    _m(0.16, 0.09, 0.06, rough: 0.6), _m(0.38, 0.24, 0.15, rough: 0.6),
  ];
  late final _shirts = [
    _m(0.92, 0.92, 0.9), _m(0.1, 0.3, 0.65), _m(0.75, 0.15, 0.12), _m(0.15, 0.45, 0.25), //
    _m(0.95, 0.75, 0.2), _m(0.2, 0.2, 0.22), _m(0.55, 0.75, 0.9), _m(0.9, 0.55, 0.2),
  ];
  late final _pants = [_m(0.1, 0.12, 0.2), _m(0.16, 0.16, 0.17), _m(0.42, 0.35, 0.25), _m(0.08, 0.18, 0.4), _m(0.85, 0.83, 0.78)];
  late final _hairMat = _m(0.02, 0.02, 0.02, rough: 0.95);
  late final _shoes = [_m(0.05, 0.05, 0.05, rough: 0.5), _m(0.35, 0.2, 0.1, rough: 0.6), _m(0.9, 0.9, 0.88, rough: 0.6)];
  late final _bowlMat = [_m(0.9, 0.35, 0.1), _m(0.2, 0.4, 0.8), _m(0.85, 0.85, 0.8)];

  /// Wax prints (pagnes, headwraps): two-colour patterns drawn once.
  late final List<PhysicallyBasedMaterial> _wax = [
    _waxMat(0, const [0.85, 0.35, 0.05], const [0.1, 0.2, 0.55]),
    _waxMat(1, const [0.95, 0.75, 0.1], const [0.55, 0.1, 0.1]),
    _waxMat(2, const [0.1, 0.45, 0.3], const [0.95, 0.85, 0.6]),
    _waxMat(0, const [0.6, 0.1, 0.45], const [0.95, 0.6, 0.15]),
    _waxMat(1, const [0.1, 0.3, 0.7], const [0.95, 0.95, 0.9]),
    _waxMat(2, const [0.75, 0.15, 0.1], const [0.1, 0.1, 0.1]),
  ];

  static PhysicallyBasedMaterial _waxMat(int pattern, List<double> a, List<double> b) {
    const n = 32;
    final px = Uint8List(n * n * 4);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final u = x / n, v = y / n;
        final bool on = switch (pattern) {
          0 => ((u - 0.5) * (u - 0.5) + (v - 0.5) * (v - 0.5)) % 0.06 < 0.03, // concentric circles
          1 => ((u * 2) % 1 - 0.5).abs() + ((v * 2) % 1 - 0.5).abs() < 0.28, // diamonds
          _ => ((u + v) * 4) % 1 < 0.45, // diagonal bands
        };
        final c = on ? a : b;
        final i = (y * n + x) * 4;
        px[i] = (c[0] * 255).round();
        px[i + 1] = (c[1] * 255).round();
        px[i + 2] = (c[2] * 255).round();
        px[i + 3] = 255;
      }
    }
    return PhysicallyBasedMaterial()
      ..baseColorTexture = Texture2D.fromPixels(px, n, n)
      ..baseColorTextureTransform = TextureTransform(scale: vm.Vector2(3, 3))
      ..roughnessFactor = 0.9;
  }

  T _pick<T>(List<T> l) => l[_rng.nextInt(l.length)];

  Node _at(MeshGeometry g, PhysicallyBasedMaterial m, double x, double y, double z) =>
      Node(mesh: Mesh(g, m))..position = vm.Vector3(x, y, z);

  /// A standing person, feet at the origin, facing +Z. [legs] gets the hip
  /// pivots, [knees] the knee pivots and [arms] the shoulder pivots, for the
  /// walk. [seated]: legs forward, hands on a steering wheel.
  Node person({List<Node>? legs, List<Node>? knees, List<Node>? arms, bool seated = false}) {
    final skin = _pick(_skins);
    final woman = _rng.nextDouble() < 0.5;
    final pagne = woman && _rng.nextDouble() < 0.7;
    final wax = _pick(_wax);
    final top = woman && _rng.nextDouble() < 0.5 ? wax : _pick(_shirts);
    final legMat = pagne ? skin : _pick(_pants);
    final shoe = _pick(_shoes);
    final root = Node(name: 'personne');
    final body = Node()..scale = vm.Vector3.all((woman ? 0.94 : 1.0) * (0.93 + _rng.nextDouble() * 0.12));
    root.add(body);
    const hip = 0.92, knee = 0.48;
    for (final x in [-0.09, 0.09]) {
      final hp = Node()..position = vm.Vector3(x, hip, 0);
      hp.add(_at(_thigh, legMat, 0, -(hip - knee) / 2, 0));
      final kp = Node()..position = vm.Vector3(0, knee - hip, 0);
      kp
        ..add(_at(_shin, pagne ? skin : legMat, 0, -knee / 2 + 0.04, 0))
        ..add(_at(_shoe, shoe, 0, -knee + 0.03, 0.04));
      hp.add(kp);
      if (seated) {
        hp.rotation = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), -math.pi / 2);
        kp.rotation = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), math.pi / 2);
      }
      body.add(hp);
      legs?.add(hp);
      knees?.add(kp);
    }
    body
      ..add(_at(_pelvis, pagne ? wax : legMat, 0, hip + 0.04, 0)..scale = vm.Vector3(1, 1, 0.75))
      ..add(_at(_torso, top, 0, hip + 0.36, 0)..scale = vm.Vector3(woman ? 0.92 : 1, 1, 0.68))
      ..add(_at(_neck, skin, 0, hip + 0.66, 0))
      ..add(_at(_head, skin, 0, hip + 0.8, 0.01)..scale = vm.Vector3(0.92, 1.08, 1));
    if (pagne && !seated) {
      // Long wrapped pagne from the waist down to the ankles.
      body.add(_at(_skirt, wax, 0, hip - 0.31, 0)..scale = vm.Vector3(1, 1, 0.82));
    }
    // Head: headwrap (foulard), cap, or short hair.
    final h = _rng.nextDouble();
    if (woman && h < 0.6) {
      body.add(_at(_wrap, _pick(_wax), 0, hip + 0.9, -0.01));
    } else if (!woman && h < 0.3) {
      final c = _pick(_shirts);
      body
        ..add(_at(_cap, c, 0, hip + 0.88, 0))
        ..add(_at(_visor, c, 0, hip + 0.86, 0.1));
    } else {
      body.add(_at(_hairCap, _hairMat, 0, hip + 0.83, -0.005)..scale = vm.Vector3(1, 0.62, 1));
    }
    if (!seated && woman && _rng.nextDouble() < 0.2) {
      // A basin carried on the head, as at the markets.
      body.add(_at(_bowl, _pick(_bowlMat), 0, hip + 1.03, 0));
    }
    for (final x in [-0.22, 0.22]) {
      final sp = Node()..position = vm.Vector3(x, hip + 0.56, 0);
      sp.add(_at(_upperArm, top, 0, -0.17, 0));
      final ep = Node()..position = vm.Vector3(0, -0.32, 0);
      ep
        ..add(_at(_foreArm, skin, 0, -0.15, 0))
        ..add(_at(_hand, skin, 0, -0.32, 0));
      sp.add(ep);
      if (seated) {
        sp.rotation = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), -0.9) * vm.Quaternion.axisAngle(vm.Vector3(0, 0, 1), -x * 0.8);
        ep.rotation = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), -0.7);
      } else {
        ep.rotation = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), -0.15);
      }
      body.add(sp);
      arms?.add(sp);
    }
    return root;
  }

  /// A driver sitting at [x], [y] (seat), [z] in a vehicle (hands forward).
  Node driver(double x, double y, double z) => person(seated: true)
    ..position = vm.Vector3(x, y - 0.92, z)
    ..scale = vm.Vector3.all(0.95);
}

class _Walker {
  _Walker(this.node, this.legs, this.knees, this.arms);
  final Node node;
  final List<Node> legs, knees, arms;
  bool active = false;
  Edge? edge;
  double s = 0, dir = 1, side = 1, speed = 1.3, phase = 0, pause = 0;
}

/// People walking on the pavements around the car: they follow a street,
/// turn back at its end, stop now and then, and are moved to another street
/// once the car is far away.
class Pedestrians {
  Pedestrians(this.world, this.kit, Scene scene, {int count = 28}) {
    for (var i = 0; i < count; i++) {
      final legs = <Node>[], knees = <Node>[], arms = <Node>[];
      final n = kit.person(legs: legs, knees: knees, arms: arms)..visible = false;
      scene.add(n);
      _walkers.add(_Walker(n, legs, knees, arms));
    }
  }
  final CityWorld world;
  final PeopleKit kit;
  final List<_Walker> _walkers = [];
  final _rng = math.Random(17);

  CityMap get map => world.map;

  /// On a carriageway: a divided boulevard is two roads side by side, so the
  /// pavement of one may be the other one.
  bool _onRoad(vm.Vector2 p) {
    for (final e in map.edgesNear(p, 20)) {
      if (e.project(p).dist < e.width / 2 + 0.5) return true;
    }
    return false;
  }

  bool _blocked(vm.Vector2 p) {
    if (_onRoad(p)) return true;
    for (final b in map.buildingsNear(p)) {
      if (p.x > b.min.x - 0.3 && p.x < b.max.x + 0.3 && p.y > b.min.y - 0.3 && p.y < b.max.y + 0.3) return true;
    }
    return false;
  }

  vm.Vector2 _where(_Walker w) {
    final e = w.edge!;
    final d = e.dirAt(w.s);
    return e.at(w.s) + vm.Vector2(d.y, -d.x) * (w.side * (e.width / 2 + 1.1));
  }

  bool _spawn(_Walker w, vm.Vector2 car) {
    final near = [
      for (final e in map.edgesNear(car, 150))
        if (e.drivable && !e.roundabout && e.length > 20 && e.rank <= 4) e,
    ];
    if (near.isEmpty) return false;
    for (var t = 0; t < 8; t++) {
      final e = near[_rng.nextInt(near.length)];
      w
        ..edge = e
        ..s = 4 + _rng.nextDouble() * (e.length - 8)
        ..side = _rng.nextBool() ? 1 : -1
        ..dir = _rng.nextBool() ? 1 : -1
        ..speed = 1.0 + _rng.nextDouble() * 0.6
        ..pause = 0;
      final p = _where(w);
      final d = (p - car).length;
      if (d < 25 || d > 150 || _blocked(p)) continue;
      w.active = true;
      w.node.visible = true;
      return true;
    }
    return false;
  }

  void update(vm.Vector2 car, double dt) {
    for (final w in _walkers) {
      if (!w.active) {
        if (_rng.nextDouble() < dt * 3) _spawn(w, car);
        continue;
      }
      final e = w.edge!;
      if (w.pause > 0) {
        w.pause -= dt;
      } else {
        w.s += w.dir * w.speed * dt;
        w.phase += w.speed * dt * 3.4;
        if (_rng.nextDouble() < dt * 0.05) w.pause = 2 + _rng.nextDouble() * 5;
      }
      if (w.s < 2 || w.s > e.length - 2) {
        w.dir = -w.dir;
        w.s = w.s.clamp(2.0, e.length - 2);
      }
      final p = _where(w);
      if ((p - car).length > 190) {
        w.active = false;
        w.node.visible = false;
        continue;
      }
      if (_blocked(p)) {
        // A building or a road ahead on the pavement: walk the other way,
        // or go elsewhere if stuck between two.
        w.dir = -w.dir;
        w.s += w.dir * 0.6;
        if (_blocked(_where(w))) {
          w.active = false;
          w.node.visible = false;
          continue;
        }
      }
      final d = e.dirAt(w.s) * w.dir;
      final swing = w.pause > 0 ? 0.0 : math.sin(w.phase) * 0.5;
      w.node
        ..position = vm.Vector3(p.x, 0, p.y)
        ..rotation = facing(d);
      w.legs[0].rotation = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), swing);
      w.legs[1].rotation = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), -swing);
      // The knee bends while the leg swings forward.
      w.knees[0].rotation = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), math.max(0.0, -swing) * 1.1 + 0.05);
      w.knees[1].rotation = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), math.max(0.0, swing) * 1.1 + 0.05);
      w.arms[0].rotation = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), -swing * 0.8);
      w.arms[1].rotation = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), swing * 0.8);
    }
  }

  /// Hides everyone (the drive restarts).
  void clear() {
    for (final w in _walkers) {
      w.active = false;
      w.node.visible = false;
    }
  }
}
