import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind, PointerScrollEvent;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart' hide Material;
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../drive/city_exam.dart';
import '../drive/drive_game.dart';
import '../game/builders.dart' show GameAssets;
import 'ads_page.dart';
import 'common.dart';
import 'licence_page.dart';
import 'drive_map_page.dart';
import 'competition_page.dart';
import 'music_page.dart';
import 'sound_settings.dart';
import '../services/music/music.dart';
import '../services/agences.dart';
import '../services/auth.dart';
import '../services/cloud.dart';
import '../services/web_env/web_env.dart';
import '../services/competition.dart';
import '../services/sound/sound.dart';

class DrivePage extends StatefulWidget {
  const DrivePage({super.key, required this.course, this.practice = false});
  final Course course;
  final bool practice;

  @override
  State<DrivePage> createState() => _DrivePageState();
}

class _DrivePageState extends State<DrivePage> {
  late final DriveGame _game;
  final _focus = FocusNode();
  Object? _error;

  /// On-screen pedals and steering: phones and tablets, or as soon as a
  /// finger touches the screen. A computer drives with the keyboard.
  bool _touch = GameAssets.mobile;

  /// Phone tilt (accelerometer) while "steer by tilting" is on.
  StreamSubscription<AccelerometerEvent>? _tiltSub;
  double _tiltSmooth = 0;

  /// The phone's own resting angle (how the learner holds it), taken when
  /// tilt steering starts or when the gauge is tapped: that is "straight".
  double? _tiltZero;
  final List<double> _tiltCal = [];

  /// Which landscape side is up, kept while the phone is nearly flat.
  double _tiltSide = 1;

  void _recentre() {
    _tiltZero = null;
    _tiltCal.clear();
  }

  /// Starts or stops reading the tilt to match the setting.
  void _syncTilt() {
    final want = app.tiltSteer && GameAssets.mobile && !kIsWeb;
    if (want && _tiltSub == null) {
      _tiltSub = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen(
        (e) {
          // Held in landscape, gravity lies along the phone's x axis; turning
          // the phone like a wheel moves it toward y. Clockwise = right, on
          // either landscape side.
          if (e.x.abs() > 3) _tiltSide = e.x >= 0 ? 1.0 : -1.0;
          final angle = math.atan2(e.y * _tiltSide, e.x.abs());
          // The first moments set "straight" (the average of 8 readings).
          if (_tiltZero == null) {
            _tiltCal.add(angle);
            if (_tiltCal.length < 8) return;
            _tiltZero = _tiltCal.reduce((a, b) => a + b) / _tiltCal.length;
          }
          // Full lock at about 35 degrees from straight, a small dead zone,
          // and a gentle curve: small tilts steer finely, big ones firmly.
          var v = ((angle - _tiltZero!) / 0.6).clamp(-1.0, 1.0);
          v = v.abs() < 0.05 ? 0 : (v - 0.05 * v.sign) / 0.95;
          v = v.sign * (0.45 * v.abs() + 0.55 * v * v);
          _tiltSmooth += (v - _tiltSmooth) * 0.25;
          _game.tilt = _tiltSmooth;
        },
        onError: (Object e) => debugPrint('Tilt unavailable: $e'),
      );
      _recentre();
    } else if (!want && _tiltSub != null) {
      unawaited(_tiltSub!.cancel());
      _tiltSub = null;
      _game.tilt = null;
    }
  }

