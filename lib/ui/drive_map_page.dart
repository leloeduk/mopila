import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../drive/city_exam.dart';
import '../drive/city_map.dart';
import '../drive/drive_game.dart';
import 'city_map_view.dart';
import 'common.dart';
import '../services/sound/sound.dart';
import 'screen_music.dart';
import 'launch.dart' show poiStyle;

/// Opens the big map during a drive. The drive pauses while it is open.
Future<void> openDriveMap(BuildContext context, DriveGame g, CityCourse c) async {
  final wasDriving = g.phase == DrivePhase.driving;
  if (wasDriving) g.togglePause();
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DriveMapPage(game: g, course: c)));
  if (wasDriving && g.phase == DrivePhase.paused) g.togglePause();
}

/// The whole city: streets with their names, places, the route and the car.
/// Pinch to zoom; in free drive, tap a place to drive there.
class DriveMapPage extends StatefulWidget {
  const DriveMapPage({super.key, required this.game, required this.course});
  final DriveGame game;
  final CityCourse course;

  @override
  State<DriveMapPage> createState() => _DriveMapPageState();
}

class _DriveMapPageState extends State<DriveMapPage> {
  final _tc = TransformationController();
  ui.Picture? _picture;
  Size? _size;
  late final MapLabels _labels = MapLabels(widget.course.map);
  Poi? _picked;
  String? _message;
  bool _centred = false;

  CityMap get _map => widget.course.map;
  bool get _free => widget.course.kind == MissionKind.free;

  @override
  void dispose() {
    _picture?.dispose();
    _tc.dispose();
    super.dispose();
  }

  /// Starts zoomed on the car (a whole city is too small to read at once).
  void _centre(MapProjection p, Size size) {
    if (_centred) return;
    _centred = true;
    const zoom = 5.0;
    final o = p.of(widget.game.pos);
    _tc.value = Matrix4.identity()
      ..translateByDouble(size.width / 2 - o.dx * zoom, size.height / 2 - o.dy * zoom, 0, 1)
      ..scaleByDouble(zoom, zoom, 1, 1);
  }

  void _tap(MapProjection p, Offset at) {
    final zoom = _tc.value.getMaxScaleOnAxis();
    Poi? best;
    var bd = 24.0 / zoom;
    for (final q in _map.pois) {
      final d = (p.of(q.pos) - at).distance;
      if (d < bd) {
        bd = d;
        best = q;
      }
    }
    setState(() {
      _message = null;
      _picked = best ?? Poi(_streetAt(p.world(at)) ?? app.tr('Point choisi', 'Chosen point'), 'address', p.world(at));
    });
  }

  String? _streetAt(vm.Vector2 w) => _map.nearestEdge(w, drivableOnly: true, radius: 60)?.edge.name;

