import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../app_state.dart';
import '../game/builders.dart';
import '../services/competition.dart';
import '../services/sound/sound.dart';
import 'city_world.dart';

enum DrivePhase { loading, briefing, driving, paused, result }

enum CamMode { chase, hood, top, aerial }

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

  /// Pushes the player out of static geometry. Returns impact speed if hit.
  double? collideStatic(DriveGame g) => null;
  Stage get stage;
  L get title;
  List<L> get briefing;
  Guidance? get guidance;

  /// Limit shown on the HUD (km/h), if any.
  int? get speedLimit;

  /// Called when the drive ends; returns (passed, score 0..100).
  (bool, int) grade(DriveGame g);

  /// Whether a graded result counts for [stage] (the licence steps).
  bool get recordsStage => true;

  /// After grading: extra bookkeeping (missions, trips).
  void finished(DriveGame g) {}
  L get resultSummary;

  /// A new, unstarted copy of this course.
  Course fresh();
  void dispose() {}
}

class _SkyKey {
  const _SkyKey(this.zenith, this.horizon, this.elev, this.sun, this.light, this.fog, this.env, this.lamps);
  final vm.Vector3 zenith, horizon, sun, fog;
  final double elev, light, env, lamps;
}

vm.Vector3 _v(double x, double y, double z) => vm.Vector3(x, y, z);

