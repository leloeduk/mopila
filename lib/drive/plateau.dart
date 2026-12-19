import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../app_state.dart';
import '../game/builders.dart';
import 'city_world.dart';
import 'drive_game.dart';
import 'mesh_acc.dart';

class _Cone {
  _Cone(this.node, this.pos);
  final Node node;
  final vm.Vector2 pos;
  bool down = false;
}

class Exercise {
  Exercise(this.title, this.hint, this.start, this.heading, this.box, {this.reverse = false, this.parallel = false});
  final L title, hint;
  final vm.Vector2 start;
  final double heading;

  /// Target rectangle (min x, min z, max x, max z).
  final (double, double, double, double) box;
  final bool reverse, parallel;
  bool? success;
  int cones = 0;
}

/// The manoeuvres test on a closed yard.
class PlateauCourse extends Course {
  late DriveGame _g;
  final List<Exercise> ex = [
    Exercise(
      const L('1. Démarrage et arrêt de précision', '1. Moving off and precise stop'),
      const L('Clignotant gauche, démarrez, roulez entre les plots et arrêtez la voiture entière dans le cadre vert.',
          'Indicate left, move off, drive between the cones and stop the whole car inside the green box.'),
      vm.Vector2(-35, -30),
      0,
      (-36.6, 21.0, -33.4, 27.0),
    ),
    Exercise(
      const L('2. Marche arrière en ligne droite', '2. Reversing in a straight line'),
      const L('Passez la marche arrière (R) et reculez entre les plots jusqu\'au cadre vert.',
          'Select reverse (R) and back up between the cones into the green box.'),
      vm.Vector2(0, 18),
      0,
      (-1.6, -26.0, 1.6, -19.0),
      reverse: true,
    ),
    Exercise(
      const L('3. Créneau', '3. Parallel parking'),
      const L('Dépassez la place, puis garez-vous en marche arrière entre les deux voitures, roues parallèles au trottoir.',
          'Drive past the space, then reverse into it between the two cars, parallel to the kerb.'),
      vm.Vector2(33.6, -24),
      0,
      (36.0, 0.25, 38.5, 7.25),
      reverse: true,
      parallel: true,
    ),
  ];
  int current = 0;
  final List<_Cone> _cones = [];
  final List<Node> _goals = [];
  double _exTime = 0, _still = 0, _next = -1, _endTimer = -1;
  bool _indicated = false;
  double _moved = 0, _kerbCool = 0;
  static const kerbX = 38.6;
  static const exTimeLimit = 150.0;

  @override
  Stage get stage => Stage.plateau;

  @override
  L get title => const L('Plateau — manœuvres', 'Yard — manoeuvres');

  @override
  List<L> get briefing => [
    for (final e in ex) e.title,
    const L('Toucher un plot = 1 point. Toucher une voiture = exercice échoué.', 'Touching a cone = 1 point. Hitting a car fails the exercise.'),
    const L('Réussite : les 3 exercices réussis et 3 points au plus.', 'Pass: all 3 exercises done with 3 points at most.'),
    const L('Astuce : la touche V (ou le bouton caméra) donne une vue de dessus.', 'Tip: key V (or the camera button) gives a top view.'),
  ];

  @override
  int? get speedLimit => 20;

  @override
  Course fresh() => PlateauCourse();

