import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

// ------------------------------------------------------------ procedural noise

/// Tileable value noise: a random lattice of [period] cells that wraps.
class _Noise {
  _Noise(this.period, math.Random r)
    : _v = List.generate(period * period, (_) => r.nextDouble());
  final int period;
  final List<double> _v;

  double _at(int x, int y) => _v[(y % period) * period + (x % period)];

  /// Samples at [u],[v] in 0..1 (wraps).
  double sample(double u, double v) {
    final x = u * period, y = v * period;
    final xi = x.floor(), yi = y.floor();
    var fx = x - xi, fy = y - yi;
    fx = fx * fx * (3 - 2 * fx);
    fy = fy * fy * (3 - 2 * fy);
    final a = _at(xi, yi), b = _at(xi + 1, yi);
    final c = _at(xi, yi + 1), d = _at(xi + 1, yi + 1);
    return (a + (b - a) * fx) + ((c + (d - c) * fx) - (a + (b - a) * fx)) * fy;
  }
}

double _fbm(List<_Noise> octaves, double u, double v) {
  var sum = 0.0, amp = 0.5, norm = 0.0;
  for (final n in octaves) {
    sum += n.sample(u, v) * amp;
    norm += amp;
    amp *= 0.5;
  }
  return sum / norm;
}

List<_Noise> _octaves(math.Random r, int base, int count) => [
  for (var i = 0; i < count; i++) _Noise(base << i, r),
];

int _b(double x) => (x.clamp(0.0, 1.0) * 255).round();

/// Shared geometry, materials and textures, built once after the engine is
/// ready.
class GameAssets {
  /// Phone or tablet (native or browser): mobile GPUs, often without the
  /// half-float targets image-based reflections need. Materials then avoid
  /// the clearcoat variant and strong metals, which would render black when
  /// reflections are missing, and keep their look from the sun and colour.
  static final bool mobile =
      defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

  GameAssets() {
    final r = math.Random(7);
    _buildTextures(r);

    // Tinted, see-through glass: the drivers show behind the windows.
    glass = _pbr(0.02, 0.03, 0.04, rough: 0.05, metal: 0.2)
      ..baseColorFactor = vm.Vector4(0.02, 0.03, 0.04, 0.62)
      ..alphaMode = AlphaMode.blend;
    tire = _pbr(0.03, 0.03, 0.03, rough: 0.85);
    rim = _pbr(0.75, 0.75, 0.78, rough: 0.25, metal: mobile ? 0.3 : 1);
    trim = _pbr(0.04, 0.04, 0.045, rough: 0.5);
    chrome = _pbr(0.9, 0.9, 0.92, rough: mobile ? 0.3 : 0.1, metal: mobile ? 0.3 : 1);
    plate = _pbr(0.9, 0.9, 0.85, rough: 0.4);
    headlight = _pbr(1, 1, 0.95, rough: 0.1)
      ..emissiveFactor = vm.Vector4(2, 2, 1.8, 1);
    tailOff = _pbr(0.35, 0.0, 0.0, rough: 0.2)
      ..emissiveFactor = vm.Vector4(0.6, 0.02, 0.02, 1);
    tailOn = _pbr(0.8, 0.0, 0.0, rough: 0.2)
      ..emissiveFactor = vm.Vector4(9, 0.2, 0.1, 1);
    indOff = _pbr(0.5, 0.3, 0.05, rough: 0.2);
    indOn = _pbr(1, 0.6, 0.1, rough: 0.2)
      ..emissiveFactor = vm.Vector4(8, 3.5, 0.3, 1);

    road = _pbr(1, 1, 1, rough: mobile ? 0.85 : 1)
      ..baseColorTexture = asphaltTex
      ..depthLayer = 1;
    if (!mobile) road.metallicRoughnessTexture = asphaltRoughTex;
    shoulder = _pbr(1, 1, 1, rough: 0.95)
      ..baseColorTexture = gravelTex
      ..depthLayer = 1;
    grass = _pbr(1, 1, 1, rough: 1)..baseColorTexture = grassTex;
    paint = _pbr(0.85, 0.85, 0.85, rough: 0.55)..depthLayer = 2;
    yellowPaint = _pbr(0.9, 0.7, 0.1, rough: 0.55)..depthLayer = 2;

    bark = _pbr(0.25, 0.16, 0.09, rough: 1);
    pine = _pbr(0.06, 0.2, 0.08, rough: 0.95);
    leaves = _pbr(0.12, 0.3, 0.08, rough: 0.9);
    leaves2 = _pbr(0.25, 0.35, 0.08, rough: 0.9);
    metal = _pbr(0.55, 0.57, 0.6, rough: 0.35, metal: mobile ? 0.3 : 0.9);
    concrete = _pbr(0.55, 0.54, 0.52, rough: 0.9);
    lampGlow = _pbr(1, 0.9, 0.7, rough: 0.3);
    rock = _pbr(0.3, 0.29, 0.3, rough: 1);
    snow = _pbr(0.92, 0.93, 0.97, rough: 0.7);
    signGreen = _pbr(0.02, 0.28, 0.12, rough: 0.5);
    signWhite = _pbr(0.9, 0.9, 0.9, rough: 0.5)..depthLayer = 1;
    wall = _pbr(0.8, 0.75, 0.65, rough: 0.9);
    wall2 = _pbr(0.65, 0.68, 0.72, rough: 0.9);
    roofTile = _pbr(0.45, 0.15, 0.1, rough: 0.85);
    windowLit = _pbr(0.1, 0.1, 0.1, rough: 0.2)..depthLayer = 1;

    coin = _pbr(1, 0.78, 0.2, rough: 0.2, metal: 1)
      ..emissiveFactor = vm.Vector4(0.5, 0.35, 0, 1);
    nitro = _pbr(0.1, 0.45, 1, rough: 0.25, metal: 0.6)
      ..emissiveFactor = vm.Vector4(0.2, 0.7, 2.5, 1);
    repair = _pbr(0.1, 0.8, 0.3, rough: 0.3)
      ..emissiveFactor = vm.Vector4(0.2, 1.6, 0.4, 1);
    truckBox = _pbr(0.85, 0.85, 0.82, rough: 0.55);
    grey = _pbr(0.2, 0.2, 0.22, rough: 0.7);
  }

