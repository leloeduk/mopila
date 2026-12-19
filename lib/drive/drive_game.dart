import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../app_state.dart';
import '../services/cloud.dart';
import '../game/builders.dart';
import '../services/competition.dart';
import '../services/sound/sound.dart';
import 'city_world.dart';
import 'glb_models.dart';
import 'ground.dart';
import 'people.dart';
import 'player_vehicle.dart';
import 'gpu_queue.dart';

enum DrivePhase { loading, briefing, driving, paused, result }

/// Cameras: behind the vehicle, from the driver's seat (cockpit, with the
/// dashboard and the steering wheel), over the bonnet, from above, and a
/// bird's-eye view of the city. Every one can be turned all around (360°)
/// by dragging on the screen.
enum CamMode { chase, cockpit, hood, top, aerial }

enum Severity {
  minor(1, L('Faute légère', 'Minor fault')),
  serious(3, L('Faute grave', 'Serious fault')),
  eliminatory(100, L('Faute éliminatoire', 'Disqualifying fault'));

  const Severity(this.points, this.label);
  final int points;
  final L label;
}

class Fault {
  Fault(this.label, this.severity, this.time);
  final L label;
  final Severity severity;
  final double time;
}

/// A circle obstacle the player collides with (cones, parked cars, ...).
class Obstacle {
  Obstacle(this.pos, this.radius, {this.onHit});
  vm.Vector2 pos;
  final double radius;
  void Function(double impact)? onHit;
}

/// What the player is told on screen right now.
class Guidance {
  const Guidance({
    required this.text,
    this.distance,
    this.turn = 0,
    this.street,
  });
  final String text;
  final double? distance;

  /// -1 left, 0 straight, 1 right, 2 roundabout, 3 destination, 4 reverse.
  final int turn;
  final String? street;
}

/// One mode of the drive scene (the yard or the city).
abstract class Course {
  Future<void> build(DriveGame g);
  void start(DriveGame g);
  void update(DriveGame g, double dt);

  /// Optional selections made for a specific road-trip leg.
  String? get vehicleKindOverride => null;
  String? get busAgency => null;

  /// Pushes the player out of static geometry. Returns impact speed if hit.
  double? collideStatic(DriveGame g) => null;

  /// Small round obstacles near [p] (poles, trees, lamps, billboard legs):
  /// centre and radius.
  Iterable<(vm.Vector2, double)> propsNear(vm.Vector2 p) => const [];

  /// The vehicle hit one of [propsNear] at [impact] m/s.
  void propHit(DriveGame g, double impact) {}
  Stage get stage;
  L get title;
  List<L> get briefing;
  Guidance? get guidance;

  /// Limit shown on the HUD (km/h), if any.
  int? get speedLimit;

  /// Seconds left before the time limit of what is being driven, or null
  /// when nothing is timed (the last 30 are counted down aloud).
  double? get timeLeft => null;

  /// Called when the drive ends; returns (passed, score 0..100).
  (bool, int) grade(DriveGame g);

  /// Whether a graded result counts for [stage] (the licence steps).
  bool get recordsStage => true;

  /// Special drives (the road trips) play the Mopila song instead of the
  /// usual driving music.
  bool get themeMusic => false;

  /// After grading: extra bookkeeping (missions, trips).
  void finished(DriveGame g) {}
  L get resultSummary;

  /// A new, unstarted copy of this course.
  Course fresh();
  void dispose() {}
}

class _SkyKey {
  const _SkyKey(
    this.zenith,
    this.horizon,
    this.elev,
    this.sun,
    this.light,
    this.fog,
    this.env,
    this.lamps,
  );
  final vm.Vector3 zenith, horizon, sun, fog;
  final double elev, light, env, lamps;
}

vm.Vector3 _v(double x, double y, double z) => vm.Vector3(x, y, z);

final _day = _SkyKey(
  _v(0.08, 0.26, 0.66),
  _v(0.62, 0.74, 0.9),
  52,
  _v(7, 6.3, 5.2),
  2.8,
  _v(0.66, 0.74, 0.86),
  0.75,
  0,
);
final _dusk = _SkyKey(
  _v(0.12, 0.2, 0.45),
  _v(1.0, 0.58, 0.32),
  9,
  _v(9, 4, 1.4),
  2.2,
  _v(0.8, 0.58, 0.45),
  0.55,
  0.5,
);
final _night = _SkyKey(
  _v(0.004, 0.008, 0.03),
  _v(0.03, 0.04, 0.08),
  -25,
  _v(0, 0, 0),
  0.3,
  _v(0.03, 0.035, 0.06),
  0.1,
  1,
);

/// Owns the 3D scene, the player's car and the camera. A [Course] adds the
/// world and the examiner.
class DriveGame extends ChangeNotifier {
  DriveGame(this.course, {this.timeOfDay = 0, this.practice = false});

  final Course course;

  /// Free drive: faults are shown but nothing is recorded.
  final bool practice;

  /// 0 day, 1 dusk, 2 night.
  final int timeOfDay;
  final Scene scene = Scene();
  final rng = math.Random();
  late final GameAssets assets;
  late final DriveMaterials mats;

  /// Rain, 0 (dry) to 1 (tropical downpour, the Mayombe): grey sky, mist
  /// close in, wet shiny road, falling streaks. Set before [begin].
  double get rain => _rainLevel;
  double _rainLevel = 0;
  Node? _rain;
  set rain(double v) {
    _rainLevel = v.clamp(0.0, 1.0);
    mats.asphalt.roughnessFactor = _rainLevel > 0 ? 0.35 : 0.9;
    if (_rainLevel > 0 && _rain == null) {
      _rain = _buildRain();
      scene.add(_rain!);
    }
    _rain?.visible = _rainLevel > 0;
    _applySky();
  }