  @override
  Future<void> build(DriveGame g) async {
    _g = g;
    final m = g.mats;
    final s = g.scene;
    // Ground: grass all around, a concrete yard in the middle.
    s.add(Node(mesh: Mesh(PlaneGeometry(width: 900, depth: 900), m.plane(m.grass, 900, 900, tile: 5))));
    final yard = MeshAcc()..flatQuad(vm.Vector2(-55, -40), vm.Vector2(55, -40), vm.Vector2(55, 40), vm.Vector2(-55, 40), 0);
    final concrete = pbr(0.5, 0.5, 0.48, rough: 0.95, layer: 2);
    s.add(Node(mesh: Mesh(yard.build()!, concrete)));

    // Painted boxes and lanes.
    final paint = MeshAcc();
    void rect((double, double, double, double) r, double w) {
      final (x0, z0, x1, z1) = r;
      paint
        ..flatQuad(vm.Vector2(x0, z0), vm.Vector2(x1, z0), vm.Vector2(x1, z0 + w), vm.Vector2(x0, z0 + w), 0)
        ..flatQuad(vm.Vector2(x0, z1 - w), vm.Vector2(x1, z1 - w), vm.Vector2(x1, z1), vm.Vector2(x0, z1), 0)
        ..flatQuad(vm.Vector2(x0, z0 + w), vm.Vector2(x0 + w, z0 + w), vm.Vector2(x0 + w, z1 - w), vm.Vector2(x0, z1 - w), 0)
        ..flatQuad(vm.Vector2(x1 - w, z0 + w), vm.Vector2(x1, z0 + w), vm.Vector2(x1, z1 - w), vm.Vector2(x1 - w, z1 - w), 0);
    }

    for (final e in ex) {
      rect(e.box, 0.12);
      final (x0, z0, x1, z1) = e.box;
      final goal = MeshAcc()..flatQuad(vm.Vector2(x0 + 0.12, z0 + 0.12), vm.Vector2(x1 - 0.12, z0 + 0.12), vm.Vector2(x1 - 0.12, z1 - 0.12), vm.Vector2(x0 + 0.12, z1 - 0.12), 0);
      final node = Node(mesh: Mesh(goal.build()!, m.goal))..visible = false;
      _goals.add(node);
      s.add(node);
      // Start line.
      paint.flatQuad(
        vm.Vector2(e.start.x - 1.5, e.start.y - 2.6),
        vm.Vector2(e.start.x + 1.5, e.start.y - 2.6),
        vm.Vector2(e.start.x + 1.5, e.start.y - 2.45),
        vm.Vector2(e.start.x - 1.5, e.start.y - 2.45),
        0,
      );
    }
    s.add(Node(mesh: Mesh(paint.build()!, m.paint)));

    // Cones.
    final coneGeo = CylinderGeometry(bottomRadius: 0.22, topRadius: 0.03, height: 0.7, radialSegments: 12);
    final bandGeo = CylinderGeometry(bottomRadius: 0.135, topRadius: 0.105, height: 0.12, radialSegments: 12);
    final baseGeo = CuboidGeometry(vm.Vector3(0.45, 0.04, 0.45));
    void cone(double x, double z) {
      final n = Node(name: 'cone')
        ..position = vm.Vector3(x, 0, z)
        ..add(Node(mesh: Mesh(baseGeo, m.cone))..position = vm.Vector3(0, 0.02, 0))
        ..add(Node(mesh: Mesh(coneGeo, m.cone))..position = vm.Vector3(0, 0.39, 0))
        ..add(Node(mesh: Mesh(bandGeo, m.coneWhite))..position = vm.Vector3(0, 0.45, 0));
      s.add(n);
      final c = _Cone(n, vm.Vector2(x, z));
      _cones.add(c);
      g.obstacles.add(Obstacle(c.pos, 0.22, onHit: (impact) => _hitCone(c)));
    }

    for (var z = -24.0; z <= 18; z += 4) {
      cone(-37.4, z);
      cone(-32.6, z);
    }
    for (var z = 13.0; z >= -18; z -= 3.5) {
      cone(-2.4, z);
      cone(2.4, z);
    }
    for (final z in [-29.0, -19.0, 15.0, 25.0]) {
      cone(kerbX - 0.4, z);
    }

    // Kerb for the parallel park, and the two parked cars.
    s.add(Node(mesh: Mesh(CuboidGeometry(vm.Vector3(0.3, 0.15, 64)), m.concrete))..position = vm.Vector3(kerbX + 0.15, 0.075, 0));
    s.add(Node(mesh: Mesh(PlaneGeometry(width: 3, depth: 64), pbr(0.55, 0.55, 0.53, rough: 0.9, layer: 3)))
      ..position = vm.Vector3(kerbX + 1.8, 0.15, 0));
    for (final (z, col) in [(-2.0, vm.Vector3(0.5, 0.05, 0.04)), (9.5, vm.Vector3(0.05, 0.12, 0.35))]) {
      final c = CarModel(g.assets, GameAssets.carPaint(col));
      c.root.position = vm.Vector3(37.3, 0, z);
      s.add(c.root);
      for (final dz in [-1.45, 0.0, 1.45]) {
        g.obstacles.add(Obstacle(vm.Vector2(37.3, z + dz), 0.95, onHit: _hitCar));
      }
    }

    // Fence and a small driving-school office.
    final post = CylinderGeometry(bottomRadius: 0.05, topRadius: 0.05, height: 1.4, radialSegments: 6);
    for (var x = -56.0; x <= 56; x += 4) {
      for (final z in [-41.0, 41.0]) {
        s.add(Node(mesh: Mesh(post, m.pole))..position = vm.Vector3(x, 0.7, z));
      }
    }
    for (var z = -41.0; z <= 41; z += 4) {
      for (final x in [-56.0, 56.0]) {
        s.add(Node(mesh: Mesh(post, m.pole))..position = vm.Vector3(x, 0.7, z));
      }
    }
    for (final (pos, size) in [
      (vm.Vector3(0, 1.3, -41), vm.Vector3(112, 0.06, 0.06)),
      (vm.Vector3(0, 1.3, 41), vm.Vector3(112, 0.06, 0.06)),
      (vm.Vector3(-56, 1.3, 0), vm.Vector3(0.06, 0.06, 82)),
      (vm.Vector3(56, 1.3, 0), vm.Vector3(0.06, 0.06, 82)),
    ]) {
      s.add(Node(mesh: Mesh(CuboidGeometry(size), m.pole))..position = pos);
    }
    s
      ..add(Node(mesh: Mesh(CuboidGeometry(vm.Vector3(12, 3.4, 7)), pbr(0.95, 0.88, 0.62)))..position = vm.Vector3(-20, 1.7, 48))
      ..add(Node(mesh: Mesh(CuboidGeometry(vm.Vector3(13, 0.3, 8)), pbr(0.55, 0.3, 0.22)))..position = vm.Vector3(-20, 3.55, 48));
    final rng = math.Random(2);
    for (var i = 0; i < 40; i++) {
      final a = rng.nextDouble() * math.pi * 2;
      final r = 75 + rng.nextDouble() * 120;
      final x = math.cos(a) * r, z = math.sin(a) * r;
      final h = 7 + rng.nextDouble() * 5;
      s
        ..add(Node(mesh: Mesh(CylinderGeometry(bottomRadius: 0.2, topRadius: 0.14, height: h, radialSegments: 6), m.trunk))..position = vm.Vector3(x, h / 2, z))
        ..add(Node(mesh: Mesh(IcosphereGeometry(radius: 1), m.palm))
          ..position = vm.Vector3(x, h, z)
          ..scale = vm.Vector3(2.8, 0.7, 2.8));
    }
  }