  static PhysicallyBasedMaterial _pbr(
    double r,
    double g,
    double b, {
    double rough = 0.5,
    double metal = 0,
  }) => PhysicallyBasedMaterial()
    ..baseColorFactor = vm.Vector4(r, g, b, 1)
    ..roughnessFactor = rough
    ..metallicFactor = metal;

  /// Glossy clear-coated automotive paint.
  static PhysicallyBasedMaterial carPaint(vm.Vector3 c) => mobile
      ? _pbr(c.x, c.y, c.z, rough: 0.35, metal: 0.1)
      : (_pbr(c.x, c.y, c.z, rough: 0.38, metal: 0.55)
          ..clearcoat = 1
          ..clearcoatRoughness = 0.04);

  // ---- Textures ----
  late final Texture2D asphaltTex, asphaltRoughTex, grassTex, gravelTex;
  late final Texture2D softDot;

  void _buildTextures(math.Random r) {
    // Asphalt: one texture spans one lane (u) by 4 m (v). Darker, smoother
    // wheel tracks run where tires polish the surface.
    const n = 256;
    final patches = _octaves(r, 4, 4);
    final grain = _octaves(r, 64, 2);
    final color = Uint8List(n * n * 4);
    final mr = Uint8List(n * n * 4);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final u = x / n, v = y / n;
        final p = _fbm(patches, u, v);
        final g = _fbm(grain, u, v);
        final speck = r.nextDouble();
        final track =
            math.exp(-math.pow((u - 0.25) / 0.06, 2)) +
            math.exp(-math.pow((u - 0.75) / 0.06, 2));
        var c = 0.36 + (p - 0.5) * 0.12 + (g - 0.5) * 0.1 - track * 0.05;
        if (speck > 0.97) c += 0.12 * (speck - 0.97) / 0.03;
        if (speck < 0.02) c -= 0.08;
        final i = (y * n + x) * 4;
        color[i] = _b(c);
        color[i + 1] = _b(c);
        color[i + 2] = _b(c * 1.03);
        color[i + 3] = 255;
        mr[i] = 255;
        mr[i + 1] = _b(0.82 - track * 0.25 + (g - 0.5) * 0.15);
        mr[i + 2] = 0;
        mr[i + 3] = 255;
      }
    }
    asphaltTex = Texture2D.fromPixels(color, n, n);
    asphaltRoughTex = Texture2D.fromPixels(
      mr,
      n,
      n,
      content: TextureContent.data,
    );

    // Grass: mottled greens with fine blade grain.
    final gp = _octaves(r, 4, 4);
    final gb = _octaves(r, 128, 1);
    final grass = Uint8List(n * n * 4);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final u = x / n, v = y / n;
        final p = _fbm(gp, u, v);
        final blade = gb.first.sample(u, v) * 0.5 + r.nextDouble() * 0.5;
        final dry = (p - 0.55).clamp(0.0, 1.0) * 2;
        final i = (y * n + x) * 4;
        grass[i] = _b(0.22 + dry * 0.25 + blade * 0.08);
        grass[i + 1] = _b(0.38 + p * 0.15 + blade * 0.12);
        grass[i + 2] = _b(0.12 + blade * 0.05);
        grass[i + 3] = 255;
      }
    }
    grassTex = Texture2D.fromPixels(grass, n, n);

    // Gravel shoulder.
    const m = 128;
    final gr = Uint8List(m * m * 4);
    final gn = _octaves(r, 16, 2);
    for (var y = 0; y < m; y++) {
      for (var x = 0; x < m; x++) {
        final c =
            0.45 +
            (_fbm(gn, x / m, y / m) - 0.5) * 0.2 +
            (r.nextDouble() - 0.5) * 0.18;
        final i = (y * m + x) * 4;
        gr[i] = _b(c * 1.02);
        gr[i + 1] = _b(c);
        gr[i + 2] = _b(c * 0.92);
        gr[i + 3] = 255;
      }
    }
    gravelTex = Texture2D.fromPixels(gr, m, m);

    // Soft round sprite for smoke, dust and flames.
    const s = 64;
    final dot = Uint8List(s * s * 4);
    for (var y = 0; y < s; y++) {
      for (var x = 0; x < s; x++) {
        final dx = (x + 0.5) / s * 2 - 1, dy = (y + 0.5) / s * 2 - 1;
        final d = math.min(1.0, math.sqrt(dx * dx + dy * dy));
        final a = math.pow(1 - d * d, 2).toDouble();
        final i = (y * s + x) * 4;
        dot[i] = 255;
        dot[i + 1] = 255;
        dot[i + 2] = 255;
        dot[i + 3] = _b(a);
      }
    }
    softDot = Texture2D.fromPixels(
      dot,
      s,
      s,
      sampling: const TextureSampling(mipmaps: false),
    );
  }

  late final PhysicallyBasedMaterial glass,
      tire,
      rim,
      trim,
      chrome,
      plate,
      headlight,
      tailOff,
      tailOn,
      indOff,
      indOn,
      road,
      shoulder,
      paint,
      yellowPaint,
      grass,
      bark,
      pine,
      leaves,
      leaves2,
      metal,
      concrete,
      lampGlow,
      rock,
      snow,
      signGreen,
      signWhite,
      wall,
      wall2,
      roofTile,
      windowLit,
      coin,
      nitro,
      repair,
      truckBox,
      grey;

  // ---- Car parts ----
  final chassis = CuboidGeometry(vm.Vector3(1.9, 0.5, 4.4));
  final cabin = CuboidGeometry(vm.Vector3(1.6, 0.45, 1.4));
  final windshield = WedgeGeometry(vm.Vector3(1.6, 0.45, 0.8));
  final rearWindow = WedgeGeometry(vm.Vector3(1.6, 0.45, 0.6));
  final roof = CuboidGeometry(vm.Vector3(1.62, 0.06, 1.42));
  final bumper = CuboidGeometry(vm.Vector3(1.96, 0.22, 0.2));
  final grille = CuboidGeometry(vm.Vector3(1.0, 0.18, 0.04));
  final mirror = CuboidGeometry(vm.Vector3(0.18, 0.12, 0.1));
  final plateGeo = CuboidGeometry(vm.Vector3(0.5, 0.12, 0.03));
  final spoiler = CuboidGeometry(vm.Vector3(1.9, 0.06, 0.38));
  final spoilerLeg = CuboidGeometry(vm.Vector3(0.08, 0.28, 0.12));
  final pipe = CylinderGeometry(
    bottomRadius: 0.055,
    topRadius: 0.055,
    height: 0.22,
    radialSegments: 10,
  );
  final wheel = CylinderGeometry(
    bottomRadius: 0.36,
    topRadius: 0.36,
    height: 0.3,
    radialSegments: 24,
  );
  final hub = CylinderGeometry(
    bottomRadius: 0.22,
    topRadius: 0.22,
    height: 0.32,
    radialSegments: 10,
  );
  final lightBox = CuboidGeometry(vm.Vector3(0.42, 0.13, 0.05));
  final indicatorBox = CuboidGeometry(vm.Vector3(0.1, 0.1, 0.05));

  // ---- Heavy vehicles ----
  final truckCargo = CuboidGeometry(vm.Vector3(2.4, 2.6, 6.2));
  final truckCab = CuboidGeometry(vm.Vector3(2.3, 1.7, 1.9));
  final truckWindow = CuboidGeometry(vm.Vector3(2.0, 0.65, 0.05));
  final truckBase = CuboidGeometry(vm.Vector3(2.0, 0.4, 8.2));
  final truckStripe = CuboidGeometry(vm.Vector3(2.42, 0.25, 6.0));
  final busBody = CuboidGeometry(vm.Vector3(2.45, 2.6, 11.0));
  final busWindows = CuboidGeometry(vm.Vector3(2.47, 0.8, 9.6));
  final busWindshield = CuboidGeometry(vm.Vector3(2.2, 1.0, 0.05));
  final bigMirror = CuboidGeometry(vm.Vector3(0.1, 0.35, 0.15));

  // ---- Scenery ----
  final dash = CuboidGeometry(vm.Vector3(0.15, 0.015, 3.0));
  final trunkGeo = CylinderGeometry(
    bottomRadius: 0.22,
    topRadius: 0.16,
    height: 2.0,
    radialSegments: 8,
  );
  final coneGeo = CylinderGeometry(
    bottomRadius: 1.6,
    topRadius: 0,
    height: 3.2,
    radialSegments: 9,
  );
  final crownGeo = IcosphereGeometry(radius: 1.5);
  final postGeo = CylinderGeometry(
    bottomRadius: 0.1,
    topRadius: 0.08,
    height: 7.5,
    radialSegments: 8,
  );
  final armGeo = CuboidGeometry(vm.Vector3(2.0, 0.1, 0.12));
  final lampGeo = CuboidGeometry(vm.Vector3(0.7, 0.08, 0.3));
  final railPostGeo = CuboidGeometry(vm.Vector3(0.12, 0.7, 0.12));
  final mountainGeo = CylinderGeometry(
    bottomRadius: 1,
    topRadius: 0,
    height: 1,
    radialSegments: 9,
  );
  final snowCapGeo = CylinderGeometry(
    bottomRadius: 0.3,
    topRadius: 0,
    height: 0.3,
    radialSegments: 9,
  );
  final unitBox = CuboidGeometry(vm.Vector3(1, 1, 1));
  final roofWedge = WedgeGeometry(vm.Vector3(1, 1, 1));

  // ---- Pickups ----
  final coinGeo = CylinderGeometry(
    bottomRadius: 0.5,
    topRadius: 0.5,
    height: 0.12,
    radialSegments: 24,
  );
  final nitroGeo = CylinderGeometry(
    bottomRadius: 0.3,
    topRadius: 0.3,
    height: 1.0,
    radialSegments: 16,
  );
  final nitroCap = CylinderGeometry(
    bottomRadius: 0.18,
    topRadius: 0.1,
    height: 0.22,
    radialSegments: 12,
  );
}