  /// The browser dropped the 3D (GPU memory, driver reset): instead of a
  /// black screen, the player is offered to restart it.
  bool _gpuLost = false;
  Timer? _gpuWatch;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      _gpuWatch = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!isGpuLost || _gpuLost || !mounted) return;
        _gpuWatch?.cancel();
        _game.togglePause();
        unawaited(CloudSync.instance.flush());
        setState(() => _gpuLost = true);
      });
    }
    app.addListener(_syncTilt);
    final q = Uri.base.queryParameters;
    final tod = switch (q['time']) {
      'dusk' => 1,
      'night' => 2,
      _ => 0,
    };
    _game = DriveGame(widget.course, timeOfDay: tod, practice: widget.practice);
    if (q['cam'] == 'aerial') _game.cam = CamMode.aerial;
    unawaited(
      _game.load().then(
        (_) {
          if (!mounted) return;
          setState(() {});
          _syncTilt();
          if (q.containsKey('autostart')) _game.begin();
        },
        onError: (Object e, StackTrace st) {
          debugPrint('$e\n$st');
          if (mounted) setState(() => _error = e);
        },
      ),
    );
  }

  @override
  void dispose() {
    // The car radio stops when the player leaves the car.
    unawaited(MusicPlayer.instance.pause());
    _slowTimer?.cancel();
    _gpuWatch?.cancel();
    app.removeListener(_syncTilt);
    unawaited(_tiltSub?.cancel());
    _focus.dispose();
    widget.course.dispose();
    _game.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final down = event is! KeyUpEvent;
    final press = event is KeyDownEvent;
    final k = event.logicalKey;
    final g = _game;
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.keyA || k == LogicalKeyboardKey.keyQ) {
      g.left = down;
    } else if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.keyD) {
      g.right = down;
    } else if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.keyW || k == LogicalKeyboardKey.keyZ) {
      g.gas = down;
    } else if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.keyS || k == LogicalKeyboardKey.space) {
      g.brake = down;
    } else if (press && k == LogicalKeyboardKey.keyJ) {
      g.setIndicator(-1);
    } else if (press && k == LogicalKeyboardKey.keyL) {
      g.setIndicator(1);
    } else if (press && k == LogicalKeyboardKey.keyK) {
      g.toggleHazards();
    } else if (press && k == LogicalKeyboardKey.keyM) {
      unawaited(MusicPlayer.instance.toggle());
    } else if (press && k == LogicalKeyboardKey.keyH) {
      g.horn();
    } else if (press && k == LogicalKeyboardKey.keyR) {
      g.toggleReverse();
    } else if (press && (k == LogicalKeyboardKey.keyC || k == LogicalKeyboardKey.keyV)) {
      g.toggleCamera();
    } else if (press && k == LogicalKeyboardKey.keyI) {
      g.setCamera(g.cam == CamMode.cockpit ? CamMode.chase : CamMode.cockpit);
    } else if (k == LogicalKeyboardKey.keyE || k == LogicalKeyboardKey.keyX) {
      // Hold to look left (X) or right (E) from the seat.
      g.look(down ? (k == LogicalKeyboardKey.keyE ? 14 : -14) : 0, 0);
      if (!down) g.lookEnd();
    } else if (press && k == LogicalKeyboardKey.keyB) {
      g.recenter();
    } else if (press && k == LogicalKeyboardKey.keyG) {
      g.toggleBelt();
    } else if (press && (k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.keyP)) {
      g.togglePause();
    } else if (press && k == LogicalKeyboardKey.enter) {
      if (g.phase == DrivePhase.briefing) g.begin();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// Starts the same drive again from scratch (after an error or a load
  /// that never ends).
  void _retry() => Navigator.of(context).pushReplacement(
    MaterialPageRoute<void>(builder: (_) => DrivePage(course: widget.course.fresh(), practice: widget.practice)),
  );

  Widget _loadActions() => Wrap(
    spacing: 10,
    runSpacing: 10,
    alignment: WrapAlignment.center,
    children: [
      FilledButton.icon(onPressed: _retry, icon: const Icon(Icons.refresh_rounded), label: Text(app.tr('Réessayer', 'Try again'))),
      OutlinedButton.icon(
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
        label: Text(app.tr('Retour', 'Back')),
      ),
    ],
  );

  /// The load is taking unusually long (a slow phone, a weak connection).
  bool _slow = false;
  Timer? _slowTimer;

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        backgroundColor: const Color(0xFF0B0F1A),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const MopilaLogo(size: 72),
                const SizedBox(height: 16),
                Text(app.tr('La scène 3D n\'a pas pu se charger.', 'The 3D scene could not load.'),
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text('$_error', textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white38, fontSize: 12)),
                const SizedBox(height: 18),
                _loadActions(),
              ],
            ),
          ),
        ),
      );
    }
    if (_game.phase == DrivePhase.loading) {
      _slowTimer ??= Timer(const Duration(seconds: 45), () {
        if (mounted) setState(() => _slow = true);
      });
      return Scaffold(
        backgroundColor: const Color(0xFF0B0F1A),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const MopilaLogo(size: 84),
              const SizedBox(height: 14),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CountryFlag(app.country, width: 28),
                  const SizedBox(width: 8),
                  Flexible(child: Text(app.t(widget.course.title), style: const TextStyle(fontSize: 20))),
                ],
              ),
              const SizedBox(height: 16),
              const CircularProgressIndicator(),
              const SizedBox(height: 10),
              Text(app.tr('Préparation de la scène 3D…', 'Building the 3D scene…'), style: const TextStyle(color: Colors.white54)),
              if (_slow) ...[
                const SizedBox(height: 18),
                Text(app.tr('C\'est plus long que d\'habitude.', 'This is taking longer than usual.'),
                    style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 10),
                _loadActions(),
              ],
            ],
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: Listener(
        // Browsers unlock audio on the first touch.
        onPointerDown: (e) {
          Sound.instance.unlock();
          if (e.kind == PointerDeviceKind.touch && !_touch) setState(() => _touch = true);
        },
        child: Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _onKey,
          child: GestureDetector(
            onTap: _focus.requestFocus,
            behavior: HitTestBehavior.translucent,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Drag anywhere on the road to look around (360°).
                // One finger turns the camera, two fingers pinch to zoom;
                // the mouse wheel zooms too.
                Listener(
                  onPointerSignal: (e) {
                    if (e is PointerScrollEvent) _game.zoom(e.scrollDelta.dy > 0 ? 0.9 : 1.1);
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onScaleUpdate: (d) {
                      if (d.pointerCount >= 2) {
                        if (d.scale != 1) _game.zoom(1 + (d.scale - 1) * 0.06);
                      } else {
                        _game.look(d.focalPointDelta.dx, d.focalPointDelta.dy);
                      }
                    },
                    onScaleEnd: (_) => _game.lookEnd(),
                    onDoubleTap: _game.recenter,
                    child: SceneView(_game.scene, onTick: (_, dt) => _game.tick(dt)),
                  ),
                ),
                ListenableBuilder(listenable: Listenable.merge([_game, app]), builder: (context, _) => _overlay()),
                if (_gpuLost) const Positioned.fill(child: _GpuLostNotice()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _overlay() {
    final g = _game;
    final c = widget.course;
    switch (g.phase) {
      case DrivePhase.loading:
        return const SizedBox();
      case DrivePhase.briefing:
        return Panel(
          title: app.t(c.title),
          children: [
            if (widget.practice)
              Bullet(
                app.tr('Mode libre : les fautes sont signalées mais non notées.', 'Free mode: faults are shown but not marked.'),
                icon: Icons.info_outline,
                color: Colors.lightBlueAccent,
              ),
            for (final b in c.briefing) Bullet(app.t(b)),
            Bullet(
                app.tr(
                  "La conduite s'arrête après 3 fautes graves, 5 fautes légères ou 3 sorties de l'itinéraire. Tu es averti avant.",
                  'The drive stops after 3 serious faults, 5 minor faults or leaving the route 3 times. You are warned first.',
                ),
                icon: Icons.gavel,
                color: Colors.orangeAccent,
              ),
            const SizedBox(height: 10),
            const _KeysHelp(),
            const SizedBox(height: 12),
            WideButton(app.tr('C\'est parti', 'Let\'s go'), Icons.play_arrow, g.begin),
            WideButton(app.tr('Retour', 'Back'), Icons.arrow_back, () => Navigator.of(context).pop(), tonal: true),
          ],
        );
      case DrivePhase.paused:
        return Panel(
          title: app.tr('PAUSE', 'PAUSED'),
          children: [
            const _KeysHelp(),
            const SizedBox(height: 12),
            WideButton(app.tr('Reprendre', 'Resume'), Icons.play_arrow, g.togglePause),
            if (c is CityCourse)
              WideButton(app.tr('Carte et itinéraire', 'Map and route'), Icons.map_outlined, () => openDriveMap(context, g, c), tonal: true),
            WideButton(app.tr('Musique', 'Music'), Icons.music_note, () => showMusicSheet(context), tonal: true),
            WideButton(app.tr('Sons', 'Sound'), Icons.volume_up, () => showSoundSettings(context), tonal: true),
            if (!widget.practice) WideButton(app.tr('Abandonner l\'examen', 'Give up the test'), Icons.flag, g.finish, tonal: true),
            WideButton(app.tr('Quitter', 'Quit'), Icons.home, () => Navigator.of(context).pop(), tonal: true),
          ],
        );
      case DrivePhase.result:
        return _result();
      case DrivePhase.driving:
        return Stack(
          fit: StackFit.expand,
          children: [
            _Hud(game: g, course: c),
            if (_touch || kIsWeb) Opacity(opacity: _touch ? 1 : 0.55, child: _TouchControls(game: g, onRecentre: _recentre)),
            if (g.nearAd case final ad?)
              Align(
                alignment: const Alignment(0.97, -0.5),
                child: _AdButton(ad: ad),
              ),
            if (g.toast != null)
              Align(
                alignment: const Alignment(0, -0.35),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 24),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: g.toastColor.withValues(alpha: 0.8)),
                  ),
                  child: Text(
                    g.toast!,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: g.toastColor),
                  ),
                ),
              ),
          ],
        );
    }
  }

  Widget _result() {
    final g = _game;
    final c = widget.course;
    return Panel(
      title: g.passed ? app.tr('RÉUSSI', 'PASSED') : app.tr('NON RÉUSSI', 'NOT PASSED'),
      accent: g.passed ? Colors.greenAccent : Colors.redAccent,
      children: [
        Icon(g.passed ? Icons.verified : Icons.cancel, size: 56, color: g.passed ? Colors.greenAccent : Colors.redAccent),
        const SizedBox(height: 6),
        if (g.stopReason != null) ...[
          Text(g.stopReason!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.redAccent)),
          const SizedBox(height: 4),
        ],
        Text(app.t(c.resultSummary), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
        const SizedBox(height: 6),
        Text(
          '${app.tr('Note', 'Score')} : ${g.score}/100 · ${app.tr('pénalités', 'penalties')} : ${g.eliminated ? '—' : g.penalty}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 12),
        if (g.faults.isEmpty)
          Bullet(app.tr('Aucune faute relevée.', 'No faults recorded.'), icon: Icons.check, color: Colors.greenAccent)
        else
          for (final f in g.faults)
            Bullet(
              '${app.t(f.label)} (${app.t(f.severity.label).toLowerCase()})',
              icon: f.severity == Severity.minor ? Icons.warning_amber : Icons.error,
              color: switch (f.severity) {
                Severity.minor => Colors.amber,
                Severity.serious => Colors.deepOrangeAccent,
                Severity.eliminatory => Colors.redAccent,
              },
            ),
        if (g.competitionPoints != null) ...[
          const SizedBox(height: 10),
          _CompetitionChip(points: g.competitionPoints!),
        ],
        if (app.justLicensed && g.passed) ...[
          const SizedBox(height: 14),
          Text(app.tr('🎉 Code, plateau et examen validés : ton permis B est délivré !', '🎉 Theory, yard and road test passed: your licence B is issued!'),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.greenAccent)),
          const SizedBox(height: 8),
          WideButton(app.tr('Recevoir mon permis', 'Get my licence'), Icons.badge, () {
            app.justLicensed = false;
            Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => const LicencePage()));
          }),
        ],
        const SizedBox(height: 12),
        WideButton(app.tr('Recommencer', 'Try again'), Icons.refresh, () {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => DrivePage(course: c.fresh(), practice: widget.practice),
            ),
          );
        }),
        WideButton(app.tr('Menu', 'Menu'), Icons.home, () => Navigator.of(context).pop(), tonal: true),
      ],
    );
  }
}