  void _hitCone(_Cone c) {
    if (c.down) return;
    c.down = true;
    final away = c.pos - _g.pos;
    final ang = math.atan2(away.x, away.y);
    c.node
      ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), ang) * vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), math.pi / 2)
      ..position = vm.Vector3(c.pos.x + away.normalized().x * 0.3, 0.22, c.pos.y + away.normalized().y * 0.3);
    if (_running) {
      ex[current].cones++;
      _g.addFault(const L('Plot touché', 'Cone touched'), Severity.minor);
    }
  }

  bool get _running => current < ex.length && ex[current].success == null;

  void _hitCar(double impact) {
    final g = _g;
    g.pos -= g.forward * (g.speed.sign * 0.25);
    g.speed = 0;
    if (_running) {
      g.addFault(const L('Contact avec un véhicule', 'Touched a vehicle'), Severity.serious);
      _end(false);
    }
  }

  void _startExercise() {
    final e = ex[current];
    for (final c in _cones) {
      if (!c.down) continue;
      c.down = false;
      c.node
        ..rotation = vm.Quaternion.identity()
        ..position = vm.Vector3(c.pos.x, 0, c.pos.y);
    }
    for (var i = 0; i < _goals.length; i++) {
      _goals[i].visible = i == current;
    }
    _g.placeCar(e.start, e.heading);
    _exTime = 0;
    _still = 0;
    _moved = 0;
    _indicated = false;
    _g.say(AppState.instance.t(e.title), time: 3);
  }

  @override
  double? get timeLeft => _next >= 0 || _endTimer >= 0 || current >= ex.length || ex[current].success != null
      ? null
      : exTimeLimit - _exTime;

  @override
  void start(DriveGame g) {
    current = 0;
    _startExercise();
  }

  void _end(bool ok) {
    final e = ex[current];
    if (e.success != null) return;
    e.success = ok;
    final app = AppState.instance;
    if (ok) {
      app.event('exercise_ok');
      app.addXp(40, L('Exercice réussi', 'Exercise passed'));
      if (e.cones == 0) {
        app.event('clean_exercise');
        app.addXp(20, const L('Aucun plot touché', 'No cone touched'));
      }
      if (e.parallel) app.event('parallel_ok');
    }
    _g.say(ok ? app.tr('Exercice réussi !', 'Exercise passed!') : app.tr('Exercice échoué', 'Exercise failed'),
        color: ok ? const ui.Color(0xFF69F0AE) : const ui.Color(0xFFFF5252));
    _next = 2.5;
  }

  @override
  void update(DriveGame g, double dt) {
    if (g.phase != DrivePhase.driving) return;
    if (_endTimer >= 0) {
      _endTimer -= dt;
      if (_endTimer < 0) g.finish();
      return;
    }
    if (_next >= 0) {
      _next -= dt;
      if (_next < 0) {
        current++;
        if (current >= ex.length) {
          _endTimer = 0.5;
        } else {
          _startExercise();
        }
      }
      return;
    }
    final e = ex[current];
    _exTime += dt;
    if (g.indicator == -1) _indicated = true;
    _moved += g.speed.abs() * dt;
    if (current == 0 && _moved > 2 && !_indicated) {
      _indicated = true;
      g.addFault(const L('Démarrage sans clignotant', 'Moved off without indicating'), Severity.minor);
    }
    if (g.kmh > 25) {
      g.say(AppState.instance.tr('Trop vite sur le plateau !', 'Too fast on the yard!'));
    }
    if (_exTime > exTimeLimit) {
      g.addFault(const L('Temps dépassé', 'Time limit exceeded'), Severity.serious);
      _end(false);
      return;
    }
    // Parked: whole car in the box, stopped.
    final inside = _corners(g).every((c) => c.x > e.box.$1 && c.x < e.box.$3 && c.y > e.box.$2 && c.y < e.box.$4);
    var aligned = true;
    if (e.parallel) {
      final dev = math.atan2(math.sin(g.heading), math.cos(g.heading)).abs();
      aligned = dev < 0.2 || dev > math.pi - 0.2;
    }
    if (inside && aligned && g.speed.abs() < 0.05) {
      _still += dt;
      if (_still > 1.2) {
        if (e.reverse && !g.reverse && !e.parallel) {
          g.addFault(const L('Exercice fait sans marche arrière', 'Done without reversing'), Severity.serious);
          _end(false);
        } else {
          _end(true);
        }
      }
    } else {
      _still = 0;
    }
  }

  List<vm.Vector2> _corners(DriveGame g) {
    final f = g.forward * g.halfLength, r = g.rightDir * g.halfWidth;
    return [g.pos + f + r, g.pos + f - r, g.pos - f + r, g.pos - f - r];
  }

  @override
  double? collideStatic(DriveGame g) {
    // Kerb: the tyres climb it, the car is pushed back.
    double? hit;
    for (final c in _corners(g)) {
      if (c.x > kerbX && c.y > -32 && c.y < 32) {
        g.pos.x -= c.x - kerbX;
        hit = g.speed.abs();
      }
    }
    _kerbCool = math.max(0, _kerbCool - 1 / 60);
    if (hit != null && _running && hit > 0.4 && _kerbCool <= 0) {
      _kerbCool = 3;
      g.addFault(const L('Roue sur le trottoir', 'Wheel on the kerb'), Severity.minor);
    }
    // Fence.
    final lim = vm.Vector2(54, 39);
    if (g.pos.x.abs() > lim.x || g.pos.y.abs() > lim.y) {
      g.pos.x = g.pos.x.clamp(-lim.x, lim.x);
      g.pos.y = g.pos.y.clamp(-lim.y, lim.y);
      hit = g.speed.abs();
    }
    return hit;
  }

  @override
  Guidance? get guidance {
    if (current >= ex.length) return null;
    final e = ex[current];
    final app = AppState.instance;
    final c = vm.Vector2((e.box.$1 + e.box.$3) / 2, (e.box.$2 + e.box.$4) / 2);
    return Guidance(
      text: app.t(e.hint),
      distance: (c - _g.pos).length,
      turn: e.reverse ? 4 : 0,
      street: app.t(e.title),
    );
  }

  @override
  (bool, int) grade(DriveGame g) {
    final done = ex.where((e) => e.success == true).length;
    final pen = g.penalty;
    final ok = done == ex.length && pen <= 3;
    return (ok, math.max(0, done * 33 + 1 - pen * 5));
  }

  @override
  L get resultSummary {
    final done = ex.where((e) => e.success == true).length;
    if (done < ex.length) {
      return L('$done exercice(s) réussi(s) sur ${ex.length}.', '$done of ${ex.length} exercises passed.');
    }
    if (_g.penalty > 3) return L('Trop de pénalités (${_g.penalty}).', 'Too many penalties (${_g.penalty}).');
    return const L('Manœuvres maîtrisées. En route pour la ville !', 'Manoeuvres mastered. On to the city!');
  }
}