Node _part(
  Geometry g,
  Material m,
  double x,
  double y,
  double z, {
  vm.Quaternion? rot,
  vm.Vector3? scale,
}) {
  final n = Node(mesh: Mesh(g, m))..position = vm.Vector3(x, y, z);
  if (rot != null) n.rotation = rot;
  if (scale != null) n.scale = scale;
  return n;
}

final _yAxis = vm.Vector3(0, 1, 0);
final _turnAround = vm.Quaternion.axisAngle(_yAxis, math.pi);
final _toSide = vm.Quaternion.axisAngle(vm.Vector3(0, 0, 1), math.pi / 2);
final _toBack = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), math.pi / 2);

/// Shared light-switching logic for every vehicle: brake lights and turn
/// signals swap the material on their primitives.
class Vehicle {
  Vehicle(this.a) : root = Node(name: 'vehicle');
  final GameAssets a;
  final Node root;
  final List<MeshPrimitive> _tail = [], _indL = [], _indR = [];
  final List<Node> wheels = [];
  bool _brakeOn = false, _leftOn = false, _rightOn = false;

  Node light(
    List<MeshPrimitive> into,
    Geometry g,
    Material m,
    double x,
    double y,
    double z,
  ) {
    final mesh = Mesh(g, m);
    into.add(mesh.primitives.first);
    return Node(mesh: mesh)..position = vm.Vector3(x, y, z);
  }