/// "+N points" earned in the weekly competition, with a link to the podium.
class _CompetitionChip extends StatelessWidget {
  const _CompetitionChip({required this.points});
  final int points;

  @override
  Widget build(BuildContext context) => Center(
    child: ActionChip(
      avatar: const Icon(Icons.emoji_events, color: Color(0xFFFFC107), size: 20),
      label: Text(
        '+$points ${app.tr('points compétition', 'competition points')}'
        '${Competition.instance.canPlay ? '' : app.tr(' (connecte-toi pour être classé)', ' (sign in to be ranked)')}',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CompetitionPage())),
    ),
  );
}

class _KeysHelp extends StatelessWidget {
  const _KeysHelp();

  @override
  Widget build(BuildContext context) => Text(
    app.tr(
      '↑ accélérer · ↓/Espace freiner · ← → tourner · R marche arrière · G ceinture\n'
          'J / L clignotant gauche / droit · K warnings · H klaxon · M musique · Échap pause\n'
          'C caméra · I vue intérieure (chauffeur) · glisser la souris ou le doigt : tourner la vue à 360° · B recentrer',
      '↑ accelerate · ↓/Space brake · ← → steer · R reverse · G seat belt\n'
          'J / L left / right indicator · K hazards · H horn · M music · Esc pause\n'
          'C camera · I driver view · drag mouse or finger: look around 360° · B recentre',
    ),
    textAlign: TextAlign.center,
    style: const TextStyle(color: Colors.white60, fontSize: 12.5, height: 1.4),
  );
}

