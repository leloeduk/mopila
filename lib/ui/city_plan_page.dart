import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../drive/city_exam.dart';
import '../drive/city_map.dart';
import '../world/regions.dart';
import 'city_map_view.dart';
import 'common.dart';
import 'launch.dart';
import '../services/sound/sound.dart';
import 'screen_music.dart';

/// 2D plan of a city built from OpenStreetMap: buildings, roads and named
/// places. Pick a place and drive there, or start a mission.
class CityPlanPage extends StatefulWidget {
  const CityPlanPage({super.key, required this.city});
  final CityInfo city;

  @override
  State<CityPlanPage> createState() => _CityPlanPageState();
}

class _CityPlanPageState extends State<CityPlanPage> {
  late final Future<CityMap> _map = loadCityMap(widget.city);
  ui.Picture? _picture;
  Size? _pictureSize;
  final _tc = TransformationController();
  MapLabels? _labels;

  /// Optional start point and destination (a named place or a free point).
  vm.Vector2? _from;
  Poi? _to;

  /// Whether the next tap on the plan sets the start (otherwise the destination).
  bool _pickStart = false;
  List<RouteStep>? _route;
  double _routeLen = 0;
  bool _noRoute = false;

  @override
  void dispose() {
    _picture?.dispose();
    _tc.dispose();
    super.dispose();
  }

  void _setTo(CityMap m, Poi p) {
    _to = p;
    _pickStart = false;
    _computeRoute(m);
  }

  /// Traces the drivable route between the two pins.
  void _computeRoute(CityMap m) {
    _route = null;
    _routeLen = 0;
    _noRoute = false;
    final from = _from, to = _to;
    if (from == null || to == null) return;
    final r = m.route(m.nearestNode(from), m.nearestNode(to.pos));
    if (r == null) {
      _noRoute = true;
      return;
    }
    _route = r;
    _routeLen = r.fold(0.0, (a, s) => a + s.edge.length);
  }

  void _clear() => setState(() {
    _from = null;
    _to = null;
    _route = null;
    _noRoute = false;
    _pickStart = false;
  });

  @override
  Widget build(BuildContext context) {
    return ScreenMusic(MusicTrack.navigation, child: Scaffold(
      backgroundColor: const Color(0xFF1A1F27),
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CountryFlag(widget.city.country, width: 26),
            const SizedBox(width: 10),
            Flexible(child: Text(widget.city.name, overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: app.tr('Chercher un lieu', 'Find a place'),
            icon: const Icon(Icons.search),
            onPressed: () async {
              final m = await _map;
              if (!context.mounted) return;
              final p = await showModalBottomSheet<Poi>(
                context: context,
                isScrollControlled: true,
                builder: (_) => _PlaceSearch(map: m),
              );
              if (p != null) setState(() => _setTo(m, p));
            },
          ),
        ],
      ),
      body: FutureBuilder<CityMap>(
        future: _map,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text(app.tr('Plan indisponible hors connexion.', 'Plan unavailable offline.')));
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final m = snap.data!;
          return LayoutBuilder(
            builder: (context, box) {
              final size = box.biggest;
              final proj = MapProjection(m, size, bottom: 120);
              final labels = _labels ??= MapLabels(m);
              if (_picture == null || _pictureSize != size) {
                _picture?.dispose();
                _picture = recordPlan(m, proj);
                _pictureSize = size;
              }
              return Stack(
                children: [
                  Positioned.fill(
                    child: InteractiveViewer(
                      transformationController: _tc,
                      minScale: 1,
                      maxScale: 14,
                      child: GestureDetector(
                        onTapUp: (d) => _tap(m, proj, d.localPosition),
                        child: CustomPaint(
                          size: size,
                          painter: _PlanPainter(_picture!, m, proj, _to, _from, _route, labels, _tc, size),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Text(m.attribution, style: const TextStyle(fontSize: 10, color: Colors.white54)),
                  ),
                  Positioned(left: 0, right: 0, bottom: 0, child: SafeArea(top: false, child: _actions(context))),
                ],
              );
            },
          );
        },
      ),
    ));
  }

  /// A tap picks the place under the finger, or else the exact spot on the plan.
  void _tap(CityMap m, MapProjection proj, Offset at) {
    final scale = _tc.value.getMaxScaleOnAxis();
    Poi? best;
    var bd = 22.0 / scale;
    for (final p in m.pois) {
      final d = (proj.of(p.pos) - at).distance;
      if (d < bd) {
        bd = d;
        best = p;
      }
    }
    setState(() {
      if (_pickStart) {
        _from = best?.pos ?? proj.world(at);
        _pickStart = false;
        _computeRoute(m);
      } else {
        _setTo(m, best ?? Poi(app.tr('Point choisi', 'Chosen point'), 'address', proj.world(at)));
      }
    });
  }