  @override
  Widget build(BuildContext context) {
    final c = widget.course;
    final left = c.routeLeft;
    return ScreenMusic(MusicTrack.navigation, child: Scaffold(
      backgroundColor: const Color(0xFF1A1F27),
      appBar: AppBar(
        title: Text(app.tr('Carte — ${c.placeName}', 'Map — ${c.placeName}'), overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: app.tr('Revenir sur la voiture', 'Back to the car'),
            icon: const Icon(Icons.my_location),
            onPressed: () => setState(() => _centred = false),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final p = MapProjection(_map, size);
          if (_picture == null || _size != size) {
            _picture?.dispose();
            _picture = recordPlan(_map, p);
            _size = size;
          }
          _centre(p, size);
          return Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  transformationController: _tc,
                  minScale: 1,
                  maxScale: 60,
                  child: GestureDetector(
                    onTapUp: (d) => _tap(p, d.localPosition),
                    child: CustomPaint(
                      size: size,
                      painter: _DrivePlanPainter(_picture!, p, _labels, _tc, size, widget.game, c, _picked),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: SafeArea(top: false, child: _panel(left)),
              ),
              Positioned(
                right: 8,
                top: 6,
                child: Text(_map.attribution, style: const TextStyle(fontSize: 10, color: Colors.white54)),
              ),
            ],
          );
        },
      ),
    ));
  }

  Widget _panel(double left) {
    final c = widget.course;
    final picked = _picked;
    String km(double m) => m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} km' : '${m.round()} m';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Duo.bg.withValues(alpha: .95),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Duo.line, width: 2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.flag, color: Color(0xFF00E676), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${c.goal.name} · ${km(left)} · ~${(left / 1000 / 30 * 60).ceil().clamp(1, 999)} min',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          if (picked != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(poiStyle(picked.kind).$1, color: poiStyle(picked.kind).$2, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(picked.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
                if (_free)
                  FilledButton.icon(
                    icon: const Icon(Icons.navigation_rounded, size: 18),
                    label: Text(app.tr('Y aller', 'Go')),
                    onPressed: () {
                      if (c.goTo(picked)) {
                        setState(() {
                          _picked = null;
                          _message = app.tr('Nouvel itinéraire tracé.', 'New route set.');
                        });
                      } else {
                        setState(() => _message = app.tr('Aucune route ne mène là.', 'No road leads there.'));
                      }
                    },
                  ),
              ],
            ),
          ],
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_message!, style: const TextStyle(color: Duo.blue, fontWeight: FontWeight.w800)),
            )
          else if (!_free && picked == null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                app.tr("Examen : l'itinéraire est imposé. Touche un lieu pour voir son nom.", 'Test: the route is set. Tap a place to see its name.'),
                style: const TextStyle(color: Duo.sub, fontSize: 12.5),
              ),
            )
          else if (picked == null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                app.tr('Touche un lieu ou une rue pour changer de destination.', 'Tap a place or a street to change destination.'),
                style: const TextStyle(color: Duo.sub, fontSize: 12.5),
              ),
            ),
        ],
      ),
    );
  }
}

class _DrivePlanPainter extends CustomPainter {
  _DrivePlanPainter(this.picture, this.p, this.labels, this.tc, this.size, this.g, this.c, this.picked) : super(repaint: tc);
  final ui.Picture picture;
  final MapProjection p;
  final MapLabels labels;
  final TransformationController tc;
  final Size size;
  final DriveGame g;
  final CityCourse c;
  final Poi? picked;

  @override
  void paint(Canvas canvas, Size _) {
    final zoom = tc.value.getMaxScaleOnAxis();
    final inv = 1 / zoom;
    canvas.drawPicture(picture);
    // Route still to drive.
    final path = Path();
    var first = true;
    for (var i = c.step; i < c.route.length; i++) {
      final s = c.route[i];
      final pts = s.from == s.edge.a ? s.edge.pts : s.edge.pts.reversed;
      for (final q in pts) {
        final o = p.of(q);
        if (first) {
          path.moveTo(o.dx, o.dy);
          first = false;
        } else {
          path.lineTo(o.dx, o.dy);
        }
      }
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(path, line..strokeWidth = 7 * inv..color = Colors.white)
      ..drawPath(path, line..strokeWidth = 4.5 * inv..color = const Color(0xFF2EA8FF));
    labels.paint(canvas, p, zoom, visiblePlanRect(tc, size));
    // Destination and picked place.
    final goal = p.of(c.map.nodes[c.goalNode]);
    canvas
      ..drawCircle(goal, 9 * inv, Paint()..color = Colors.white)
      ..drawCircle(goal, 6.5 * inv, Paint()..color = const Color(0xFF00C853));
    final pk = picked;
    if (pk != null) {
      final o = p.of(pk.pos);
      canvas
        ..drawCircle(o, 10 * inv, Paint()..color = Colors.white)
        ..drawCircle(o, 7 * inv, Paint()..color = const Color(0xFFFF5252));
    }
    // The car, pointing where it drives.
    final car = p.of(g.pos);
    canvas
      ..save()
      ..translate(car.dx, car.dy)
      ..scale(inv)
      ..rotate(g.heading)
      ..drawPath(
        Path()
          ..moveTo(0, -13)
          ..lineTo(9, 10)
          ..lineTo(0, 5)
          ..lineTo(-9, 10)
          ..close(),
        Paint()..color = Colors.white,
      )
      ..drawPath(
        Path()
          ..moveTo(0, -9)
          ..lineTo(6, 7)
          ..lineTo(0, 3)
          ..lineTo(-6, 7)
          ..close(),
        Paint()..color = const Color(0xFF2EA8FF),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_DrivePlanPainter old) => true;
}