  Node tailLight(Geometry g, double x, double y, double z) =>
      light(_tail, g, a.tailOff, x, y, z);

  /// [x] sign picks the side: +X is the right of the vehicle.
  Node indicator(double x, double y, double z) =>
      light(x > 0 ? _indR : _indL, a.indicatorBox, a.indOff, x, y, z);

  void setBrake(bool on) {
    if (on == _brakeOn) return;
    _brakeOn = on;
    for (final p in _tail) {
      p.material = on ? a.tailOn : a.tailOff;
    }
  }

  void setIndicators(bool left, bool right) {
    if (left != _leftOn) {
      _leftOn = left;
      for (final p in _indL) {
        p.material = left ? a.indOn : a.indOff;
      }
    }
    if (right != _rightOn) {
      _rightOn = right;
      for (final p in _indR) {
        p.material = right ? a.indOn : a.indOff;
      }
    }
  }

  void addWheel(double x, double y, double z, {bool spins = true}) {
    final w = Node()..position = vm.Vector3(x, y, z);
    w
      ..add(Node(mesh: Mesh(a.wheel, a.tire)))
      ..add(Node(mesh: Mesh(a.hub, a.rim)));
    root.add(w);
    if (spins) wheels.add(w);
    w.rotation = _toSide;
  }

  void setWheelSpin(double angle) {
    final q = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), angle) * _toSide;
    for (final w in wheels) {
      w.rotation = q;
    }
  }
}