// ------------------------------------------------------------------ HUD

const _shadow = [Shadow(blurRadius: 6, color: Colors.black87, offset: Offset(1, 2))];

class _Hud extends StatelessWidget {
  const _Hud({required this.game, required this.course});
  final DriveGame game;
  final Course course;

  @override
  Widget build(BuildContext context) {
    final g = game;
    final guide = course.guidance;
    final limit = course.speedLimit;
    final blink = (g.time * 2.8).floor().isEven;
    final size = MediaQuery.sizeOf(context);
    // Phones (portrait or landscape): everything smaller, fewer buttons.
    final compact = size.shortestSide < 520;
    final city = course is CityCourse ? course as CityCourse : null;
    final mapSize = compact ? math.min(92.0, size.height * 0.24) : math.min(170.0, size.height * 0.26);
    final btn = compact ? 38.0 : 44.0;
    final street = city?.track?.edge.name;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.all(compact ? 6 : 10),
        child: Stack(
          children: [
            // Top left: guidance banner, then the street and the clock.
            Align(
              alignment: Alignment.topLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
            if (guide != null)
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: compact ? size.width - mapSize - 32 : 400),
                  child: Container(
                    padding: EdgeInsets.all(compact ? 6 : 10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xE6175BB0), Color(0xE60B2E5C)]),
                      borderRadius: BorderRadius.circular(compact ? 12 : 16),
                      border: Border.all(color: Colors.white24),
                      boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 10, offset: Offset(0, 3))],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: compact ? 36 : 50,
                          height: compact ? 36 : 50,
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                          child: Icon(
                            switch (guide.turn) {
                              1 => Icons.turn_right,
                              -1 => Icons.turn_left,
                              2 => Icons.roundabout_right,
                              3 => Icons.flag,
                              4 => Icons.u_turn_left,
                              _ => Icons.straight,
                            },
                            size: compact ? 26 : 38,
                            color: const Color(0xFF0B2E5C),
                          ),
                        ),
                        SizedBox(width: compact ? 7 : 10),
                        Flexible(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (guide.distance != null && guide.turn != 4)
                                Text(
                                  guide.distance! > 1000
                                      ? '${(guide.distance! / 1000).toStringAsFixed(1)} km'
                                      : '${(guide.distance! / 10).round() * 10} m',
                                  style: TextStyle(fontSize: compact ? 15 : 19, fontWeight: FontWeight.w900, height: 1.1),
                                ),
                              Text(
                                guide.text,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: compact ? 12 : 14, fontWeight: FontWeight.w600, height: 1.15),
                              ),
                              if (guide.street != null)
                                Text(
                                  guide.street!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: compact ? 11 : 12.5, color: Colors.white70),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.white24)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(g.isNight ? Icons.nightlight_round : Icons.wb_sunny_rounded, size: compact ? 12 : 14, color: g.isNight ? Colors.lightBlueAccent : Colors.amber),
                            const SizedBox(width: 4),
                            Text(g.clockText, style: TextStyle(fontSize: compact ? 11 : 13, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
                          ],
                        ),
                      ),
                      if (street != null) ...[
                        const SizedBox(width: 4),
                        Container(
                          constraints: BoxConstraints(maxWidth: compact ? size.width - mapSize - 100 : 320),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(color: const Color(0xFF0D3F8F), borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.white70)),
                          child: Text(
                            street,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: compact ? 11 : 13, fontWeight: FontWeight.w800, letterSpacing: 0.3),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            // Top-right: buttons, then the mini-map (tap it for the big map).
            Align(
              alignment: Alignment.topRight,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // The music (the game's or the player's own songs),
                      // on phones too.
                      ListenableBuilder(
                        listenable: Listenable.merge([MusicPlayer.instance, app]),
                        builder: (context, _) => _RoundButton(
                          MusicPlayer.instance.playing || (app.sound.on && app.sound.music) ? Icons.music_note : Icons.music_off_outlined,
                          app.tr('Musique (M)', 'Music (M)'),
                          () => showMusicSheet(context),
                          size: btn,
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (g.lookingAround) ...[
                        _RoundButton(Icons.center_focus_strong, app.tr('Recentrer la vue (B)', 'Recentre the view (B)'), g.recenter, size: btn),
                        const SizedBox(width: 6),
                      ],
                      if (!compact) ...[
                        _RoundButton(Icons.campaign_rounded, app.tr('Klaxon (H)', 'Horn (H)'), g.horn, size: btn),
                        const SizedBox(width: 6),
                      ],
                      if (app.isAdmin && city != null && city.mission.leg == null) ...[
                        _AgenceMenu(course: city, size: btn),
                        const SizedBox(width: 6),
                      ],
                      _CameraMenu(game: g, size: btn),
                      const SizedBox(width: 6),
                      _RoundButton(Icons.pause_rounded, app.tr('Pause (Échap)', 'Pause (Esc)'), g.togglePause, size: btn),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (city != null)
                    GestureDetector(
                      onTap: () => openDriveMap(context, g, city),
                      child: Tooltip(
                        message: app.tr('Ouvrir la carte', 'Open the map'),
                        child: _MiniMap(game: g, course: city, size: mapSize),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    alignment: WrapAlignment.end,
                    children: [
                      if (!g.practice) _PenaltyChip(g.penalty),
                      if (city != null && city.kind.pro) _MissionChip(city),
                    ],
                  ),
                  if (city != null && city.mission.leg == null)
                    const Text(
                      '© OpenStreetMap',
                      style: TextStyle(fontSize: 9, color: Colors.white60, shadows: _shadow),
                    ),
                ],
              ),
            ),
            // The last 30 seconds of a timed drive, counted down big.
            if (g.countdown != null)
              Align(
                alignment: const Alignment(0, -0.5),
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0x99000000),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: g.countdown! <= 10 ? Colors.redAccent : Colors.amber, width: 2),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.timer_rounded, color: g.countdown! <= 10 ? Colors.redAccent : Colors.amber, size: compact ? 22 : 28),
                        const SizedBox(width: 8),
                        Text(
                          '${g.countdown}',
                          style: TextStyle(
                            fontSize: compact ? 30 : 40,
                            fontWeight: FontWeight.w900,
                            color: g.countdown! <= 10 ? Colors.redAccent : Colors.white,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            // Bottom centre: street, speed, limit, gear and indicators. The
            // arrows, the gear and the speed are buttons too (indicators,
            // reverse, horn), so the screen keeps few controls.
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                // Portrait phone: above the pedals; otherwise between them.
                padding: EdgeInsets.only(bottom: compact && size.width < 600 ? 96 : 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0x8C000000),
                        borderRadius: BorderRadius.circular(60),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _Press(
                            onTap: () => g.setIndicator(-1),
                            child: Icon(
                              Icons.arrow_left_rounded,
                              size: compact ? 38 : 42,
                              color: (g.indicator < 0 || g.hazards) && blink ? Colors.greenAccent : Colors.white38,
                            ),
                          ),
                          if (limit != null) ...[_LimitSign(limit, over: g.kmh > limit + 2, size: compact ? 34 : 44), const SizedBox(width: 6)],
                          _Speedo(kmh: g.kmh, limit: limit, size: compact ? 58 : 78),
                          const SizedBox(width: 6),
                          _Press(
                            onTap: g.toggleReverse,
                            child: Container(
                              width: compact ? 32 : 38,
                              height: compact ? 32 : 38,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: g.reverse ? Colors.orange : Colors.white10, borderRadius: BorderRadius.circular(9)),
                              child: Text(
                                g.reverse ? 'R' : 'D',
                                style: TextStyle(fontSize: compact ? 17 : 21, fontWeight: FontWeight.w900, color: g.reverse ? Colors.black : Colors.white),
                              ),
                            ),
                          ),
                          _Press(
                            onTap: g.toggleBelt,
                            child: Tooltip(
                              message: app.tr('Ceinture (G)', 'Seat belt (G)'),
                              child: Container(
                                width: compact ? 32 : 38,
                                height: compact ? 32 : 38,
                                margin: const EdgeInsets.only(left: 6),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: g.belted ? Colors.white10 : (blink ? Colors.redAccent : const Color(0x66FF5252)),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(
                                  Icons.airline_seat_recline_normal_rounded,
                                  size: compact ? 19 : 23,
                                  color: g.belted ? Colors.greenAccent : Colors.white,
                                ),
                              ),
                            ),
                          ),
                          _Press(
                            onTap: () => g.setIndicator(1),
                            child: Icon(
                              Icons.arrow_right_rounded,
                              size: compact ? 38 : 42,
                              color: (g.indicator > 0 || g.hazards) && blink ? Colors.greenAccent : Colors.white38,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Camera button: a menu of the views (behind, driver's seat, bonnet, top,
/// city from the sky).
class _CameraMenu extends StatelessWidget {
  const _CameraMenu({required this.game, required this.size});
  final DriveGame game;
  final double size;

  static (IconData, String) _label(CamMode c) => switch (c) {
    CamMode.chase => (Icons.directions_car_filled, app.tr('Derrière le véhicule', 'Behind the vehicle')),
    CamMode.cockpit => (Icons.airline_seat_recline_normal, app.tr('Vue intérieure (chauffeur)', "Driver's seat")),
    CamMode.hood => (Icons.visibility, app.tr('Capot', 'Bonnet')),
    CamMode.top => (Icons.vertical_align_bottom, app.tr('Dessus', 'Top')),
    CamMode.aerial => (Icons.flight, app.tr('Vue aérienne', 'Aerial view')),
  };

  @override
  Widget build(BuildContext context) => PopupMenuButton<CamMode>(
    tooltip: app.tr('Caméra (C) · vue intérieure (I)', 'Camera (C) · driver view (I)'),
    onSelected: game.setCamera,
    color: const Color(0xFF131A2B),
    itemBuilder: (context) => [
      for (final c in CamMode.values)
        PopupMenuItem(
          value: c,
          child: Row(
            children: [
              Icon(_label(c).$1, color: c == game.cam ? const Color(0xFF4FC3F7) : Colors.white),
              const SizedBox(width: 10),
              Text(_label(c).$2,
                  style: TextStyle(color: Colors.white, fontWeight: c == game.cam ? FontWeight.w900 : FontWeight.w500)),
            ],
          ),
        ),
      PopupMenuItem(
        onTap: () => game.freeLook = !game.freeLook,
        child: Row(
          children: [
            Icon(game.freeLook ? Icons.check_box : Icons.check_box_outline_blank, color: const Color(0xFF4FC3F7)),
            const SizedBox(width: 10),
            Text(app.tr('Caméra libre (reste où tu la tournes)', 'Free camera (stays where you turn it)'),
                style: const TextStyle(color: Colors.white)),
          ],
        ),
      ),
      PopupMenuItem(
        enabled: false,
        child: Text(app.tr('Glisse : regarder à 360° · pince ou molette : zoom · double-tap : recentrer',
            'Drag: look 360° · pinch or wheel: zoom · double tap: recentre'),
            style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
      ),
    ],
    child: Container(
      width: size,
      height: size,
      decoration: const ShapeDecoration(color: Color(0x8C000000), shape: CircleBorder(side: BorderSide(color: Colors.white30))),
      child: Icon(_label(game.cam).$1, color: Colors.white, size: size * 0.5),
    ),
  );
}

/// Administrators: puts a coach station ("agence") beside the road, on the
/// car's right, where the map has none (the Nzoko station, for one). Drive
/// to the real spot, stop, pick the company: the station appears and every
/// player sees it from then on. Placing it again moves it.
class _AgenceMenu extends StatelessWidget {
  const _AgenceMenu({required this.course, required this.size});
  final CityCourse course;
  final double size;

  Future<void> _place(BuildContext context, AgenceBrand brand) async {
    final messenger = ScaffoldMessenger.of(context);
    final uid = AuthService.instance.user?.uid;
    if (uid == null) return;
    String msg;
    try {
      final p = await course.placeAgenceHere(brand, uid: uid);
      msg = p == null
          ? app.tr('Impossible ici (modèle absent ou route de voyage).', 'Not possible here (missing model or trip road).')
          : app.tr('${brand.label} posée ici, visible par tous les joueurs.', '${brand.label} placed here, seen by every player.');
    } catch (e) {
      msg = app.tr('Posée dans ta partie, mais pas enregistrée en ligne : $e', 'Placed in your game, but not saved online: $e');
    }
    messenger.showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<AgenceBrand>(
    tooltip: app.tr('Admin : poser une agence ici', 'Admin: place an agency here'),
    onSelected: (b) => _place(context, b),
    color: const Color(0xFF131A2B),
    itemBuilder: (context) => [
      PopupMenuItem(
        enabled: false,
        child: Text(
          app.tr('Poser une agence à droite de la voiture', 'Place an agency on the right of the car'),
          style: const TextStyle(color: Colors.white70, fontSize: 12.5),
        ),
      ),
      for (final b in AgenceBrand.values)
        PopupMenuItem(
          value: b,
          child: Row(
            children: [
              Icon(Icons.directions_bus_rounded, color: Color(b.color)),
              const SizedBox(width: 10),
              Text(b.label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
    ],
    child: Container(
      width: size,
      height: size,
      decoration: const ShapeDecoration(color: Color(0x8C000000), shape: CircleBorder(side: BorderSide(color: Color(0xFFE5362F)))),
      child: Icon(Icons.add_business_rounded, color: Colors.white, size: size * 0.5),
    ),
  );
}

/// The horn: a round button that sounds while it is pressed (H on the
/// keyboard).
class _HornButton extends StatefulWidget {
  const _HornButton({required this.game, required this.size});
  final DriveGame game;
  final double size;

  @override
  State<_HornButton> createState() => _HornButtonState();
}

class _HornButtonState extends State<_HornButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (_) {
      HapticFeedback.mediumImpact();
      widget.game.horn();
      setState(() => _down = true);
    },
    onPointerUp: (_) => setState(() => _down = false),
    onPointerCancel: (_) => setState(() => _down = false),
    child: AnimatedScale(
      scale: _down ? 0.9 : 1,
      duration: const Duration(milliseconds: 80),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _down ? const Color(0xCCFFC107) : const Color(0x33000000),
          border: Border.all(color: const Color(0xFFFFC107), width: 2),
          boxShadow: _down ? const [BoxShadow(color: Color(0x88FFC107), blurRadius: 16)] : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.campaign_rounded, color: _down ? Colors.black : const Color(0xFFFFC107), size: widget.size * 0.45),
            Text(app.tr('KLAXON', 'HORN'),
                style: TextStyle(fontSize: widget.size * 0.15, fontWeight: FontWeight.w900, color: _down ? Colors.black : Colors.white)),
          ],
        ),
      ),
    ),
  );
}

/// Reacts on touch-down (indicators, gear).
class _Press extends StatelessWidget {
  const _Press({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (_) {
      HapticFeedback.selectionClick();
      onTap();
    },
    child: child,
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton(this.icon, this.tooltip, this.onTap, {this.size = 44});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: const Color(0x40000000),
      shape: const CircleBorder(side: BorderSide(color: Colors.white24)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(width: size, height: size, child: Icon(icon, color: Colors.white, size: size * 0.5)),
      ),
    ),
  );
}

/// Progress of a professional mission (rides, parcels, bus stops).
class _MissionChip extends StatelessWidget {
  const _MissionChip(this.c);
  final CityCourse c;

  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (c.kind) {
      MissionKind.taxi => (Icons.local_taxi, app.tr('Course', 'Ride')),
      MissionKind.delivery => (Icons.inventory_2, app.tr('Colis', 'Parcel')),
      _ => (Icons.directions_bus, app.tr('Arrêt', 'Stop')),
    };
    final total = c.kind == MissionKind.taxi ? c.stops.length ~/ 2 : c.stops.length;
    final cur = c.kind == MissionKind.taxi ? c.stopIndex ~/ 2 + 1 : c.stopIndex + 1;
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xB3080B14),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.amber.withValues(alpha: .7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Colors.amber),
          const SizedBox(width: 5),
          Text(
            '$label $cur/$total',
            style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.amber, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _PenaltyChip extends StatelessWidget {
  const _PenaltyChip(this.penalty);
  final int penalty;

  @override
  Widget build(BuildContext context) {
    final out = penalty > 99;
    final color = out ? Colors.redAccent : (penalty > 0 ? Colors.amber : Colors.greenAccent);
    return Container(
      margin: const EdgeInsets.only(top: 2),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xB3080B14),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: .7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(out ? Icons.block : Icons.report_outlined, size: 16, color: color),
          const SizedBox(width: 5),
          Text(
            '${app.tr('Pénalités', 'Penalties')} ${out ? '×' : penalty}',
            style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// Speed in a round gauge; the arc turns amber then red over the limit.
class _Speedo extends StatelessWidget {
  const _Speedo({required this.kmh, required this.limit, this.size = 84});
  final double kmh;
  final int? limit;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(
      painter: _SpeedoPainter(kmh, limit),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${kmh.round()}', style: TextStyle(fontSize: size * 0.34, fontWeight: FontWeight.w900, height: 1)),
            Text('km/h', style: TextStyle(fontSize: size * 0.13, color: Colors.white60)),
          ],
        ),
      ),
    ),
  );
}

class _SpeedoPainter extends CustomPainter {
  _SpeedoPainter(this.kmh, this.limit);
  final double kmh;
  final int? limit;

  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromCircle(center: s.center(Offset.zero), radius: s.width / 2 - 5);
    const start = math.pi * 0.75, sweep = math.pi * 1.5;
    final max = math.max(60.0, (limit ?? 50) * 1.6);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = Colors.white12;
    c.drawArc(r, start, sweep, false, track);
    final over = limit != null && kmh > limit! + 2;
    final far = limit != null && kmh > limit! + 15;
    final v = (kmh / max).clamp(0.0, 1.0);
    if (v > 0.005) {
      c.drawArc(r, start, sweep * v, false, track..color = far ? Colors.redAccent : (over ? Colors.amber : const Color(0xFF2EE6A6)));
    }
    if (limit != null) {
      final a = start + sweep * (limit! / max).clamp(0.0, 1.0);
      final o = r.center + Offset(math.cos(a), math.sin(a)) * (r.width / 2);
      c.drawCircle(o, 4, Paint()..color = const Color(0xFFD0161B));
    }
  }

  @override
  bool shouldRepaint(_SpeedoPainter old) => old.kmh.round() != kmh.round() || old.limit != limit;
}

class _LimitSign extends StatelessWidget {
  const _LimitSign(this.limit, {required this.over, this.size = 46});
  final int limit;
  final bool over;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white,
      border: Border.all(color: over ? Colors.orange : const Color(0xFFD0161B), width: size * 0.13),
    ),
    child: Text(
      '$limit',
      style: TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: size * 0.35),
    ),
  );
}

