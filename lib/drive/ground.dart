import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// Height of the ground under the drive. Towns are flat (0); a national
/// road climbs and descends hills (the Mayombe between Pointe-Noire and
/// Dolisie): its profile comes with the map (road_trip.dart, 'elev').
///
/// Everything that stands on the ground reads it: the road and building
/// meshes (MeshAcc with ground: true), the trees, the props placed by
/// [liftTree], the player's vehicle, the traffic and the pedestrians.
class Ground {
  Ground._();

  static List<vm.Vector2> _pts = const [];
  static List<double> _h = const [];
  static final Map<int, List<int>> _grid = {};
  static const _cell = 40.0;

  /// True on a flat map (cities): every query answers 0 at once.
  static bool get flat => _pts.isEmpty;

  /// Sets the road profile: points along the road centre (every ~10 m) and
  /// their heights. Empty lists make the world flat again.
  static void set(List<vm.Vector2> pts, List<double> h) {
    _pts = pts;
    _h = h;
    _grid.clear();
    _lifted = Expando<bool>();
    for (var i = 0; i < pts.length; i++) {
      (_grid[_key(pts[i].x, pts[i].y)] ??= []).add(i);
    }
  }

  static void clear() => set(const [], const []);

  static int _key(double x, double z) => ((x / _cell).floor() & 0xFFFF) << 16 | ((z / _cell).floor() & 0xFFFF);

  static int _nearest(double x, double z) {
    final cx = (x / _cell).floor(), cz = (z / _cell).floor();
    var best = -1;
    var bd = double.infinity;
    // Rings of cells around the point until a sample is found (and one more
    // ring, a closer sample may sit just across a cell border).
    for (var r = 0; r < 40; r++) {
      for (var ix = cx - r; ix <= cx + r; ix++) {
        for (var iz = cz - r; iz <= cz + r; iz++) {
          if (r > 0 && ix != cx - r && ix != cx + r && iz != cz - r && iz != cz + r) continue;
          final list = _grid[(ix & 0xFFFF) << 16 | (iz & 0xFFFF)];
          if (list == null) continue;
          for (final i in list) {
            final p = _pts[i];
            final d = (p.x - x) * (p.x - x) + (p.y - z) * (p.y - z);
            if (d < bd) {
              bd = d;
              best = i;
            }
          }
        }
      }
      if (best >= 0 && math.sqrt(bd) < r * _cell) break;
    }
    if (best < 0) {
      // Far from everything: brute force (rare).
      for (var i = 0; i < _pts.length; i++) {
        final p = _pts[i];
        final d = (p.x - x) * (p.x - x) + (p.y - z) * (p.y - z);
        if (d < bd) {
          bd = d;
          best = i;
        }
      }
    }
    return best;
  }

  /// Height of the ground at (x, z): the road's height at the nearest point
  /// of its centre line, interpolated between samples. The ground across the
  /// road is level, as on a real embankment.
  static double at(double x, double z) {
    if (_pts.isEmpty) return 0;
    final i = _nearest(x, z);
    if (i < 0) return 0;
    // Project on the segment before or after the nearest sample.
    double seg(int a, int b) {
      final pa = _pts[a], pb = _pts[b];
      final dx = pb.x - pa.x, dz = pb.y - pa.y;
      final l2 = dx * dx + dz * dz;
      if (l2 < 1e-6) return -1;
      final t = ((x - pa.x) * dx + (z - pa.y) * dz) / l2;
      return t;
    }

    if (i + 1 < _pts.length) {
      final t = seg(i, i + 1);
      if (t >= 0 && t <= 1) return _h[i] + (_h[i + 1] - _h[i]) * t;
    }
    if (i > 0) {
      final t = seg(i - 1, i);
      if (t >= 0 && t <= 1) return _h[i - 1] + (_h[i] - _h[i - 1]) * t;
    }
    return _h[i];
  }

  static double atV(vm.Vector2 p) => at(p.x, p.y);

  /// Slope along [dir] at [p] (rise per metre, positive uphill).
  static double grade(vm.Vector2 p, vm.Vector2 dir, [double reach = 2.5]) {
    if (_pts.isEmpty) return 0;
    return (atV(p + dir * reach) - atV(p - dir * reach)) / (2 * reach);
  }

  /// Puts [n] at [pos] on the ground, turned to [heading] (radians, forward
  /// = (sin, cos)) and tilted with the slope: nose up uphill, rolled across
  /// a banked road. [reach] is about half the vehicle's length.
  static void pose(Node n, vm.Vector2 pos, double heading, {double reach = 2, double lift = 0}) {
    final yaw = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), heading);
    if (_pts.isEmpty) {
      n
        ..position = vm.Vector3(pos.x, lift, pos.y)
        ..rotation = yaw;
      return;
    }
    final f = vm.Vector2(math.sin(heading), math.cos(heading));
    final r = vm.Vector2(f.y, -f.x);
    final pitch = math.atan(grade(pos, f, reach));
    final roll = math.atan(grade(pos, r, 1));
    n
      ..position = vm.Vector3(pos.x, atV(pos) + lift, pos.y)
      ..rotation = yaw * vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), -pitch) * vm.Quaternion.axisAngle(vm.Vector3(0, 0, 1), roll);
  }

  static Expando<bool> _lifted = Expando<bool>();

  /// Keeps [n] where it is (never lifted by [liftTree]).
  static void pin(Node n) => _lifted[n] = true;

  /// Raises to the ground every object placed under [n] (once each): nodes
  /// with a position are lifted by the ground height there; plain groups at
  /// the origin are walked into. Merged world-space meshes sit at the origin
  /// and are skipped (MeshAcc already lifted their vertices).
  static void liftTree(Node n) {
    if (_pts.isEmpty) return;
    for (final c in n.children) {
      if (_lifted[c] == true) continue;
      final p = c.position;
      if (p.x != 0 || p.z != 0) {
        c.position = vm.Vector3(p.x, p.y + at(p.x, p.z), p.z);
        _lifted[c] = true;
      } else if (c.mesh == null) {
        liftTree(c);
      }
    }
  }
}