/// A car built from primitives. Its nose points along local +Z.
class CarModel extends Vehicle {
  CarModel(
    super.a,
    PhysicallyBasedMaterial body, {
    bool sporty = false,
    PhysicallyBasedMaterial? roofPaint,
    Node? roofSign,
    Node? shell,
  }) {
    bodyNode = Node();
    root.add(bodyNode);
    if (shell != null) {
      // A modelled body (Blender): only the lights and wheels are added.
      bodyNode
        ..add(shell)
        ..add(_part(a.lightBox, a.headlight, 0.6, 0.66, 2.2))
        ..add(_part(a.lightBox, a.headlight, -0.6, 0.66, 2.2))
        ..add(tailLight(a.lightBox, 0.6, 0.72, -2.2))
        ..add(tailLight(a.lightBox, -0.6, 0.72, -2.2))
        ..add(indicator(0.82, 0.66, 2.19))
        ..add(indicator(-0.82, 0.66, 2.19))
        ..add(indicator(0.82, 0.72, -2.19))
        ..add(indicator(-0.82, 0.72, -2.19));
      if (roofSign != null) bodyNode.add(roofSign..position = vm.Vector3(0, 1.43, -0.1));
      for (final (x, z) in [(0.86, 1.4), (-0.86, 1.4), (0.86, -1.4), (-0.86, -1.4)]) {
        addWheel(x, 0.36, z);
      }
      return;
    }
    bodyNode
      ..add(_part(a.chassis, body, 0, 0.55, 0))
      ..add(_part(a.cabin, a.glass, 0, 1.025, -0.25))
      ..add(_part(a.windshield, a.glass, 0, 0.8, 0.85, rot: _turnAround))
      ..add(_part(a.rearWindow, a.glass, 0, 0.8, -1.25))
      ..add(_part(a.roof, roofPaint ?? body, 0, 1.28, -0.25))
      ..add(_part(a.bumper, a.trim, 0, 0.38, 2.25))
      ..add(_part(a.bumper, a.trim, 0, 0.38, -2.25))
      ..add(_part(a.grille, a.trim, 0, 0.6, 2.215))
      ..add(_part(a.plateGeo, a.plate, 0, 0.4, -2.367))
      ..add(_part(a.mirror, body, 1.02, 0.95, 0.35))
      ..add(_part(a.mirror, body, -1.02, 0.95, 0.35))
      ..add(_part(a.lightBox, a.headlight, 0.6, 0.66, 2.215))
      ..add(_part(a.lightBox, a.headlight, -0.6, 0.66, 2.215))
      ..add(tailLight(a.lightBox, 0.6, 0.68, -2.215))
      ..add(tailLight(a.lightBox, -0.6, 0.68, -2.215))
      ..add(indicator(0.89, 0.66, 2.215))
      ..add(indicator(-0.89, 0.66, 2.215))
      ..add(indicator(0.89, 0.68, -2.215))
      ..add(indicator(-0.89, 0.68, -2.215))
      ..add(_part(a.pipe, a.chrome, 0.5, 0.3, -2.38, rot: _toBack));
    if (roofSign != null) bodyNode.add(roofSign..position = vm.Vector3(0, 1.31, -0.25));
    if (sporty) {
      bodyNode
        ..add(_part(a.pipe, a.chrome, 0.32, 0.3, -2.38, rot: _toBack))
        ..add(_part(a.spoiler, body, 0, 1.12, -1.95))
        ..add(_part(a.spoilerLeg, a.trim, 0.6, 0.94, -1.95))
        ..add(_part(a.spoilerLeg, a.trim, -0.6, 0.94, -1.95));
    }
    for (final (x, z) in [
      (0.86, 1.4),
      (-0.86, 1.4),
      (0.86, -1.4),
      (-0.86, -1.4),
    ]) {
      addWheel(x, 0.36, z);
    }
  }

  late final Node bodyNode;
}

/// A delivery truck. Nose along local +Z, length ~8.2.
class TruckModel extends Vehicle {
  TruckModel(super.a, PhysicallyBasedMaterial cab) {
    root
      ..add(_part(a.truckBase, a.grey, 0, 0.6, 0))
      ..add(_part(a.truckCargo, a.truckBox, 0, 2.1, -0.95))
      ..add(_part(a.truckStripe, cab, 0, 1.3, -0.95))
      ..add(_part(a.truckCab, cab, 0, 1.65, 3.1))
      ..add(_part(a.truckWindow, a.glass, 0, 2.05, 4.06))
      ..add(_part(a.bigMirror, a.trim, 1.25, 2.0, 3.9))
      ..add(_part(a.bigMirror, a.trim, -1.25, 2.0, 3.9))
      ..add(_part(a.lightBox, a.headlight, 0.8, 1.05, 4.06))
      ..add(_part(a.lightBox, a.headlight, -0.8, 1.05, 4.06))
      ..add(_part(a.plateGeo, a.plate, 0, 0.6, -4.12))
      ..add(tailLight(a.lightBox, 0.85, 0.95, -4.1))
      ..add(tailLight(a.lightBox, -0.85, 0.95, -4.1))
      ..add(indicator(1.12, 0.95, -4.1))
      ..add(indicator(-1.12, 0.95, -4.1))
      ..add(indicator(1.12, 1.05, 4.06))
      ..add(indicator(-1.12, 1.05, 4.06));
    for (final z in [3.0, -1.8, -3.1]) {
      addWheel(1.0, 0.36, z);
      addWheel(-1.0, 0.36, z);
    }
  }
}