/// North-up map around the car: roads, the route, the car.
class _MiniMap extends StatelessWidget {
  const _MiniMap({required this.game, required this.course, required this.size});
  final DriveGame game;
  final CityCourse course;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size / 2),
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xD0202A36),
        border: Border.all(color: Colors.white38, width: 2),
        shape: BoxShape.circle,
      ),
      child: CustomPaint(painter: _MapPainter(game, course)),
    ),
  );
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.g, this.c);
  final DriveGame g;
  final CityCourse c;

  @override
  void paint(Canvas canvas, Size size) {
    const range = 180.0; // metres from centre to edge
    final scale = size.width / 2 / range;
    final centre = Offset(size.width / 2, size.height / 2);
    Offset tp(vm.Vector2 p) => centre + Offset((p.x - g.pos.x) * scale, -(p.y - g.pos.y) * scale);
    final road = Paint()
      ..color = const Color(0xFF8A96A6)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final e in c.map.edgesNear(g.pos, range * 1.2)) {
      road.strokeWidth = math.max(1.5, e.width * scale * 0.9);
      road.color = e.sand ? const Color(0xFF9C8B6C) : const Color(0xFF8A96A6);
      final path = Path()..moveTo(tp(e.pts.first).dx, tp(e.pts.first).dy);
      for (final p in e.pts.skip(1)) {
        final o = tp(p);
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(path, road);
    }
    final route = Paint()
      ..color = const Color(0xFF2EA8FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final line in c.routeLines) {
      final path = Path()..moveTo(tp(line.first).dx, tp(line.first).dy);
      for (final p in line.skip(1)) {
        final o = tp(p);
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(path, route);
    }
    // Destination flag (clamped to the rim).
    var goal = tp(c.map.nodes[c.goalNode]) - centre;
    if (goal.distance > size.width / 2 - 8) goal = goal / goal.distance * (size.width / 2 - 8);
    canvas.drawCircle(centre + goal, 6, Paint()..color = const Color(0xFF00E676));
    // The car.
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.rotate(g.heading);
    canvas.drawPath(
      Path()
        ..moveTo(0, -9)
        ..lineTo(6, 7)
        ..lineTo(0, 3)
        ..lineTo(-6, 7)
        ..close(),
      Paint()..color = Colors.white,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MapPainter old) => true;
}

// ------------------------------------------------------------------ touch

class _TouchControls extends StatelessWidget {
  const _TouchControls({required this.game, this.onRecentre});
  final DriveGame game;

  /// Tilt steering: takes the phone's current angle as "straight".
  final VoidCallback? onRecentre;

  @override
  Widget build(BuildContext context) {
    final g = game;
    final size = MediaQuery.sizeOf(context);
    // Small enough to leave the road visible, big enough for a thumb.
    // ...and narrower still when the screen is too narrow for the whole row
    // (about 380 px of buttons at full size).
    final k = math.min((size.shortestSide / 430).clamp(0.72, 1.0), (size.width - 40) / 390);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Left thumb: steering (buttons, or the phone's tilt), with the
            // switch between the two just above, so the row never overflows.
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!kIsWeb) ...[
                  _Press(
                    onTap: app.toggleTilt,
                    child: Container(
                      height: 34 * k,
                      padding: EdgeInsets.symmetric(horizontal: 10 * k),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(17 * k),
                        color: app.tiltSteer ? const Color(0x664FC3F7) : const Color(0x33000000),
                        border: Border.all(color: Colors.white.withValues(alpha: .3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.screen_rotation_rounded, size: 17 * k, color: Colors.white.withValues(alpha: .85)),
                          SizedBox(width: 5 * k),
                          Text(
                            app.tiltSteer ? app.tr('Flèches', 'Arrows') : app.tr('Inclinaison', 'Tilt'),
                            style: TextStyle(color: Colors.white.withValues(alpha: .85), fontSize: 11.5 * k, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: 8 * k),
                ],
                if (app.tiltSteer && !kIsWeb)
                  _TiltGauge(game: g, size: 70 * k, onTap: onRecentre)
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _HoldButton(icon: Icons.chevron_left_rounded, size: Size(70 * k, 70 * k), onChange: (v) => g.left = v),
                      SizedBox(width: 10 * k),
                      _HoldButton(icon: Icons.chevron_right_rounded, size: Size(70 * k, 70 * k), onChange: (v) => g.right = v),
                    ],
                  ),
              ],
            ),
            const Spacer(),
            // The horn, big and round, within reach of the right thumb.
            _HornButton(game: g, size: 58 * k),
            SizedBox(width: 10 * k),
            // Right thumb: brake and accelerator pedals.
            _HoldButton(
              label: app.tr('FREIN', 'BRAKE'),
              icon: Icons.keyboard_double_arrow_down_rounded,
              color: const Color(0xFFFF7A45),
              size: Size(72 * k, 60 * k),
              onChange: (v) => g.brake = v,
            ),
            SizedBox(width: 10 * k),
            _HoldButton(
              label: app.tr('GAZ', 'GAS'),
              icon: Icons.keyboard_double_arrow_up_rounded,
              color: const Color(0xFF2EE6A6),
              size: Size(68 * k, 92 * k),
              onChange: (v) => g.gas = v,
            ),
          ],
        ),
      ),
    );
  }
}