final _day = _SkyKey(_v(0.08, 0.26, 0.66), _v(0.62, 0.74, 0.9), 52, _v(7, 6.3, 5.2), 2.8, _v(0.66, 0.74, 0.86), 0.75, 0);
final _dusk = _SkyKey(_v(0.12, 0.2, 0.45), _v(1.0, 0.58, 0.32), 9, _v(9, 4, 1.4), 2.2, _v(0.8, 0.58, 0.45), 0.55, 0.5);
final _night = _SkyKey(_v(0.004, 0.008, 0.03), _v(0.03, 0.04, 0.08), -25, _v(0, 0, 0), 0.3, _v(0.03, 0.035, 0.06), 0.1, 1);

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
  late final SignTextures signs;
  late final CarModel car;
  late final Node _camera;
  late final PerspectiveProjection _projection;
  late final DirectionalLight _sun;
  late final GradientSkySource _sky;
  final List<SpotLight> _headlights = [];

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
  static const wheelBase = 2.7;
  static const halfLength = 2.3, halfWidth = 0.97;

  // ---- Input.
  bool left = false, right = false, gas = false, brake = false;

  // ---- Exam.
  final List<Fault> faults = [];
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
    await Scene.initializeStaticResources();
    assets = GameAssets();
    mats = DriveMaterials();
    signs = SignTextures();
    _projection = PerspectiveProjection(fovRadiansY: 60 * vm.degrees2Radians, far: 900);
    _environment();
    final roofSign = await _schoolSign();
    car = CarModel(
      assets,
      GameAssets.carPaint(vm.Vector3(0.85, 0.86, 0.88)),
      roofSign: roofSign,
    );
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
      car.bodyNode.add(
        Node()
          ..position = vm.Vector3(x, 0.7, 2.3)
          ..addComponent(SpotLightComponent(spot)),
      );
    }
    _camera = Node(name: 'camera')
      ..addComponent(CameraComponent(projection: _projection, activateOnMount: true));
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
    c.drawRect(const Rect.fromLTWH(0, 0, 256, 64), Paint()..color = const Color(0xFF1155B5));
    c.drawRect(const Rect.fromLTWH(4, 4, 248, 56), Paint()..color = const Color(0xFFFFFFFF));
    final tp = TextPainter(
      text: const TextSpan(
        text: 'AUTO-ÉCOLE',
        style: TextStyle(color: Color(0xFF1155B5), fontSize: 38, fontWeight: FontWeight.w900),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset((w - tp.width) / 2, (h - tp.height) / 2));
    final img = await rec.endRecording().toImage(w, h);
    final data = await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    img.dispose();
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
      ..add(Node(mesh: Mesh(CuboidGeometry(vm.Vector3(1.0, 0.26, 0.36)), white))
        ..position = vm.Vector3(0, 0.13, 0))
      ..add(Node(mesh: Mesh(quad, face))..position = vm.Vector3(0, 0.13, 0.185))
      ..add(Node(mesh: Mesh(quad, face))
        ..position = vm.Vector3(0, 0.13, -0.185)
        ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), math.pi));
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
      fogEnd: lite ? 480 : 650,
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
        ..minRenderScale = 0.6;
      if (!hq) scene.antiAliasingMode = AntiAliasingMode.fxaa;
      _projection.far = hq ? 900 : 520;
    }
  }

  void _applySky() {
    final k = switch (timeOfDay) { 1 => _dusk, 2 => _night, _ => _day };
    final elev = k.elev * vm.degrees2Radians;
    const az = 2.2;
    vm.Vector3 dirAt(double e) => vm.Vector3(math.cos(e) * math.sin(az), math.sin(e), math.cos(e) * math.cos(az));
    _sky
      ..zenithColor = k.zenith
      ..horizonColor = k.horizon
      ..groundColor = k.fog * 0.5
      ..sunDirection = dirAt(elev)
      ..sunColor = k.sun;
    final dir = elev > 0 ? dirAt(math.max(elev, 14 * vm.degrees2Radians)) : (vm.Vector3(0.4, 0.7, -0.6)..normalize());
    _sun
      ..direction = -dir
      ..intensity = k.light
      ..color = timeOfDay == 2 ? vm.Vector3(0.55, 0.65, 1) : vm.Vector3(1, 0.95, 0.86);
    scene.environmentIntensity = k.env;
    scene.fog.color = k.fog;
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
    notifyListeners();
  }

  void togglePause() {
    if (phase == DrivePhase.driving) {
      phase = DrivePhase.paused;
    } else if (phase == DrivePhase.paused) {
      phase = DrivePhase.driving;
    }
    if (phase == DrivePhase.paused) sound.stopEngine();
    notifyListeners();
  }

  void toggleCamera() {
    cam = CamMode.values[(cam.index + 1) % CamMode.values.length];
    notifyListeners();
  }

  void setIndicator(int dir) {
    indicator = indicator == dir ? 0 : dir;
    _indicatorTurn = 0;
    notifyListeners();
  }

  void toggleHazards() {
    hazards = !hazards;
    notifyListeners();
  }

  void toggleReverse() {
    if (speed.abs() > 0.6) {
      say(app.tr('Arrête-toi avant de changer de sens de marche', 'Stop before changing gear'));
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
  void say(String text, {Color color = const Color(0xFFFFFFFF), double time = 2.6, Sfx? sfx}) {
    _show(text, color, time);
    sound.play(sfx ?? (color == const Color(0xFF69F0AE) ? Sfx.success : Sfx.info));
    sound.speak(text);
  }

  void _show(String text, Color color, double time) {
    toast = text;
    toastColor = color;
    _toastTime = time;
    notifyListeners();
  }

  /// Sounds the horn.
  void horn() {
    sound.unlock();
    sound.play(Sfx.horn, gap: 0.35);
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
        stop = app.tr('3 fautes graves : la conduite est arrêtée.', '3 serious faults: the drive is stopped.');
      } else if (n == maxSerious - 1) {
        warn = app.tr('Dernier avertissement : faute grave $n/$maxSerious.', 'Last warning: serious fault $n/$maxSerious.');
      } else {
        warn = app.tr('Avertissement : faute grave $n/$maxSerious. À $maxSerious, la conduite s\'arrête.',
            'Warning: serious fault $n/$maxSerious. At $maxSerious, the drive stops.');
      }
    } else if (s == Severity.minor) {
      if (n >= maxMinor) {
        stop = app.tr('5 fautes légères : la conduite est arrêtée.', '5 minor faults: the drive is stopped.');
      } else if (n >= maxMinor - 2) {
        warn = app.tr('Attention : faute légère $n/$maxMinor.', 'Careful: minor fault $n/$maxMinor.');
      }
    }
    _show('${app.t(s.label)} : ${app.t(label)}${warn == null ? '' : '\n$warn'}', color, warn == null ? 3.2 : 4.2);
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
      app.record(course.stage, success: ok, score: sc, perfect: ok && faults.isEmpty && course.stage == Stage.city);
    }
    course.finished(this);
    if (!practice) competitionPoints = Competition.instance.report(score: sc, passed: ok);
    sound
      ..stopEngine()
      ..play(ok ? Sfx.pass : Sfx.fail)
      ..speak(ok ? app.tr("Bravo, c'est réussi !", 'Well done, you passed!') : app.tr("Dommage, ce n'est pas réussi.", 'Sorry, not passed this time.'));
    notifyListeners();
  }

  // ------------------------------------------------------------ tick

  void tick(double dt) {
    if (phase == DrivePhase.loading) return;
    dt = dt.clamp(0.0, 1 / 20);
    if (phase == DrivePhase.paused) return;
    time += dt;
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
      final hit = course.collideStatic(this);
      if (hit != null) _bump(hit);
      _collideObstacles();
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
            ..speak(app.tr('Attention : vitesse limitée à $limit.', 'Caution: speed limit $limit.'));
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
      if (gd != null && d != null && (gd.turn == 1 || gd.turn == -1 || gd.turn == 2)) {
        final key = '${gd.text}|${gd.street}';
        if (d < 70 && key != _gpsKey) {
          _gpsKey = key;
          final m = math.max(10, (d / 10).round() * 10);
          final street = gd.street == null || gd.street!.isEmpty ? '' : ', ${gd.street}';
          sound.speak('${app.tr('Dans $m mètres', 'In $m metres')}, ${gd.text}$street', gps: true);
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
        a += v < 0 ? 6 : 3.2 * (1 - v / 42).clamp(0.0, 1.0) + 0.3;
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
    speed += a * dt;
    if (!gas && speed.abs() < 0.05) speed = 0;

    // Steering: wheel angle limited more at speed.
    final input = (right ? 1.0 : 0.0) - (left ? 1.0 : 0.0);
    final maxSteer = 0.58 / (1 + speed.abs() * speed.abs() * 0.004);
    final target = input * maxSteer;
    final rate = input == 0 ? 2.6 : 1.6;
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

  void _bump(double impact) {
    if (impact > 4) {
      sound.play(Sfx.crash, gap: 0.6);
    } else if (impact > 0.8) {
      sound.play(Sfx.bump, gap: 0.4);
    }
    speed = -speed * 0.15;
  }

  /// Crash sound for a hit handled by a course (another road user...).
  void crashSound(double impact) => sound.play(impact > 4 ? Sfx.crash : Sfx.bump, gap: 0.6);

  /// Circle positions approximating the car body.
  List<vm.Vector2> get bodyCircles {
    final f = forward;
    return [pos + f * 1.45, pos, pos - f * 1.45];
  }

  static const bodyRadius = 0.98;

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
            _bump(impact);
          }
          break;
        }
      }
    }
  }

  // ------------------------------------------------------------ visuals

  void _pose(double dt) {
    _wheelSpin += speed * dt / 0.36;
    car.setWheelSpin(_wheelSpin);
    final accel = dt > 0 ? (speed - _prevSpeed) / dt : 0.0;
    _prevSpeed = speed;
    final lat = speed * speed / wheelBase * math.tan(steer);
    _bodyPitch += ((-accel * 0.006).clamp(-0.04, 0.05) - _bodyPitch) * math.min(1, dt * 6);
    _bodyRoll += ((lat * 0.006).clamp(-0.05, 0.05) - _bodyRoll) * math.min(1, dt * 6);
    car.root
      ..position = vm.Vector3(pos.x, 0, pos.y)
      ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), heading);
    car.bodyNode.rotation =
        vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), _bodyPitch) * vm.Quaternion.axisAngle(vm.Vector3(0, 0, 1), _bodyRoll);
    final blink = (time * 2.8).floor().isEven;
    if ((hazards || indicator != 0) && phase == DrivePhase.driving && blink != _blinkWas) {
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
    sound.stopEngine();
    super.dispose();
  }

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
    final f = vm.Vector2(math.sin(_camHeading), math.cos(_camHeading));
    late vm.Vector3 eye, target;
    switch (cam) {
      case CamMode.chase:
        final back = reverse ? 6.0 : 6.8;
        eye = vm.Vector3(pos.x - f.x * back, 2.7, pos.y - f.y * back);
        target = vm.Vector3(pos.x + f.x * 6, 1.0, pos.y + f.y * 6);
        _projection.fovRadiansY = (58 + kmh / 60 * 8) * vm.degrees2Radians;
      case CamMode.hood:
        final fw = forward;
        eye = vm.Vector3(pos.x + fw.x * 0.9, 1.4, pos.y + fw.y * 0.9);
        target = eye + vm.Vector3(fw.x * 25, -1.2, fw.y * 25);
        _projection.fovRadiansY = 66 * vm.degrees2Radians;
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
    if (cam == CamMode.hood || _camEye == null || snap) {
      _camEye = eye;
    } else {
      _camEye = _camEye! + (eye - _camEye!) * math.min(1.0, dt * 8);
    }
    _camera.lookAtFrom(_camEye!, target);
  }
}