/// A coach. Nose along local +Z, length 11.
class BusModel extends Vehicle {
  BusModel(super.a, PhysicallyBasedMaterial body) {
    root
      ..add(_part(a.busBody, body, 0, 1.75, 0))
      ..add(_part(a.busWindows, a.glass, 0, 2.35, -0.3))
      ..add(_part(a.busWindshield, a.glass, 0, 2.3, 5.51))
      ..add(_part(a.bigMirror, a.trim, 1.3, 2.4, 5.3))
      ..add(_part(a.bigMirror, a.trim, -1.3, 2.4, 5.3))
      ..add(_part(a.lightBox, a.headlight, 0.85, 0.85, 5.51))
      ..add(_part(a.lightBox, a.headlight, -0.85, 0.85, 5.51))
      ..add(_part(a.plateGeo, a.plate, 0, 0.75, -5.515))
      ..add(tailLight(a.lightBox, 0.9, 1.0, -5.51))
      ..add(tailLight(a.lightBox, -0.9, 1.0, -5.51))
      ..add(indicator(1.12, 1.2, -5.51))
      ..add(indicator(-1.12, 1.2, -5.51))
      ..add(indicator(1.12, 0.85, 5.51))
      ..add(indicator(-1.12, 0.85, 5.51));
    for (final z in [3.6, -3.2]) {
      addWheel(1.05, 0.42, z);
      addWheel(-1.05, 0.42, z);
    }
  }
}

Node buildPine(GameAssets a, math.Random rng) {
  final s = 0.8 + rng.nextDouble() * 0.9;
  return Node(name: 'pine')
    ..add(_part(a.trunkGeo, a.bark, 0, 1.0, 0))
    ..add(_part(a.coneGeo, a.pine, 0, 3.1, 0))
    ..add(_part(a.coneGeo, a.pine, 0, 4.6, 0, scale: vm.Vector3(0.7, 0.8, 0.7)))
    ..scale = vm.Vector3(s, s * (0.9 + rng.nextDouble() * 0.4), s);
}

Node buildOak(GameAssets a, math.Random rng) {
  final s = 0.8 + rng.nextDouble() * 0.7;
  final m = rng.nextBool() ? a.leaves : a.leaves2;
  return Node(name: 'oak')
    ..add(_part(a.trunkGeo, a.bark, 0, 1.0, 0))
    ..add(_part(a.crownGeo, m, 0, 3.1, 0, scale: vm.Vector3(1.2, 1, 1.2)))
    ..add(_part(a.crownGeo, m, 0.7, 3.7, 0.3, scale: vm.Vector3.all(0.7)))
    ..scale = vm.Vector3.all(s);
}

Node buildLamp(GameAssets a, double side) => Node(name: 'lamp')
  ..add(_part(a.postGeo, a.metal, 0, 3.75, 0))
  ..add(_part(a.armGeo, a.metal, -side * 0.95, 7.45, 0))
  ..add(_part(a.lampGeo, a.lampGlow, -side * 1.7, 7.36, 0));

Node buildMountain(GameAssets a, double radius, double height) =>
    Node(name: 'mountain')
      ..add(
        _part(
          a.mountainGeo,
          a.rock,
          0,
          height / 2,
          0,
          scale: vm.Vector3(radius, height, radius),
        ),
      )
      ..add(
        _part(
          a.snowCapGeo,
          a.snow,
          0,
          height * 0.85,
          0,
          scale: vm.Vector3(radius * 1.01, height * 1.01, radius * 1.01),
        ),
      );

/// A house with a pitched roof; faces the road along -X or +X.
Node buildHouse(GameAssets a, math.Random rng) {
  final w = 6 + rng.nextDouble() * 4, d = 7 + rng.nextDouble() * 4;
  final h = 3 + rng.nextDouble() * 3;
  final wallM = rng.nextBool() ? a.wall : a.wall2;
  final root = Node(name: 'house');
  root.add(_part(a.unitBox, wallM, 0, h / 2, 0, scale: vm.Vector3(w, h, d)));
  // Two wedges back to back form a gable roof along Z.
  final rh = 1.5 + rng.nextDouble();
  root
    ..add(
      _part(
        a.roofWedge,
        a.roofTile,
        0,
        h,
        d / 4 + 0.15,
        rot: _turnAround,
        scale: vm.Vector3(w + 0.4, rh, d / 2 + 0.3),
      ),
    )
    ..add(
      _part(
        a.roofWedge,
        a.roofTile,
        0,
        h,
        -d / 4 - 0.15,
        scale: vm.Vector3(w + 0.4, rh, d / 2 + 0.3),
      ),
    );
  // Windows on both long sides.
  for (final side in [-1.0, 1.0]) {
    for (var i = 0; i < 2; i++) {
      root.add(
        _part(
          a.unitBox,
          a.windowLit,
          side * (w / 2 + 0.02),
          h * 0.55,
          (i - 0.5) * d * 0.45,
          scale: vm.Vector3(0.04, 1.0, 1.2),
        ),
      );
    }
  }
  return root;
}