  Widget _pinChip({required String letter, required Color color, required String text, required bool active, required VoidCallback onTap}) =>
      Expanded(
        child: ChunkyCard(
          onTap: onTap,
          color: active ? color.withValues(alpha: .18) : Duo.card,
          border: active ? color : Duo.line,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: color,
                child: Text(letter, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Colors.white)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              ),
            ],
          ),
        ),
      );

  Widget _actions(BuildContext context) {
    final c = widget.city;
    final to = _to;
    final minutes = (_routeLen / 1000 / 30 * 60).ceil().clamp(1, 999);
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Duo.bg.withValues(alpha: .96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Duo.line, width: 2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _pinChip(
                letter: 'A',
                color: Duo.green,
                text: _from == null ? app.tr('Départ : auto', 'Start: auto') : app.tr('Départ posé', 'Start set'),
                active: _pickStart,
                onTap: () => setState(() => _pickStart = !_pickStart),
              ),
              const SizedBox(width: 8),
              _pinChip(
                letter: 'B',
                color: Duo.red,
                text: to?.name ?? app.tr('Touche la carte', 'Tap the plan'),
                active: !_pickStart,
                onTap: () => setState(() => _pickStart = false),
              ),
              if (_from != null || to != null)
                IconButton(
                  tooltip: app.tr('Effacer', 'Clear'),
                  onPressed: _clear,
                  icon: const Icon(Icons.close_rounded),
                ),
            ],
          ),
          if (_pickStart)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(app.tr('Touche la carte pour placer le départ A.', 'Tap the plan to place the start A.'),
                  style: const TextStyle(color: Duo.green, fontWeight: FontWeight.w800)),
            )
          else if (_route != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${_routeLen >= 1000 ? '${(_routeLen / 1000).toStringAsFixed(1)} km' : '${_routeLen.round()} m'} · ~$minutes min',
                style: const TextStyle(color: Duo.blue, fontWeight: FontWeight.w900, fontSize: 16),
              ),
            )
          else if (_noRoute)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(app.tr('Aucun itinéraire entre ces deux points.', 'No route between these two points.'),
                  style: const TextStyle(color: Duo.orange, fontWeight: FontWeight.w800)),
            )
          else if (to != null && _from == null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(app.tr('Pose un départ A pour tracer l\'itinéraire, ou conduis avec un départ automatique.',
                  'Set a start A to trace the route, or drive with an automatic start.'),
                  style: const TextStyle(color: Duo.sub, fontSize: 12.5)),
            ),
          const SizedBox(height: 10),
          if (to != null)
            ChunkyButton(
              onTap: () => startDrive(
                context,
                Mission(MissionKind.free, city: c, destination: to.name, destPos: to.pos, startPos: _from),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.navigation_rounded),
                  const SizedBox(width: 8),
                  Flexible(child: Text(app.tr('Y ALLER EN VOITURE', 'DRIVE THERE'), overflow: TextOverflow.ellipsis)),
                ],
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (k, icon) in [
                  (MissionKind.free, Icons.directions_car),
                  (MissionKind.exam, Icons.assignment_turned_in),
                  (MissionKind.taxi, Icons.local_taxi),
                  (MissionKind.delivery, Icons.inventory_2),
                  (MissionKind.bus, Icons.directions_bus),
                ])
                  ActionChip(
                    avatar: Icon(icon, size: 18),
                    label: Text(app.t(k.label)),
                    onPressed: () => startDrive(context, Mission(k, city: c)),
                  ),
              ],
            ),
        ],
      ),
    );
  }

}

class _PlanPainter extends CustomPainter {
  _PlanPainter(this.picture, this.m, this.p, this.to, this.from, this.route, this.labels, this.tc, this.size) : super(repaint: tc);
  final ui.Picture picture;
  final CityMap m;
  final MapProjection p;
  final MapLabels labels;
  final TransformationController tc;
  final Size size;
  final Poi? to;
  final vm.Vector2? from;
  final List<RouteStep>? route;

  void _pin(Canvas c, Offset o, Color color, String letter) {
    c.drawCircle(o, 11, Paint()..color = Colors.white);
    c.drawCircle(o, 8.5, Paint()..color = color);
    final tp = TextPainter(
      text: TextSpan(text: letter, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, o - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void paint(Canvas c, Size size) {
    c.drawPicture(picture);
    labels.paint(c, p, tc.value.getMaxScaleOnAxis(), visiblePlanRect(tc, size));
    final r = route;
    if (r != null && r.isNotEmpty) {
      final path = Path();
      var first = true;
      for (final s in r) {
        final pts = s.from == s.edge.a ? s.edge.pts : s.edge.pts.reversed.toList();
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
      c.drawPath(path, line..strokeWidth = 6..color = Colors.white);
      c.drawPath(path, line..strokeWidth = 3.6..color = Duo.blue);
    }
    if (from != null) _pin(c, p.of(from!), Duo.green, 'A');
    if (to != null) _pin(c, p.of(to!.pos), Duo.red, 'B');
  }

  @override
  bool shouldRepaint(_PlanPainter old) =>
      old.to != to || old.from != from || old.route != route || old.picture != picture || old.labels != labels;
}

class _PlaceSearch extends StatefulWidget {
  const _PlaceSearch({required this.map});
  final CityMap map;

  @override
  State<_PlaceSearch> createState() => _PlaceSearchState();
}

class _PlaceSearchState extends State<_PlaceSearch> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = widget.map.pois.where((p) => q.isEmpty || p.name.toLowerCase().contains(q)).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8 + MediaQuery.viewInsetsOf(context).bottom * 0),
            child: TextField(
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: app.tr('Hôpital, école, banque, marché…', 'Hospital, school, bank, market…'),
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(child: Text(app.tr('Aucun lieu trouvé', 'No place found')))
                : ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final p = list[i];
                      final (icon, color) = poiStyle(p.kind);
                      return ListTile(
                        leading: Icon(icon, color: color),
                        title: Text(p.name),
                        onTap: () => Navigator.of(context).pop(p),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
