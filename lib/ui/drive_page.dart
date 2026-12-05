import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart' hide Material;
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../drive/city_exam.dart';
import '../drive/drive_game.dart';
import 'common.dart';
import 'competition_page.dart';
import 'music_page.dart';
import 'sound_settings.dart';
import '../services/music/music.dart';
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

  @override
  void initState() {
    super.initState();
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
    } else if (press && (k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.keyP)) {
      g.togglePause();
    } else if (press && k == LogicalKeyboardKey.enter) {
      if (g.phase == DrivePhase.briefing) g.begin();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text('${app.tr('Erreur de chargement', 'Loading error')} :\n$_error')),
      );
    }
    if (_game.phase == DrivePhase.loading) {
      return Scaffold(
        backgroundColor: const Color(0xFF0B0F1A),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CountryFlag(app.country, width: 60),
              const SizedBox(height: 16),
              Text(app.t(widget.course.title), style: const TextStyle(fontSize: 20)),
              const SizedBox(height: 16),
              const CircularProgressIndicator(),
              const SizedBox(height: 10),
              Text(app.tr('Préparation de la scène 3D…', 'Building the 3D scene…'), style: const TextStyle(color: Colors.white54)),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: Listener(
        // Browsers unlock audio on the first touch.
        onPointerDown: (_) => Sound.instance.unlock(),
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
                SceneView(_game.scene, onTick: (_, dt) => _game.tick(dt)),
                ListenableBuilder(listenable: _game, builder: (context, _) => _overlay()),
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
            _TouchControls(game: g),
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
      '↑ accélérer · ↓/Espace freiner · ← → tourner · R marche arrière\n'
          'J / L clignotant gauche / droit · K warnings · H klaxon · M musique · C caméra (dont vue aérienne) · Échap pause',
      '↑ accelerate · ↓/Space brake · ← → steer · R reverse\n'
          'J / L left / right indicator · K hazards · H horn · M music · C camera · Esc pause',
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
    final wide = MediaQuery.sizeOf(context).width > 700;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Stack(
          children: [
            // Guidance banner.
            if (guide != null)
              Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 420 : MediaQuery.sizeOf(context).width - 140),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xF0175BB0), Color(0xF00B2E5C)]),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white24),
                      boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 12, offset: Offset(0, 4))],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                          child: Icon(
                            switch (guide.turn) {
                              1 => Icons.turn_right,
                              -1 => Icons.turn_left,
                              2 => Icons.roundabout_right,
                              3 => Icons.flag,
                              4 => Icons.u_turn_left,
                              _ => Icons.straight,
                            },
                            size: 40,
                            color: const Color(0xFF0B2E5C),
                          ),
                        ),
                        const SizedBox(width: 10),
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
                                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                                ),
                              Text(guide.text, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                              if (guide.street != null) Text(guide.street!, style: const TextStyle(fontSize: 12.5, color: Colors.white70)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            // Top-right: mini-map and buttons.
            Align(
              alignment: Alignment.topRight,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListenableBuilder(
                        listenable: MusicPlayer.instance,
                        builder: (context, _) => _RoundButton(
                          MusicPlayer.instance.playing ? Icons.music_note : Icons.music_off_outlined,
                          app.tr('Musique (M)', 'Music (M)'),
                          () => showMusicSheet(context),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _RoundButton(Icons.videocam_outlined, app.tr('Caméra (C)', 'Camera (C)'), g.toggleCamera),
                      const SizedBox(width: 8),
                      _RoundButton(Icons.pause_rounded, app.tr('Pause', 'Pause'), g.togglePause),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (course is CityCourse)
                    _MiniMap(
                      game: g,
                      course: course as CityCourse,
                      size: math.min(wide ? 190.0 : 120.0, MediaQuery.sizeOf(context).height * 0.27),
                    ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    alignment: WrapAlignment.end,
                    children: [
                      if (!g.practice) _PenaltyChip(g.penalty),
                      if (course is CityCourse && (course as CityCourse).kind.pro) _MissionChip(course as CityCourse),
                    ],
                  ),
                  if (course is CityCourse && (course as CityCourse).mission.leg == null)
                    const Text(
                      '© OpenStreetMap',
                      style: TextStyle(fontSize: 10, color: Colors.white60, shadows: _shadow),
                    ),
                ],
              ),
            ),
            // Bottom centre: speed, limit, gear, indicators.
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xB3080B14),
                  borderRadius: BorderRadius.circular(60),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.arrow_left_rounded,
                      size: 40,
                      color: (g.indicator < 0 || g.hazards) && blink ? Colors.greenAccent : Colors.white24,
                    ),
                    if (limit != null) ...[_LimitSign(limit, over: g.kmh > limit + 2), const SizedBox(width: 8)],
                    _Speedo(kmh: g.kmh, limit: limit),
                    const SizedBox(width: 8),
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: g.reverse ? Colors.orange : Colors.white10, borderRadius: BorderRadius.circular(10)),
                      child: Text(
                        g.reverse ? 'R' : 'D',
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: g.reverse ? Colors.black : Colors.white),
                      ),
                    ),
                    Icon(
                      Icons.arrow_right_rounded,
                      size: 40,
                      color: (g.indicator > 0 || g.hazards) && blink ? Colors.greenAccent : Colors.white24,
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

class _RoundButton extends StatelessWidget {
  const _RoundButton(this.icon, this.tooltip, this.onTap);
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: const Color(0xB3080B14),
      shape: const CircleBorder(side: BorderSide(color: Colors.white24)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(width: 48, height: 48, child: Icon(icon, color: Colors.white)),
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
  const _Speedo({required this.kmh, required this.limit});
  final double kmh;
  final int? limit;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 84,
    height: 84,
    child: CustomPaint(
      painter: _SpeedoPainter(kmh, limit),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${kmh.round()}', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, height: 1)),
            const Text('km/h', style: TextStyle(fontSize: 11, color: Colors.white60)),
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
  const _LimitSign(this.limit, {required this.over});
  final int limit;
  final bool over;

  @override
  Widget build(BuildContext context) => Container(
    width: 46,
    height: 46,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white,
      border: Border.all(color: over ? Colors.orange : const Color(0xFFD0161B), width: 6),
    ),
    child: Text(
      '$limit',
      style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 16),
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
  const _TouchControls({required this.game});
  final DriveGame game;

  @override
  Widget build(BuildContext context) {
    final g = game;
    // Scale the controls so both thumbs fit side by side on narrow phones.
    final k = ((MediaQuery.sizeOf(context).width - 40) / 400).clamp(0.7, 1.0);
    return SafeArea(
      child: Padding(
        // Wide screens: pedals sit beside the speed cluster; narrow: above it.
        padding: EdgeInsets.fromLTRB(14, 14, 14, MediaQuery.sizeOf(context).width > 640 ? 14 : 108),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Left thumb: blinkers above, steering below.
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _TapButton(icon: Icons.turn_left, active: g.indicator < 0, color: Colors.greenAccent, onTap: () => g.setIndicator(-1)),
                    const SizedBox(width: 10),
                    _TapButton(icon: Icons.turn_right, active: g.indicator > 0, color: Colors.greenAccent, onTap: () => g.setIndicator(1)),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _HoldButton(icon: Icons.chevron_left_rounded, size: Size(84 * k, 84 * k), onChange: (v) => g.left = v),
                    const SizedBox(width: 12),
                    _HoldButton(icon: Icons.chevron_right_rounded, size: Size(84 * k, 84 * k), onChange: (v) => g.right = v),
                  ],
                ),
              ],
            ),
            const Spacer(),
            // Right thumb: gear above, brake and accelerator pedals.
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _TapButton(icon: Icons.campaign, active: false, color: Colors.amber, onTap: g.horn),
                    const SizedBox(width: 10),
                    _TapButton(label: g.reverse ? 'R' : 'D', active: g.reverse, color: Colors.orange, onTap: g.toggleReverse),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _HoldButton(
                      label: app.tr('FREIN', 'BRAKE'),
                      icon: Icons.keyboard_double_arrow_down_rounded,
                      color: const Color(0xFFFF7A45),
                      size: Size(92 * k, 74 * k),
                      onChange: (v) => g.brake = v,
                    ),
                    const SizedBox(width: 12),
                    _HoldButton(
                      label: app.tr('ACCÉLÉRER', 'GAS'),
                      icon: Icons.keyboard_double_arrow_up_rounded,
                      color: const Color(0xFF2EE6A6),
                      size: Size(88 * k, 116 * k),
                      onChange: (v) => g.gas = v,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Toggle button (blinkers, gear): reacts on touch-down.
class _TapButton extends StatelessWidget {
  const _TapButton({this.label, this.icon, required this.active, required this.color, required this.onTap});
  final String? label;
  final IconData? icon;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) {
      HapticFeedback.selectionClick();
      onTap();
    },
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: 64,
      height: 50,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: active ? color.withValues(alpha: 0.85) : const Color(0x99080B14),
        border: Border.all(color: color.withValues(alpha: active ? 1 : 0.55), width: 2),
        boxShadow: active ? [BoxShadow(color: color.withValues(alpha: .5), blurRadius: 14)] : null,
      ),
      child: icon != null
          ? Icon(icon, size: 28, color: active ? Colors.black : Colors.white)
          : Text(
              label!,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: active ? Colors.black : Colors.white),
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
              colors: _down ? [c.withValues(alpha: .85), c.withValues(alpha: .55)] : [const Color(0xB31A2133), const Color(0xB3080B14)],
            ),
            border: Border.all(color: c.withValues(alpha: _down ? 1 : .5), width: 2),
            boxShadow: _down ? [BoxShadow(color: c.withValues(alpha: .45), blurRadius: 18)] : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(widget.icon, size: 38, color: _down ? Colors.black : Colors.white),
              if (widget.label != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.label!,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                        color: _down ? Colors.black : Colors.white,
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
