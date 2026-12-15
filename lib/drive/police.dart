import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../game/builders.dart';
import 'ground.dart';

/// A police car that comes after the learner in town (a red light run or
/// heavy speeding outside the exam): it follows the car's own track, light
/// bar flashing, until the learner pulls over and stops, then checks the
/// papers and leaves. Never on the national roads.
class PoliceCar {
  PoliceCar(GameAssets a, Scene scene) {
    final white = GameAssets.carPaint(vm.Vector3(0.92, 0.93, 0.95));
    _car = CarModel(a, white, roofPaint: GameAssets.carPaint(vm.Vector3(0.05, 0.16, 0.45)));
    _red = PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(0.9, 0.05, 0.05, 1)
      ..emissiveFactor = vm.Vector4(0, 0, 0, 1);
    _blue = PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(0.05, 0.2, 0.95, 1)
      ..emissiveFactor = vm.Vector4(0, 0, 0, 1);
    final bar = CuboidGeometry(vm.Vector3(0.55, 0.14, 0.26));
    _car.root
      ..add(Node(mesh: Mesh(bar, _red))..position = vm.Vector3(0.3, 1.55, -0.2))
      ..add(Node(mesh: Mesh(bar, _blue))..position = vm.Vector3(-0.3, 1.55, -0.2))
      // POLICE side band.
      ..add(Node(mesh: Mesh(CuboidGeometry(vm.Vector3(1.86, 0.16, 3.2)), _blue))..position = vm.Vector3(0, 0.78, 0));
    _car.root.visible = false;
    scene.add(_car.root);
  }

  late final CarModel _car;
  late final PhysicallyBasedMaterial _red, _blue;

  /// 'off', 'chase' (follows, the learner must stop), 'check' (stopped
  /// behind the learner), 'leave'.
  String state = 'off';
  double _t = 0, _stopped = 0, _flash = 0;
  vm.Vector2 pos = vm.Vector2.zero();
  double heading = 0;

  /// The learner's last positions: the police drives along them.
  final List<vm.Vector2> _trail = [];

  bool get active => state != 'off';

  /// Arrives behind the learner at [at], heading [h].
  void start(vm.Vector2 at, double h) {
    final back = vm.Vector2(math.sin(h), math.cos(h)) * -45.0;
    pos = at + back;
    heading = h;
    _trail
      ..clear()
      ..add(pos.clone())
      ..add(at.clone());
    state = 'chase';
    _t = 0;
    _stopped = 0;
    _car.root.visible = true;
  }

  void stop() {
    state = 'off';
    _car.root.visible = false;
  }

  /// Returns 'stopped' once the learner pulled over and waited, 'fled' when
  /// they did not stop in time, 'done' when the check is over; null
  /// otherwise.
  String? update(double dt, vm.Vector2 player, double playerHeading, double playerSpeed) {
    if (state == 'off') return null;
    _t += dt;
    _flash += dt;
    final on = (_flash * 4).floor().isEven;
    _red.emissiveFactor = on ? vm.Vector4(3, 0.1, 0.1, 1) : vm.Vector4(0, 0, 0, 1);
    _blue.emissiveFactor = on ? vm.Vector4(0, 0, 0, 1) : vm.Vector4(0.1, 0.3, 3, 1);

    if (_trail.isEmpty || (_trail.last - player).length > 2) _trail.add(player.clone());
    String? result;
    switch (state) {
      case 'chase':
        // Stay 12 m behind, along the learner's track.
        _follow(dt, 12, 16);
        if (playerSpeed.abs() < 0.4 && (pos - player).length < 25) {
          _stopped += dt;
          if (_stopped > 2.5) {
            state = 'check';
            _t = 0;
            result = 'stopped';
          }
        } else {
          _stopped = 0;
        }
        if (state == 'chase' && _t > 35) {
          state = 'leave';
          _t = 0;
          result = 'fled';
        }
      case 'check':
        _follow(dt, 9, 6);
        if (_t > 7) {
          state = 'leave';
          _t = 0;
          result = 'done';
        }
      case 'leave':
        // Overtakes on the left and drives off, then disappears.
        final f = vm.Vector2(math.sin(heading), math.cos(heading));
        pos += f * (14 * dt) + vm.Vector2(f.y, -f.x) * (-2.5 * dt);
        if (_t > 6 || (pos - player).length > 120) stop();
    }
    Ground.pose(_car.root, pos, heading);
    return result;
  }

  /// Moves along the trail toward [gap] metres behind its end, at up to
  /// [maxSpeed] m/s.
  void _follow(double dt, double gap, double maxSpeed) {
    while (_trail.length > 2 && (_trail[1] - pos).length < 1.5) {
      _trail.removeAt(0);
    }
    var remaining = 0.0;
    for (var i = 1; i < _trail.length; i++) {
      remaining += (_trail[i] - _trail[i - 1]).length;
    }
    remaining += (_trail.length > 1 ? (_trail[1] - pos).length : 0);
    final want = remaining - gap;
    if (want <= 0 || _trail.length < 2) return;
    final step = math.min(want, maxSpeed * dt * (want > 30 ? 1.6 : 1));
    final to = _trail[1] - pos;
    if (to.length < 1e-3) return;
    final d = to.normalized();
    pos += d * math.min(step, to.length);
    heading = math.atan2(d.x, d.y);
  }
}