/// A concrete overpass spanning the motorway.
Node buildOverpass(GameAssets a, double roadHalf) {
  final root = Node(name: 'overpass');
  root
    ..add(
      _part(a.unitBox, a.concrete, 0, 7.0, 0, scale: vm.Vector3(80, 1.0, 9)),
    )
    ..add(
      _part(
        a.unitBox,
        a.concrete,
        0,
        7.9,
        4.3,
        scale: vm.Vector3(80, 0.8, 0.3),
      ),
    )
    ..add(
      _part(
        a.unitBox,
        a.concrete,
        0,
        7.9,
        -4.3,
        scale: vm.Vector3(80, 0.8, 0.3),
      ),
    );
  for (final x in [-(roadHalf + 3.5), roadHalf + 3.5, 0.0]) {
    if (x == 0) continue;
    root.add(
      _part(a.unitBox, a.concrete, x, 3.25, 0, scale: vm.Vector3(1.2, 6.5, 6)),
    );
  }
  return root;
}

/// A green motorway sign gantry spanning the road.
Node buildGantry(GameAssets a, double roadHalf) {
  final root = Node(name: 'gantry');
  final span = roadHalf * 2 + 6;
  for (final x in [-span / 2, span / 2]) {
    root.add(
      _part(a.unitBox, a.metal, x, 3.6, 0, scale: vm.Vector3(0.3, 7.2, 0.3)),
    );
  }
  root.add(
    _part(a.unitBox, a.metal, 0, 7.0, 0, scale: vm.Vector3(span, 0.3, 0.3)),
  );
  for (final x in [-roadHalf / 2, roadHalf / 2]) {
    root
      ..add(
        _part(
          a.unitBox,
          a.signGreen,
          x,
          6.0,
          -0.2,
          scale: vm.Vector3(5.5, 2.2, 0.1),
        ),
      )
      // White "text" lines and an arrow-ish bar on the face toward drivers.
      ..add(
        _part(
          a.unitBox,
          a.signWhite,
          x - 0.4,
          6.5,
          -0.26,
          scale: vm.Vector3(3.4, 0.25, 0.02),
        ),
      )
      ..add(
        _part(
          a.unitBox,
          a.signWhite,
          x - 0.8,
          6.0,
          -0.26,
          scale: vm.Vector3(2.6, 0.25, 0.02),
        ),
      )
      ..add(
        _part(
          a.unitBox,
          a.signWhite,
          x + 2.0,
          5.6,
          -0.26,
          scale: vm.Vector3(0.25, 1.0, 0.02),
        ),
      );
  }
  return root;
}

Node buildCoin(GameAssets a) =>
    Node(name: 'coin')..add(_part(a.coinGeo, a.coin, 0, 0, 0, rot: _toBack));

Node buildNitro(GameAssets a) => Node(name: 'nitro')
  ..add(_part(a.nitroGeo, a.nitro, 0, 0, 0))
  ..add(_part(a.nitroCap, a.metal, 0, 0.61, 0));

/// A green repair kit (cross shape).
Node buildRepair(GameAssets a) => Node(name: 'repair')
  ..add(_part(a.unitBox, a.repair, 0, 0, 0, scale: vm.Vector3(1.0, 0.32, 0.32)))
  ..add(
    _part(a.unitBox, a.repair, 0, 0, 0, scale: vm.Vector3(0.32, 1.0, 0.33)),
  );

// ------------------------------------------------------------ particles

/// A particle effect attached to a node, with a live spawn rate.
class Effect {
  Effect(
    GameAssets a, {
    required int max,
    required FloatDistribution lifetime,
    required FloatDistribution size,
    required ColorGradient color,
    required vm.Vector3 direction,
    vm.Vector3? gravity,
    double drag = 0,
    bool additive = false,
    double grow = 2.5,
  }) {
    system = ParticleSystem(
      maxParticles: max,
      shape: PointEmitterShape(direction: direction),
      spawner: Spawner(rate: 0),
      lifetime: lifetime,
      startSize: size,
      gravity: gravity,
      modules: [
        ColorOverLifeModule(GradientColor(color)),
        SizeOverLifeModule(
          CurveFloat(
            ParticleCurve([
              const ParticleKeyframe(0, 0.6),
              ParticleKeyframe(1, grow),
            ]),
          ),
        ),
        if (drag > 0) LinearDragModule(drag),
      ],
    );
    final material = SpriteMaterial(colorTexture: a.softDot)
      ..blendMode = additive ? SpriteBlendMode.additive : SpriteBlendMode.alpha;
    node = Node()
      ..addComponent(
        ParticleEmitterComponent(system: system, material: material),
      );
  }

  late final ParticleSystem system;
  late final Node node;

  double _base = 0, _burstRate = 0, _burstLeft = 0;