/// Steering by tilt: a small wheel that turns with the phone.
class _TiltGauge extends StatelessWidget {
  const _TiltGauge({required this.game, required this.size, this.onTap});
  final DriveGame game;
  final double size;

  /// Tap: the current angle becomes "straight".
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
    width: size * 1.6,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: const Color(0x26000000),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: Colors.white.withValues(alpha: .22)),
    ),
    child: Transform.rotate(
      angle: (game.tilt ?? 0) * 0.9,
      child: Icon(Icons.trip_origin_rounded, size: size * 0.7, color: Colors.white.withValues(alpha: .75)),
    ),
  ),
  );
}

/// Held control (steering, pedals): on while a finger is on it.
class _HoldButton extends StatefulWidget {
  const _HoldButton({required this.icon, required this.onChange, required this.size, this.label, this.color = Colors.white});
  final IconData icon;
  final ValueChanged<bool> onChange;
  final Size size;
  final String? label;
  final Color color;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> {
  var _down = false;

  void _set(bool v) {
    if (_down == v) return;
    if (v) HapticFeedback.lightImpact();
    setState(() => _down = v);
    widget.onChange(v);
  }

  @override
  void dispose() {
    if (_down) widget.onChange(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? 0.93 : 1,
        duration: const Duration(milliseconds: 90),
        child: Container(
          width: widget.size.width,
          height: widget.size.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              // Very see-through at rest: the road stays visible behind.
              colors: _down ? [c.withValues(alpha: .6), c.withValues(alpha: .4)] : [const Color(0x26000000), const Color(0x38000000)],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: _down ? .7 : .22), width: 1.2),
            boxShadow: _down ? [BoxShadow(color: c.withValues(alpha: .45), blurRadius: 18)] : null,
          ),
          // Coloured band along the bottom edge (white for steering).
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, 0.9, 0.9, 1],
              colors: [Colors.transparent, Colors.transparent, c.withValues(alpha: .55), c.withValues(alpha: .55)],
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(widget.icon, size: math.min(widget.size.width, widget.size.height) * 0.45, color: _down ? Colors.black : Colors.white.withValues(alpha: .75)),
              if (widget.label != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.label!,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                        color: _down ? Colors.black : Colors.white.withValues(alpha: .75),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}


/// Shown while the car passes a client's billboard: opens the advertiser's
/// WhatsApp, phone or site (or, on the "your ad here" board, the ad form).
class _AdButton extends StatelessWidget {
  const _AdButton({required this.ad});
  final ({String title, String contact, bool invite}) ad;