  /// Two stacked 30 m layers of streaks: moving the parent down and
  /// wrapping every 30 m makes the rain fall without touching instances.
  Node _buildRain() {
    final lite = !app.highQuality || GameAssets.mobile;
    final drop = PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(0.75, 0.8, 0.88, 0.35)
      ..alphaMode = AlphaMode.blend
      ..emissiveFactor = vm.Vector4(0.25, 0.27, 0.3, 1)
      ..roughnessFactor = 0.2;
    final geo = CuboidGeometry(vm.Vector3(0.018, 0.85, 0.018));
    final rng = math.Random(11);
    final root = Node(name: 'pluie');
    for (final base in [0.0, 30.0]) {
      final im = InstancedMesh(geometry: geo, material: drop);
      for (var i = 0; i < (lite ? 350 : 800); i++) {
        im.addInstance(vm.Matrix4.compose(
          vm.Vector3((rng.nextDouble() - 0.5) * 70, base + rng.nextDouble() * 30, (rng.nextDouble() - 0.5) * 70),
          vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), 0.08),
          vm.Vector3.all(1),
        ));
      }
      root.add(Node()..addComponent(InstancedMeshComponent(im)));
    }
    return root;
  }

  void _rainFollow() {
    final r = _rain;
    if (r == null || _rainLevel <= 0) return;
    final fall = (time * 16) % 30;
    r.position = vm.Vector3(pos.x, Ground.atV(pos) - 8 - fall, pos.y);
  }
  late final SignTextures signs;
  late final CarModel car;
  late final Node _camera;
  late final PerspectiveProjection _projection;
  late final DirectionalLight _sun;
  late final GradientSkySource _sky;
  final List<SpotLight> _headlights = [];

  /// Time of day in hours (0-24). The day goes by while driving: one game
  /// minute per real second, so a whole day lasts 24 minutes.
  late double clock = switch (timeOfDay) {
    1 => 17.6,
    2 => 20.5,
    _ => 8.5,
  };
  static const minutesPerSecond = 1.0;
  double _skyTimer = 0;

  /// 0 in daylight, 1 at night (street lamps and headlights on).
  double nightLevel = 0;
  bool get isNight => nightLevel > 0.5;
  String get clockText {
    final m = (clock * 60).floor() % (24 * 60);
    return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  }

  DrivePhase phase = DrivePhase.loading;
  CamMode cam = CamMode.chase;
  double time = 0;

  // ---- Player car state (x east, z north; heading 0 = north, + = right).
  vm.Vector2 pos = vm.Vector2.zero();
  double heading = 0;
  double speed = 0; // m/s, negative in reverse
  double steer = 0; // wheel angle, rad
  bool reverse = false;
  int indicator = 0; // -1 left, 0 off, 1 right
  bool hazards = false;
  double _indicatorTurn = 0;

  /// The seat belt: unbuckled when the drive starts; moving off without it
  /// sounds the alert (and costs a minor fault once in a graded drive).
  bool belted = false;
  double _beltAlertAt = -99;
  bool _beltFault = false;

  /// The last 30 seconds of a timed drive, shown big on the HUD (null
  /// otherwise).
  int? countdown;

  /// What the player drives (garage): size, engine, camera.
  late final PlayerVehicle vehicle = PlayerVehicle.all.firstWhere(
    (v) => v.kind.name == course.vehicleKindOverride,
    orElse: () => PlayerVehicle.current,
  );
  double get wheelBase => vehicle.wheelBase;
  double get halfLength => vehicle.halfLength;
  double get halfWidth => vehicle.halfWidth;

  // ---- Input.
  bool left = false, right = false, gas = false, brake = false;

  /// Steering from the phone's tilt, -1 (full left) to 1 (full right), or
  /// null when steering with the buttons / keys. The buttons win when held.
  double? tilt;

  // ---- Exam.
  final List<Fault> faults = [];

  /// The client billboard the car is passing (the HUD offers to contact the
  /// advertiser), or null.
  ({String title, String contact, bool invite})? nearAd;
  String? toast;
  Color toastColor = const Color(0xFFFFFFFF);
  double _toastTime = 0;
  bool passed = false;
  int score = 0;
  int get penalty => faults.fold(0, (a, f) => a + f.severity.points);
  bool get eliminated => faults.any((f) => f.severity == Severity.eliminatory);
  final List<Obstacle> obstacles = [];
  double _hudTimer = 0;
  double _camHeading = 0;
  vm.Vector3? _camEye;

  /// Look-around offsets set by dragging (radians): yaw turns all the way
  /// round the vehicle, pitch looks up and down.
  double lookYaw = 0, lookPitch = 0;
  bool _dragging = false;
  double _sinceDrag = 99;

  /// The people at the wheel (hidden in the cockpit view, where the camera
  /// takes the driver's place) and the cockpit-only parts.
  final List<Node> _drivers = [];
  final Pedaler _pedal = Pedaler();
  Node? _cockpit;

  /// The GLB shell of the player's vehicle (coach, lorry...). Closed models:
  /// the driver's-seat camera sits inside them, so they are hidden there.
  Node? _shell;

  /// Turns the camera by a drag of ([dx], [dy]) logical pixels.
  void look(double dx, double dy) {
    _dragging = true;
    _sinceDrag = 0;
    lookYaw = (lookYaw + dx * 0.008) % (2 * math.pi);
    if (lookYaw > math.pi) lookYaw -= 2 * math.pi;
    lookPitch = (lookPitch - dy * 0.006).clamp(-0.6, 0.7);
  }

  void lookEnd() => _dragging = false;

  /// Puts the camera back behind / in front of the driver.
  void recenter() {
    lookYaw = 0;
    lookPitch = 0;
    notifyListeners();
  }

  bool get lookingAround => lookYaw.abs() > 0.05 || lookPitch.abs() > 0.05;

  /// Free camera: it stays where the player turned it (no swing back
  /// behind the vehicle). On by default; set in the camera menu.
  bool get freeLook => !AppState.instance.flag('cam_follow');
  set freeLook(bool v) {
    AppState.instance.setFlag('cam_follow', !v);
    notifyListeners();
  }

  /// Chase camera distance: pinch or mouse wheel (0.55 = close, 2.2 = far).
  double camZoom = 1;
  void zoom(double factor) {
    camZoom = (camZoom / factor).clamp(0.55, 2.2);
  }

  /// Shows [c] (from the camera menu).
  void setCamera(CamMode c) {
    cam = c;
    _applyCamVisibility();
    notifyListeners();
  }

  void _applyCamVisibility() {
    final inside = cam == CamMode.cockpit;
    for (final d in _drivers) {
      d.visible = !inside;
    }
    _cockpit?.visible = inside;
    _shell?.visible = !inside;
  }

  double _bodyPitch = 0, _bodyRoll = 0, _wheelSpin = 0, _prevSpeed = 0;

  /// Why the drive was stopped early (3 serious faults, 5 minor faults,
  /// 3 detours), or null.
  String? stopReason;
  double _stopTimer = -1;

  /// Limits before the drive is stopped.
  static const maxSerious = 3, maxMinor = 5;

  int _count(Severity s) => faults.where((f) => f.severity == s).length;

  /// Stops the drive after a short pause so the player can read [reason]
  /// (free driving included).
  void stopDrive(String reason) {
    if (stopReason != null || phase != DrivePhase.driving) return;
    stopReason = reason;
    _show(reason, const Color(0xFFFF1744), 4);
    sound
      ..play(Sfx.eliminated, gap: 0)
      ..speak(reason);
    _stopTimer = 2.8;
  }

  /// Points earned in the weekly competition by this drive (null: not counted).
  int? competitionPoints;

  // ---- Sound.
  Sound get sound => Sound.instance;
  bool _blinkWas = false, _over = false;
  double _overCool = 0, _gpsTimer = 0;
  String? _gpsKey;

  vm.Vector2 get forward => vm.Vector2(math.sin(heading), math.cos(heading));
  vm.Vector2 get rightDir => vm.Vector2(math.cos(heading), -math.sin(heading));
  double get kmh => speed.abs() * 3.6;
  AppState get app => AppState.instance;

  Future<void> load() async {
    await GpuQueue.run(Scene.initializeStaticResources, urgent: true);
    assets = GameAssets();
    mats = DriveMaterials();
    await mats.loadTextures();
    await GlbModels.load(); // optional realistic taxis, minibus and CFCO station
    signs = SignTextures();
    _projection = PerspectiveProjection(
      fovRadiansY: 60 * vm.degrees2Radians,
      far: 900,
    );
    _environment();
    final paint = PlayerVehicle.currentColor;
    final people = PeopleKit();
    if (vehicle.kind == PlayerVehicleKind.car) {
      final body = GameAssets.carPaint(vm.Vector3(paint.r, paint.g, paint.b));
      final model = GlbModels.schoolCar;
      Node? shell;
      if (model != null) {
        // White parts take the chosen paint, the glass becomes see-through
        // (the learner and the instructor are visible inside).
        shell = GlbModels.front(model.clone());
        void paintAll(Node n) {
          for (final p in n.mesh?.primitives ?? const <MeshPrimitive>[]) {
            final m = p.material;
            if (m is! PhysicallyBasedMaterial) continue;
            final c = m.baseColorFactor;
            if (c.x > 0.95 && c.y > 0.95 && c.z > 0.95) {
              p.material = body;
            } else if (m.roughnessFactor < 0.08) {
              p.material = assets.glass;
            }
          }
          for (final k in n.children) {
            paintAll(k);
          }
        }

        paintAll(shell);
      }
      car = CarModel(assets, body, roofSign: await _schoolSign(), shell: shell);
      // The learner at the wheel and the instructor beside them.
      final learner = people.driver(-0.36, 0.72, 0.1);
      _drivers.add(learner);
      car.bodyNode
        ..add(learner)
        ..add(people.driver(0.36, 0.72, 0.1));
    } else {
      // Moto, bicycle, bus or lorry: the city model on the same rig (the
      // primitive car is kept for its lights and hidden).
      car = CarModel(assets, GameAssets.carPaint(vm.Vector3(0.5, 0.5, 0.5)));
      for (final c in car.bodyNode.children) {
        c.visible = false;
      }
      for (final w in car.wheels) {
        w.visible = false;
      }
      final model = switch (vehicle.kind) {
        PlayerVehicleKind.moto => GlbModels.moto,
        PlayerVehicleKind.bike => GlbModels.bikeFrame ?? GlbModels.bike,
        PlayerVehicleKind.bus => switch (course.busAgency) {
          'ocean' => GlbModels.oceanBus ?? GlbModels.bus,
          _ => GlbModels.nzokoBus ?? GlbModels.bus,
        },
        _ => GlbModels.truck,
      };
      if (model != null) {
        final shell = GlbModels.front(model.clone());
        _shell = shell;
        car.bodyNode.add(shell);
      }
      if (model == null) {
        // Model missing: keep the simple car body visible rather than
        // driving an invisible vehicle.
        for (final c in car.bodyNode.children) {
          c.visible = true;
        }
        for (final w in car.wheels) {
          w.visible = true;
        }
      }
      if (vehicle.kind == PlayerVehicleKind.bike &&
          model != null &&
          GlbModels.bikeFrame != null) {
        // The learner on the saddle, pedalling with the speed.
        final c = people.cyclist(0.95, -0.2, _pedal);
        _drivers.add(c);
        car.bodyNode.add(c);
      }
      if (vehicle.kind == PlayerVehicleKind.bus ||
          vehicle.kind == PlayerVehicleKind.truck) {
        final (x, y, z) = vehicle.seat;
        final d = people.driver(x, y, z);
        _drivers.add(d);
        car.bodyNode.add(d);
      }
    }
    _cockpit = _buildCockpit();
    car.bodyNode.add(_cockpit!);
    _applyCamVisibility();
    scene.add(car.root);
    for (final x in [0.6, -0.6]) {
      final spot = SpotLight(
        color: vm.Vector3(1, 0.95, 0.85),
        intensity: 0,
        range: 70,
        direction: vm.Vector3(0, -0.1, 1),
        innerConeAngle: 0.25,
        outerConeAngle: 0.6,
      );
      _headlights.add(spot);
      car.root.add(
        Node()
          ..position = vm.Vector3(
            x * math.min(1.0, vehicle.halfWidth),
            0.7,
            vehicle.halfLength,
          )
          ..addComponent(SpotLightComponent(spot)),
      );
    }
    _camera = Node(name: 'camera')
      ..addComponent(
        CameraComponent(projection: _projection, activateOnMount: true),
      );
    scene.add(_camera);
    await course.build(this);
    _applySky();
    course.start(this);
    _updateCamera(1, snap: true);
    _pose(0);
    phase = DrivePhase.briefing;
    notifyListeners();
  }

  /// The white "AUTO-ÉCOLE" roof box of the learner car.
  Future<Node> _schoolSign() async {
    const w = 256, h = 64;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawRect(
      const Rect.fromLTWH(0, 0, 256, 64),
      Paint()..color = const Color(0xFF1155B5),
    );
    c.drawRect(
      const Rect.fromLTWH(4, 4, 248, 56),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    final tp = TextPainter(
      text: const TextSpan(
        text: 'AUTO-ÉCOLE',
        style: TextStyle(
          color: Color(0xFF1155B5),
          fontSize: 38,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset((w - tp.width) / 2, (h - tp.height) / 2));
    final pic = rec.endRecording();
    final data = await GpuQueue.run(() async {
      final img = await pic.toImage(w, h);
      final d = await img.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      img.dispose();
      return d;
    });
    pic.dispose();
    final tex = Texture2D.fromPixels(Uint8List.view(data!.buffer), w, h);
    final face = PhysicallyBasedMaterial()
      ..baseColorTexture = tex
      ..emissiveTexture = tex
      ..emissiveFactor = vm.Vector4(0.25, 0.25, 0.25, 1)
      ..roughnessFactor = 0.5;
    final white = pbr(0.95, 0.95, 0.95, rough: 0.5);
    // Two sloped faces (front and back) on a small white box.
    final quad = _quad(1.0, 0.25);
    return Node(name: 'school-sign')
      ..add(
        Node(mesh: Mesh(CuboidGeometry(vm.Vector3(1.0, 0.26, 0.36)), white))
          ..position = vm.Vector3(0, 0.13, 0),
      )
      ..add(Node(mesh: Mesh(quad, face))..position = vm.Vector3(0, 0.13, 0.185))
      ..add(
        Node(mesh: Mesh(quad, face))
          ..position = vm.Vector3(0, 0.13, -0.185)
          ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), math.pi),
      );
  }

  /// Quad facing +Z of [w]×[h], readable from the +Z side.
  static Geometry _quad(double w, double h) {
    final g = GeometryBuilder()
      ..normal(vm.Vector3(0, 0, 1))
      ..texCoord(vm.Vector2(1, 1))
      ..addVertex(vm.Vector3(-w / 2, -h / 2, 0))
      ..texCoord(vm.Vector2(0, 1))
      ..addVertex(vm.Vector3(w / 2, -h / 2, 0))
      ..texCoord(vm.Vector2(0, 0))
      ..addVertex(vm.Vector3(w / 2, h / 2, 0))
      ..texCoord(vm.Vector2(1, 0))
      ..addVertex(vm.Vector3(-w / 2, h / 2, 0))
      ..addTriangle(0, 1, 2)
      ..addTriangle(0, 2, 3);
    return g.build();
  }

  void _environment() {
    _sky = GradientSkySource();
    _sun = DirectionalLight(
      castsShadow: app.highQuality,
      cacheStaticShadows: false,
      shadowMaxDistance: 70,
      shadowCascadeCount: 2,
      shadowSoftness: 0.05,
    );
    scene.directionalLight = _sun;
    applyQuality();
  }

  void applyQuality() {
    final hq = app.highQuality;
    // Phones in fast mode skip the half-float bloom chain and the vignette.
    final lite = GameAssets.mobile && !hq;
    scene.environmentSettings = EnvironmentSettings(
      toneMapping: ToneMappingMode.aces,
      exposure: 1.0,
      colorGradingEnabled: true,
      saturation: 1.05,
      contrast: 1.05,
      bloomEnabled: !lite,
      bloomThreshold: 1.0,
      bloomIntensity: 0.2,
      bloomScatter: 0.7,
      ambientOcclusionEnabled: hq,
      ambientOcclusionMethod: AmbientOcclusionMethod.groundTruth,
      ambientOcclusionHalfResolution: true,
      screenSpaceReflectionsEnabled: false,
      vignetteEnabled: !lite,
      vignetteIntensity: 0.25,
      fogEnabled: true,
      fogMode: FogMode.linear,
      fogStart: 180,
      fogEnd: lite ? 420 : 650,
      fogMaxOpacity: 0.8,
    );
    scene.skybox = Skybox(_sky);
    _sun.castsShadow = hq;
    // Phones: render fewer pixels (a phone screen has 2.5-3.5 physical
    // pixels per logical one) and let the engine lower the resolution
    // further when frames run long.
    if (GameAssets.mobile) {
      final dpr = ui.PlatformDispatcher.instance.views.first.devicePixelRatio;
      scene.renderScale = math.min(1.0, (hq ? 2.0 : 1.35) / math.max(1.0, dpr));
      scene.renderQuality
        ..adaptive = true
        ..targetFrameRate = hq ? 50 : 55
        ..minRenderScale = 0.5;
      if (!hq) scene.antiAliasingMode = AntiAliasingMode.fxaa;
      _projection.far = hq ? 900 : 440;
    }
  }

  /// Blends two sky keys.
  static _SkyKey _mix(_SkyKey a, _SkyKey b, double t) {
    double l(double x, double y) => x + (y - x) * t;
    return _SkyKey(
      a.zenith + (b.zenith - a.zenith) * t,
      a.horizon + (b.horizon - a.horizon) * t,
      l(a.elev, b.elev),
      a.sun + (b.sun - a.sun) * t,
      l(a.light, b.light),
      a.fog + (b.fog - a.fog) * t,
      l(a.env, b.env),
      l(a.lamps, b.lamps),
    );
  }

  /// Sky of the current [clock]: Pointe-Noire is near the equator, the sun
  /// rises about 6:00 and sets about 18:00, with a short dusk.
  _SkyKey get _skyNow {
    final sun = math.sin((clock - 6) / 12 * math.pi) * 75; // degrees
    if (sun >= 22) return _day;
    if (sun >= 4) return _mix(_dusk, _day, (sun - 4) / 18);
    if (sun >= -10) return _mix(_night, _dusk, (sun + 10) / 14);
    return _night;
  }

  void _applySky() {
    final k = _skyNow;
    nightLevel = k.lamps;
    final lamp = GlbModels.lampGlow;
    if (lamp != null) {
      final e = 0.3 + k.lamps * 9;
      lamp.emissiveFactor = vm.Vector4(e, e * 0.85, e * 0.6, 1);
    }
    final elev = k.elev * vm.degrees2Radians;
    const az = 2.2;
    vm.Vector3 dirAt(double e) => vm.Vector3(
      math.cos(e) * math.sin(az),
      math.sin(e),
      math.cos(e) * math.cos(az),
    );
    _sky
      ..zenithColor = k.zenith
      ..horizonColor = k.horizon
      ..groundColor = k.fog * 0.5
      ..sunDirection = dirAt(elev)
      ..sunColor = k.sun;
    final dir = elev > 0
        ? dirAt(math.max(elev, 14 * vm.degrees2Radians))
        : (vm.Vector3(0.4, 0.7, -0.6)..normalize());
    _sun
      ..direction = -dir
      ..intensity = k.light
      ..color = k.lamps > 0.7
          ? vm.Vector3(0.55, 0.65, 1)
          : vm.Vector3(1, 0.95, 0.86);
    scene.environmentIntensity = k.env;
    scene.fog.color = k.fog;
    final r = _rainLevel;
    if (r > 0) {
      // Low grey clouds, mist and dim light.
      final grey = vm.Vector3(0.5, 0.54, 0.56) * (0.35 + 0.65 * k.env.clamp(0.0, 1.0));
      _sky
        ..zenithColor = k.zenith + (grey * 0.8 - k.zenith) * (0.85 * r)
        ..horizonColor = k.horizon + (grey - k.horizon) * (0.85 * r)
        ..sunColor = k.sun * (1 - 0.7 * r);
      _sun.intensity = k.light * (1 - 0.5 * r);
      scene.fog.color = k.fog + (grey - k.fog) * r;
      scene.fog.start = 180 - 150 * r;
      scene.fog.end = 650 - 380 * r;
      scene.fog.maxOpacity = 0.8 + 0.15 * r;
    } else {
      scene.fog.start = 180;
      scene.fog.end = GameAssets.mobile && !app.highQuality ? 480 : 650;
      scene.fog.maxOpacity = 0.8;
    }
    scene.exposure = k.env < 0.6 ? 1.0 + (1 - k.env) * 0.7 : 0.95;
    final head = 2 + k.lamps * 10;
    assets.headlight.emissiveFactor = vm.Vector4(head, head, head * 0.9, 1);
    for (final h in _headlights) {
      h.intensity = k.lamps * 220;
    }
  }

  // ------------------------------------------------------------ controls

  void begin() {
    sound.unlock();
    phase = DrivePhase.driving;
    sound
      ..drive(theme: course.themeMusic)
      ..clip(SoundClip.engineStart);
    notifyListeners();
  }

  void togglePause() {
    if (phase == DrivePhase.driving) {
      phase = DrivePhase.paused;
    } else if (phase == DrivePhase.paused) {
      phase = DrivePhase.driving;
    }
    if (phase == DrivePhase.paused) {
      sound.stopEngine();
      if (countdown != null) {
        _countdownCut = true;
        sound.countdown(false);
      }
    }
    notifyListeners();
  }

  void toggleCamera() =>
      setCamera(CamMode.values[(cam.index + 1) % CamMode.values.length]);

  void setIndicator(int dir) {
    indicator = indicator == dir ? 0 : dir;
    _indicatorTurn = 0;
    notifyListeners();
  }

  void toggleHazards() {
    hazards = !hazards;
    notifyListeners();
  }

  /// Buckles (or unbuckles) the seat belt.
  void toggleBelt() {
    sound.unlock();
    belted = !belted;
    sound.play(Sfx.click);
    if (belted) {
      _show(app.tr('Ceinture bouclée', 'Seat belt fastened'), const Color(0xFF69F0AE), 1.6);
    }
    notifyListeners();
  }

  void _beltCheck() {
    if (belted || speed.abs() < 1.5) return;
    if (time - _beltAlertAt < 5) return;
    _beltAlertAt = time;
    sound.clip(SoundClip.seatbeltAlert);
    _show(
      app.tr('Attache ta ceinture ! (bouton ceinture ou G)', 'Fasten your seat belt! (belt button or G)'),
      const Color(0xFFFFC107),
      2.6,
    );
    if (!practice && !_beltFault) {
      _beltFault = true;
      addFault(const L('Départ sans ceinture', 'Moved off without a seat belt'), Severity.minor);
    }
  }

  /// Starts, follows and stops the spoken countdown of the last 30 s.
  void _countdownCheck() {
    final left = phase == DrivePhase.driving ? course.timeLeft : null;
    final show = left != null && left <= 30 && left > -0.5;
    final n = show ? left.ceil().clamp(0, 30) : null;
    if (n != countdown) {
      countdown = n;
      notifyListeners();
    }
    // A pause cuts the recording: it would no longer match the clock, so
    // the rest of that countdown is only shown.
    if (!show) _countdownCut = false;
    sound.countdown(show && !_countdownCut);
  }

  bool _countdownCut = false;

  void toggleReverse() {
    if (speed.abs() > 0.6) {
      say(
        app.tr(
          'Arrête-toi avant de changer de sens de marche',
          'Stop before changing gear',
        ),
      );
      return;
    }
    reverse = !reverse;
    notifyListeners();
  }

  /// Places the car (used by courses).
  void placeCar(vm.Vector2 p, double h) {
    pos = p.clone();
    heading = h;
    speed = 0;
    steer = 0;
    reverse = false;
    indicator = 0;
    _camHeading = h;
    _camEye = null;
  }

  /// Shows [text] on screen with a chime ([sfx]) and reads it aloud when
  /// the voice is on.
  void say(
    String text, {
    Color color = const Color(0xFFFFFFFF),
    double time = 2.6,
    Sfx? sfx,
  }) {
    _show(text, color, time);
    sound.play(
      sfx ?? (color == const Color(0xFF69F0AE) ? Sfx.success : Sfx.info),
    );
    sound.speak(text);
  }

  void _show(String text, Color color, double time) {
    toast = text;
    toastColor = color;
    _toastTime = time;
    notifyListeners();
  }

  /// Called when the player sounds the horn (the traffic reacts).
  VoidCallback? onHorn;

  /// Sounds the horn.
  void horn() {
    sound.unlock();
    sound.play(Sfx.horn, gap: 0.35);
    onHorn?.call();
  }

  void addFault(L label, Severity s) {
    faults.add(Fault(label, s, time));
    final color = switch (s) {
      Severity.minor => const Color(0xFFFFC107),
      Severity.serious => const Color(0xFFFF7043),
      Severity.eliminatory => const Color(0xFFFF1744),
    };
    // Warnings before the limit, then the drive stops.
    final n = _count(s);
    String? warn;
    String? stop;
    if (s == Severity.serious) {
      if (n >= maxSerious) {
        stop = app.tr(
          '3 fautes graves : la conduite est arrêtée.',
          '3 serious faults: the drive is stopped.',
        );
      } else if (n == maxSerious - 1) {
        warn = app.tr(
          'Dernier avertissement : faute grave $n/$maxSerious.',
          'Last warning: serious fault $n/$maxSerious.',
        );
      } else {
        warn = app.tr(
          'Avertissement : faute grave $n/$maxSerious. À $maxSerious, la conduite s\'arrête.',
          'Warning: serious fault $n/$maxSerious. At $maxSerious, the drive stops.',
        );
      }
    } else if (s == Severity.minor) {
      if (n >= maxMinor) {
        stop = app.tr(
          '5 fautes légères : la conduite est arrêtée.',
          '5 minor faults: the drive is stopped.',
        );
      } else if (n >= maxMinor - 2) {
        warn = app.tr(
          'Attention : faute légère $n/$maxMinor.',
          'Careful: minor fault $n/$maxMinor.',
        );
      }
    }
    _show(
      '${app.t(s.label)} : ${app.t(label)}${warn == null ? '' : '\n$warn'}',
      color,
      warn == null ? 3.2 : 4.2,
    );
    sound.play(switch (s) {
      Severity.minor => Sfx.faultMinor,
      Severity.serious => Sfx.faultSerious,
      Severity.eliminatory => Sfx.eliminated,
    }, gap: 0.5);
    sound.speak(warn == null ? app.t(label) : '${app.t(label)}. $warn');
    if (stop != null) stopDrive(stop);
  }

  /// Ends the drive and grades it.
  void finish() {
    if (phase == DrivePhase.result) return;
    var (ok, sc) = course.grade(this);
    if (stopReason != null) ok = false;
    passed = ok;
    score = sc;
    phase = DrivePhase.result;
    if (!practice && course.recordsStage) {
      app.record(
        course.stage,
        success: ok,
        score: sc,
        perfect: ok && faults.isEmpty && course.stage == Stage.city,
      );
    }
    course.finished(this);
    if (!practice)
      competitionPoints = Competition.instance.report(score: sc, passed: ok);
    countdown = null;
    // The result reaches the cloud now, not after the next 30 s window.
    Future<void>.delayed(const Duration(milliseconds: 300), CloudSync.instance.flush);
    sound
      ..stopEngine()
      ..pursuit(false)
      ..countdown(false);
    // A success: the completion jingle, then the victory music once.
    ok ? sound.victory() : sound.play(Sfx.fail);
    sound.speak(
        ok
            ? app.tr("Bravo, c'est réussi !", 'Well done, you passed!')
            : app.tr(
                "Dommage, ce n'est pas réussi.",
                'Sorry, not passed this time.',
              ),
      );
    notifyListeners();
  }

  // ------------------------------------------------------------ tick

  void tick(double dt) {
    if (phase == DrivePhase.loading) return;
    dt = dt.clamp(0.0, 1 / 20);
    if (phase == DrivePhase.paused) return;
    time += dt;
    clock = (clock + dt * minutesPerSecond / 60) % 24;
    _skyTimer += dt;
    if (_skyTimer > 0.5) {
      _skyTimer = 0;
      _applySky();
    }
    sound.tick(dt);
    if (_stopTimer >= 0 && phase == DrivePhase.driving) {
      _stopTimer -= dt;
      if (_stopTimer < 0) {
        finish();
        return;
      }
    }
    if (phase == DrivePhase.driving) {
      _roadSounds(dt);
      _physics(dt);
      course.update(this, dt);
      _beltCheck();
      _countdownCheck();
      final before = pos.clone();
      final hit = course.collideStatic(this);
      if (hit != null) _bump(pos - before);
      _collideObstacles();
      _collideProps();
    } else {
      speed *= math.max(0, 1 - dt * 3);
      course.update(this, phase == DrivePhase.result ? dt : 0);
    }
    if (_toastTime > 0) {
      _toastTime -= dt;
      if (_toastTime <= 0) {
        toast = null;
        notifyListeners();
      }
    }
    _pose(dt);
    _updateCamera(dt);
    _hudTimer += dt;
    if (_hudTimer > 1 / 12) {
      _hudTimer = 0;
      notifyListeners();
    }
  }

  /// Engine hum, speed-limit warning and spoken GPS directions.
  void _roadSounds(double dt) {
    sound.engine(kmh, gas: gas);
    _overCool = math.max(0, _overCool - dt);
    final limit = course.speedLimit;
    if (limit != null) {
      if (kmh > limit + 4 && !_over) {
        _over = true;
        if (_overCool <= 0) {
          _overCool = 8;
          sound
            ..play(Sfx.overLimit)
            ..speak(
              app.tr(
                'Attention : vitesse limitée à $limit.',
                'Caution: speed limit $limit.',
              ),
            );
        }
      } else if (kmh < limit) {
        _over = false;
      }
    }
    _gpsTimer += dt;
    if (_gpsTimer > 0.3) {
      _gpsTimer = 0;
      final gd = course.guidance;
      final d = gd?.distance;
      if (gd != null &&
          d != null &&
          (gd.turn == 1 || gd.turn == -1 || gd.turn == 2)) {
        final key = '${gd.text}|${gd.street}';
        if (d < 70 && key != _gpsKey) {
          _gpsKey = key;
          final m = math.max(10, (d / 10).round() * 10);
          final street = gd.street == null || gd.street!.isEmpty
              ? ''
              : ', ${gd.street}';
          sound.speak(
            '${app.tr('Dans $m mètres', 'In $m metres')}, ${gd.text}$street',
            gps: true,
          );
        }
      }
    }
  }

  void _physics(double dt) {
    final prevHeading = heading;
    // Engine: gentle automatic car. Reverse is slow.
    var a = 0.0;
    final v = speed;
    if (gas) {
      if (!reverse) {
        a += v < 0
            ? 6
            : vehicle.accel * (1 - v / vehicle.topSpeed).clamp(0.0, 1.0) + 0.3;
      } else {
        a -= v > 0 ? 6 : (v > -4.2 ? 1.6 : 0);
      }
    }
    if (brake) a -= v.sign * math.min(8.5, v.abs() / math.max(dt, 1e-4));
    // Rolling resistance and drag, always against motion.
    if (v != 0 && !brake) {
      final res = 0.25 + 0.00045 * v * v + (gas ? 0 : 0.35);
      a -= v.sign * math.min(res, v.abs() / math.max(dt, 1e-4));
    }
    // Gravity on a slope: slows down uphill, speeds up downhill (brake!).
    // Parked (no gas, stopped) the brake holds the vehicle.
    if (!Ground.flat && (gas || speed.abs() > 0.3)) {
      final g = Ground.grade(pos, forward, math.max(1.0, halfLength * 0.8));
      var pull = 9.81 * g * 0.75;
      // Uphill with the pedal down the gearbox drops to a low gear: coaches
      // and lorries keep climbing, slowly, instead of stalling.
      if (gas && !reverse && g > 0) {
        final heavy = vehicle.kind == PlayerVehicleKind.bus || vehicle.kind == PlayerVehicleKind.truck;
        pull *= heavy ? 0.5 : 0.7;
      }
      a -= pull;
    }
    speed += a * dt;
    if (!gas && speed.abs() < 0.05) speed = 0;

    // Steering: wheel angle limited more at speed.
    final keys = (right ? 1.0 : 0.0) - (left ? 1.0 : 0.0);
    final input = keys != 0 ? keys : (tilt ?? 0.0);
    final maxSteer = 0.58 / (1 + speed.abs() * speed.abs() * 0.004);
    final target = input * maxSteer;
    final rate = input.abs() < 0.02 ? 2.6 : (tilt != null && keys == 0 ? 2.2 : 1.6);
    steer += (target - steer).clamp(-rate * dt, rate * dt);
    heading += speed / wheelBase * math.tan(steer) * dt;
    pos += forward * (speed * dt);

    // Indicators cancel themselves after the turn, like a real car.
    if (indicator != 0) {
      _indicatorTurn += (heading - prevHeading) * indicator;
      if (_indicatorTurn > 0.9 && steer.abs() < 0.06) {
        indicator = 0;
        _indicatorTurn = 0;
      }
    }
  }

  /// The car was pushed out of a wall or obstacle by [push]. Only the part of
  /// the motion going into the wall is lost: the car slides along it and
  /// never starts rolling the other way (it used to bounce back at 15 % of
  /// its speed, so grazing a building sent it backwards).
  void _bump(vm.Vector2 push) {
    if (push.length2 < 1e-10) return;
    final n = push.normalized(); // from the wall towards the car
    final fn = forward.dot(n);
    final into = -fn * speed; // m/s towards the wall
    if (into <= 0) return; // already moving away
    if (into > 4) {
      sound.play(Sfx.crash, gap: 0.6);
    } else if (into > 0.8) {
      sound.play(Sfx.bump, gap: 0.4);
    }
    // Velocity minus its normal part, projected back on the car's axis:
    // speed·(1 − fn²), same sign, zero in a head-on hit.
    speed *= 1 - fn * fn;
  }

  /// Crash sound for a hit handled by a course (another road user...).
  void crashSound(double impact) =>
      sound.play(impact > 4 ? Sfx.crash : Sfx.bump, gap: 0.6);

  /// Circle positions approximating the car body.
  List<vm.Vector2> get bodyCircles {
    final f = forward;
    return [for (final d in vehicle.circles) pos + f * d];
  }

  double get bodyRadius => vehicle.radius;

  void _collideObstacles() {
    for (final o in obstacles) {
      for (final c in bodyCircles) {
        final d = c - o.pos;
        final dist = d.length;
        final min = bodyRadius + o.radius;
        if (dist < min && dist > 1e-6) {
          final impact = speed.abs();
          final push = d / dist * (min - dist);
          if (o.onHit != null) {
            if (impact > 0.8) sound.play(Sfx.bump, volume: 0.6, gap: 0.5);
            o.onHit!(impact);
          } else {
            pos += push;
            _bump(push);
          }
          break;
        }
      }
    }
  }

  double _propCool = 0;

  /// Poles, trees, lamps: solid, the vehicle stops against them.
  void _collideProps() {
    _propCool = math.max(0, _propCool - 1 / 60);
    final circles = bodyCircles;
    for (final (c0, r0) in course.propsNear(pos)) {
      for (final c in circles) {
        final d = c - c0;
        final dist = d.length;
        final min = bodyRadius + r0;
        if (dist >= min) continue;
        final push = dist > 1e-6 ? d / dist * (min - dist) : forward * -(min);
        final impact = speed.abs();
        pos += push;
        _bump(push);
        if (impact > 2 && _propCool <= 0) {
          _propCool = 3;
          course.propHit(this, impact);
        }
        break;
      }
    }
  }

  // ------------------------------------------------------------ visuals

  void _pose(double dt) {
    _wheelSpin += speed * dt / 0.36;
    car.setWheelSpin(_wheelSpin);
    _rainFollow();
    final accel = dt > 0 ? (speed - _prevSpeed) / dt : 0.0;
    _prevSpeed = speed;
    final lat = speed * speed / wheelBase * math.tan(steer);
    _bodyPitch +=
        ((-accel * 0.006).clamp(-0.04, 0.05) - _bodyPitch) *
        math.min(1, dt * 6);
    final twoWheels = vehicle.kind == PlayerVehicleKind.moto || vehicle.kind == PlayerVehicleKind.bike;
    // A car's body rolls out of the bend; a moto or a bicycle leans into it.
    final rollTarget = twoWheels ? -math.atan(lat / 9.81).clamp(-0.45, 0.45) : (lat * 0.006).clamp(-0.05, 0.05);
    _bodyRoll += (rollTarget - _bodyRoll) * math.min(1, dt * 6);
    // On the ground, tilted with the slope of the road.
    Ground.pose(car.root, pos, heading, reach: math.max(1.0, halfLength * 0.8));
    car.bodyNode.rotation =
        vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), _bodyPitch) *
        vm.Quaternion.axisAngle(vm.Vector3(0, 0, 1), _bodyRoll);
    final blink = (time * 2.8).floor().isEven;
    if ((hazards || indicator != 0) &&
        phase == DrivePhase.driving &&
        blink != _blinkWas) {
      sound.play(blink ? Sfx.tick : Sfx.tock, volume: 0.7, gap: 0.05);
    }
    _blinkWas = blink;
    car.setIndicators(
      blink && (hazards || indicator < 0),
      blink && (hazards || indicator > 0),
    );
    car.setBrake(brake || (reverse && speed < -0.1));
  }

  @override
  void dispose() {
    sound
      ..stopEngine()
      ..pursuit(false)
      ..countdown(false)
      ..leaveDrive();
    super.dispose();
  }

  /// Dashboard, steering wheel, gauges and windscreen pillars seen from the
  /// driver's seat (handlebars and a speedometer on two wheels).
  Node _buildCockpit() {
    final dark = pbr(0.06, 0.06, 0.07, rough: 0.7);
    final trim = pbr(0.16, 0.16, 0.18, rough: 0.5);
    final dial = pbr(0.9, 0.9, 0.95, rough: 0.4)
      ..emissiveFactor = vm.Vector4(0.25, 0.3, 0.4, 1);
    final chrome = pbr(0.75, 0.75, 0.78, rough: 0.25, metal: 0.9);
    final n = Node(name: 'cockpit');
    final (sx, sy, sz) = vehicle.seat;
    Node part(
      Geometry g,
      Material m,
      double x,
      double y,
      double z, {
      vm.Quaternion? rot,
      vm.Vector3? scale,
    }) {
      final p = Node(mesh: Mesh(g, m))..position = vm.Vector3(x, y, z);
      if (rot != null) p.rotation = rot;
      if (scale != null) p.scale = scale;
      return p;
    }

    final tilt = vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), -1.15);
    switch (vehicle.kind) {
      case PlayerVehicleKind.moto || PlayerVehicleKind.bike:
        // Handlebars with grips, and a small round speedometer (moto).
        final bar = CylinderGeometry(
          bottomRadius: 0.018,
          topRadius: 0.018,
          height: 0.7,
          radialSegments: 8,
        );
        final side = vm.Quaternion.axisAngle(vm.Vector3(0, 0, 1), math.pi / 2);
        n.add(part(bar, chrome, 0, sy + 0.42, sz + 0.55, rot: side));
        for (final x in [-0.33, 0.33]) {
          n.add(
            part(
              CylinderGeometry(
                bottomRadius: 0.025,
                topRadius: 0.025,
                height: 0.12,
                radialSegments: 8,
              ),
              dark,
              x,
              sy + 0.42,
              sz + 0.55,
              rot: side,
            ),
          );
        }
        if (vehicle.kind == PlayerVehicleKind.moto) {
          n.add(
            part(
              CylinderGeometry(
                bottomRadius: 0.07,
                topRadius: 0.07,
                height: 0.04,
                radialSegments: 16,
              ),
              dial,
              0,
              sy + 0.5,
              sz + 0.62,
              rot: vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), 1.1),
            ),
          );
        }
      default:
        final w = math.min(1.75, vehicle.halfWidth * 1.8);
        final ahead = sz + 0.62;
        // Dashboard and its top.
        n
          ..add(
            part(
              CuboidGeometry(vm.Vector3(w, 0.3, 0.55)),
              dark,
              0,
              sy + 0.1,
              ahead + 0.2,
            ),
          )
          ..add(
            part(
              CuboidGeometry(vm.Vector3(w, 0.05, 0.32)),
              trim,
              0,
              sy + 0.27,
              ahead + 0.08,
            ),
          )
          // Instrument cluster facing the driver.
          ..add(
            part(
              CuboidGeometry(vm.Vector3(0.42, 0.14, 0.04)),
              dial,
              sx,
              sy + 0.3,
              ahead - 0.04,
              rot: vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), -0.35),
            ),
          )
          // Centre console with the radio.
          ..add(
            part(
              CuboidGeometry(vm.Vector3(0.3, 0.36, 0.5)),
              trim,
              0,
              sy - 0.08,
              ahead - 0.15,
            ),
          )
          ..add(
            part(
              CuboidGeometry(vm.Vector3(0.22, 0.08, 0.02)),
              dial,
              0,
              sy + 0.12,
              ahead - 0.08,
            ),
          );
        // Steering wheel: rim, hub and spokes, tilted toward the driver.
        final wheel = Node()
          ..position = vm.Vector3(sx, sy + 0.24, ahead - 0.24)
          ..rotation = tilt;
        wheel
          ..add(
            Node(
              mesh: Mesh(
                TorusGeometry(
                  radius: 0.19,
                  tubeRadius: 0.022,
                  radialSegments: 28,
                  tubularSegments: 8,
                ),
                dark,
              ),
            ),
          )
          ..add(
            Node(
              mesh: Mesh(
                CylinderGeometry(
                  bottomRadius: 0.055,
                  topRadius: 0.055,
                  height: 0.05,
                  radialSegments: 12,
                ),
                trim,
              ),
            ),
          )
          ..add(
            Node(
              mesh: Mesh(CuboidGeometry(vm.Vector3(0.36, 0.02, 0.03)), trim),
            ),
          );
        n.add(wheel);
        _wheelNode = wheel;
        // Windscreen pillars and the roof edge frame the view.
        for (final x in [-w / 2, w / 2]) {
          n.add(
            part(
              CuboidGeometry(vm.Vector3(0.07, 0.7, 0.07)),
              dark,
              x * 0.97,
              sy + 0.5,
              ahead + 0.05,
              rot: vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), 0.45),
            ),
          );
        }
        n
          ..add(
            part(
              CuboidGeometry(vm.Vector3(w, 0.07, 0.1)),
              dark,
              0,
              sy + 0.78,
              ahead - 0.2,
            ),
          )
          // Rear-view mirror.
          ..add(
            part(
              CuboidGeometry(vm.Vector3(0.24, 0.07, 0.03)),
              chrome,
              0,
              sy + 0.68,
              ahead - 0.25,
            ),
          );
    }
    return n;
  }

  Node? _wheelNode;

  void _updateCamera(double dt, {bool snap = false}) {
    final k = snap ? 1.0 : math.min(1.0, dt * 3.5);
    var hd = heading - _camHeading;
    while (hd > math.pi) {
      hd -= 2 * math.pi;
    }
    while (hd < -math.pi) {
      hd += 2 * math.pi;
    }
    _camHeading += hd * k;
    // Chase view: after a look around, the camera swings back behind the
    // vehicle once the player drives on.
    _sinceDrag += dt;
    if (!freeLook &&
        !_dragging &&
        cam == CamMode.chase &&
        _sinceDrag > 2.5 &&
        speed.abs() > 3) {
      lookYaw *= math.max(0, 1 - dt * 1.5);
      lookPitch *= math.max(0, 1 - dt * 1.5);
    }
    _pedal.roll(speed.abs() * dt);
    // The steering wheel follows the front wheels.
    _wheelNode?.rotation =
        vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), -1.15) *
        vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), -steer * 4);
    final yaw = _camHeading + lookYaw;
    final f = vm.Vector2(math.sin(yaw), math.cos(yaw));
    late vm.Vector3 eye, target;
    var smooth = true;
    switch (cam) {
      case CamMode.chase:
        final back = vehicle.camBack * (reverse ? 0.88 : 1.0) * camZoom;
        final up = math.sin(lookPitch) * back;
        final height = vehicle.camHeight * (0.7 + 0.3 * camZoom);
        eye = vm.Vector3(
          pos.x - f.x * back,
          height + math.max(-height + 0.6, up),
          pos.y - f.y * back,
        );
        target = vm.Vector3(pos.x + f.x * 6, 1.0, pos.y + f.y * 6);
        _projection.fovRadiansY = (58 + kmh / 60 * 8) * vm.degrees2Radians;
      case CamMode.cockpit:
        // From the driver's eyes, inside the vehicle: turns with the body
        // (pitch and roll included) and looks around freely.
        final (sx, sy, sz) = vehicle.seat;
        final local = vm.Vector3(sx, sy + vehicle.eyeAboveSeat, sz);
        eye = car.bodyNode.globalTransform.transformed3(local);
        final h = heading + lookYaw;
        final dir = vm.Vector3(
          math.sin(h) * math.cos(lookPitch - 0.08),
          math.sin(lookPitch - 0.08),
          math.cos(h) * math.cos(lookPitch - 0.08),
        );
        target = eye + dir * 20;
        _projection.fovRadiansY = 72 * vm.degrees2Radians;
        smooth = false;
      case CamMode.hood:
        final fw = forward;
        // Closed coach/lorry models: start the bonnet camera ahead of the nose.
        final ahead = vehicle.kind == PlayerVehicleKind.car
            ? 0.9
            : vehicle.kind == PlayerVehicleKind.bus ||
                  vehicle.kind == PlayerVehicleKind.truck
            ? vehicle.halfLength + 1.0
            : vehicle.halfLength * 0.7;
        eye = vm.Vector3(
          pos.x + fw.x * ahead,
          vehicle.eyeHeight,
          pos.y + fw.y * ahead,
        );
        final h = heading + lookYaw;
        target =
            eye +
            vm.Vector3(
              math.sin(h) * 25,
              -1.2 + lookPitch * 25,
              math.cos(h) * 25,
            );
        _projection.fovRadiansY = 66 * vm.degrees2Radians;
        smooth = false;
      case CamMode.aerial:
        // Bird's-eye view of the real city around the car.
        eye = vm.Vector3(pos.x - f.x * 70, 95, pos.y - f.y * 70);
        target = vm.Vector3(pos.x + f.x * 20, 0, pos.y + f.y * 20);
        _projection.fovRadiansY = 50 * vm.degrees2Radians;
      case CamMode.top:
        eye = vm.Vector3(pos.x - f.x * 5, 24, pos.y - f.y * 5);
        target = vm.Vector3(pos.x + f.x * 2, 0, pos.y + f.y * 2);
        _projection.fovRadiansY = 55 * vm.degrees2Radians;
    }
    if (cam != CamMode.cockpit && !Ground.flat) {
      // Follow the road up and down; never under the hillside.
      final gy = Ground.atV(pos);
      eye = vm.Vector3(eye.x, eye.y + gy, eye.z);
      target = vm.Vector3(target.x, target.y + gy, target.z);
      final under = Ground.at(eye.x, eye.z) + 1.2;
      if (eye.y < under) eye = vm.Vector3(eye.x, under, eye.z);
    }
    _projection.near = cam == CamMode.cockpit ? 0.05 : 0.1;
    if (!smooth || _camEye == null || snap || _dragging) {
      _camEye = eye;
    } else {
      _camEye = _camEye! + (eye - _camEye!) * math.min(1.0, dt * 8);
    }
    _camera.lookAtFrom(_camEye!, target);
  }
}