  /// Continuous spawn rate (particles per second).
  set rate(double v) => _base = v;
  set speed(FloatDistribution v) => system.startSpeed = v;

  /// Emits roughly [count] extra particles over the next tenth of a second.
  void burst(int count) {
    _burstRate = count / 0.1;
    _burstLeft = 0.1;
  }

  /// Pushes the current rate (base plus any burst) to the spawner.
  void update(double dt) {
    if (_burstLeft > 0) _burstLeft -= dt;
    system.spawner.rate = _base + (_burstLeft > 0 ? _burstRate : 0);
  }
}

/// A minibus (the "foula-foula" kind). Nose along +Z, length 4.9.
class VanModel extends Vehicle {
  VanModel(super.a, PhysicallyBasedMaterial body, {PhysicallyBasedMaterial? stripe}) {
    root
      ..add(_part(a.unitBox, body, 0, 1.25, -0.25, scale: vm.Vector3(1.9, 1.7, 4.3)))
      ..add(_part(a.unitBox, body, 0, 0.75, 2.2, scale: vm.Vector3(1.9, 0.7, 0.6)))
      ..add(_part(a.windshield, a.glass, 0, 1.6, 2.15, rot: _turnAround, scale: vm.Vector3(1.15, 1.6, 0.75)))
      ..add(_part(a.unitBox, a.glass, 0, 1.65, -0.5, scale: vm.Vector3(1.92, 0.6, 3.4)))
      ..add(_part(a.unitBox, a.glass, 0, 1.65, -2.41, scale: vm.Vector3(1.6, 0.6, 0.02)))
      ..add(_part(a.bumper, a.trim, 0, 0.38, 2.5))
      ..add(_part(a.bumper, a.trim, 0, 0.38, -2.45))
      ..add(_part(a.lightBox, a.headlight, 0.65, 0.8, 2.505))
      ..add(_part(a.lightBox, a.headlight, -0.65, 0.8, 2.505))
      ..add(_part(a.plateGeo, a.plate, 0, 0.6, -2.415))
      ..add(_part(a.mirror, a.trim, 1.02, 1.3, 1.8))
      ..add(_part(a.mirror, a.trim, -1.02, 1.3, 1.8))
      ..add(tailLight(a.lightBox, 0.7, 0.9, -2.41))
      ..add(tailLight(a.lightBox, -0.7, 0.9, -2.41))
      ..add(indicator(0.9, 0.9, -2.41))
      ..add(indicator(-0.9, 0.9, -2.41))
      ..add(indicator(0.9, 0.8, 2.505))
      ..add(indicator(-0.9, 0.8, 2.505));
    if (stripe != null) {
      root.add(_part(a.unitBox, stripe, 0, 1.05, -0.25, scale: vm.Vector3(1.93, 0.25, 4.2)));
    }
    for (final (x, z) in [(0.85, 1.6), (-0.85, 1.6), (0.85, -1.5), (-0.85, -1.5)]) {
      addWheel(x, 0.36, z);
    }
  }
}

/// A motorbike with its rider. Nose along +Z, length 2.
class MotoModel extends Vehicle {
  /// [rider]: a person astride (from the people kit); without one, a simple
  /// block figure is drawn.
  MotoModel(super.a, PhysicallyBasedMaterial body, PhysicallyBasedMaterial shirt, {Node? rider}) {
    if (rider != null) {
      root.add(rider);
    } else {
      root
        ..add(_part(a.unitBox, shirt, 0, 1.2, -0.15, scale: vm.Vector3(0.42, 0.62, 0.28)))
        ..add(_part(a.crownGeo, a.trim, 0, 1.68, -0.1, scale: vm.Vector3.all(0.14)));
    }
    root
      ..add(_part(a.unitBox, body, 0, 0.62, 0.05, scale: vm.Vector3(0.32, 0.35, 1.1)))
      ..add(_part(a.unitBox, a.trim, 0, 0.82, -0.3, scale: vm.Vector3(0.3, 0.1, 0.7)))
      ..add(_part(a.unitBox, a.chrome, 0, 0.95, 0.62, scale: vm.Vector3(0.7, 0.04, 0.04)))
      ..add(_part(a.lightBox, a.headlight, 0, 0.85, 0.66, scale: vm.Vector3(0.4, 1, 1)))
      ..add(tailLight(a.lightBox, 0, 0.75, -0.68))
      ..add(indicator(0.2, 0.75, -0.66))
      ..add(indicator(-0.2, 0.75, -0.66));
    for (final z in [0.68, -0.62]) {
      final w = Node()..position = vm.Vector3(0, 0.32, z);
      w
        ..add(Node(mesh: Mesh(a.wheel, a.tire))..scale = vm.Vector3(0.9, 0.35, 0.9))
        ..add(Node(mesh: Mesh(a.hub, a.rim))..scale = vm.Vector3(0.9, 0.36, 0.9));
      w.rotation = _toSide;
      root.add(w);
      wheels.add(w);
    }
  }
}