  static Uri? linkOf(String contact) {
    final c = contact.trim();
    if (c.isEmpty) return null;
    if (c.startsWith('http://') || c.startsWith('https://')) return Uri.tryParse(c);
    if (RegExp(r'^[\w.-]+\.[a-z]{2,}(/.*)?$', caseSensitive: false).hasMatch(c)) return Uri.tryParse('https://$c');
    var digits = c.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 8) return null;
    // Congolese numbers written without the country code.
    if (digits.length == 9 && digits.startsWith('0')) digits = '242$digits';
    return Uri.parse('https://wa.me/$digits');
  }

  @override
  Widget build(BuildContext context) {
    final link = ad.invite ? null : linkOf(ad.contact);
    if (!ad.invite && link == null) return const SizedBox.shrink();
    return Material(
      color: const Color(0xE6101826),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFFFD600), width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          if (ad.invite) {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdsPage()));
          } else {
            launchUrl(link!, mode: LaunchMode.externalApplication);
          }
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(ad.invite ? Icons.campaign_rounded : Icons.chat_rounded, color: const Color(0xFFFFD600), size: 22),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ad.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                      Text(ad.invite ? app.tr('Créer ma publicité', 'Make my ad') : app.tr('Contacter l\'annonceur', 'Contact the advertiser'),
                          style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


/// Shown when the browser has taken the 3D back: the progress is saved,
/// one tap reloads the game.
class _GpuLostNotice extends StatelessWidget {
  const _GpuLostNotice();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xF00B0F1A),
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.refresh_rounded, size: 48, color: Colors.amber),
            const SizedBox(height: 12),
            Text(
              app.tr(
                'L\'affichage 3D a été interrompu par le navigateur (mémoire du téléphone ou de l\'ordinateur). Ta progression est sauvegardée.',
                'The browser interrupted the 3D view (device memory). Your progress is saved.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, height: 1.35),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: reloadPage,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(app.tr('Relancer la 3D', 'Restart the 3D')),
            ),
          ],
        ),
      ),
    ),
  );
}
