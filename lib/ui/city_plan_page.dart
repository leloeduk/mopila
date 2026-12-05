import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../drive/city_exam.dart';
import '../drive/city_map.dart';
import '../world/regions.dart';
import 'common.dart';
import 'launch.dart';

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
  Poi? _sel;
  final _tc = TransformationController();

  @override
  void dispose() {
    _picture?.dispose();
    _tc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1F27),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0F1A),
        title: Row(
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
                backgroundColor: const Color(0xFF131A2B),
                builder: (_) => _PlaceSearch(map: m),
              );
              if (p != null) setState(() => _sel = p);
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
              final proj = _PlanProjection(m, size);
              if (_picture == null || _pictureSize != size) {
                _picture?.dispose();
                _picture = _record(m, proj, size);
                _pictureSize = size;
              }
              return Stack(
                children: [
                  Positioned.fill(
                    child: InteractiveViewer(
                      transformationController: _tc,
                      minScale: 1,
                      maxScale: 12,
                      child: GestureDetector(
                        onTapUp: (d) => _tap(m, proj, d.localPosition),
                        child: CustomPaint(size: size, painter: _PlanPainter(_picture!, m, proj, _sel)),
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
    );
  }

  void _tap(CityMap m, _PlanProjection proj, Offset at) {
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
    setState(() => _sel = best);
  }

  Widget _actions(BuildContext context) {
    final c = widget.city;
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xF2131A2B),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 16)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_sel != null) ...[
            Row(
              children: [
                Icon(poiStyle(_sel!.kind).$1, color: poiStyle(_sel!.kind).$2),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(_sel!.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                ),
                IconButton(onPressed: () => setState(() => _sel = null), icon: const Icon(Icons.close)),
              ],
            ),
            FilledButton.icon(
              onPressed: () => startDrive(context, Mission(MissionKind.free, city: c, destination: _sel!.name)),
              icon: const Icon(Icons.navigation),
              label: Text(app.tr('Y aller en voiture (GPS)', 'Drive there (GPS)')),
            ),
          ] else ...[
            Text(
              app.tr('Touchez un lieu sur le plan, ou lancez :', 'Tap a place on the plan, or start:'),
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 8),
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
        ],
      ),
    );
  }

  /// The static plan (areas, roads, buildings) recorded once.
  ui.Picture _record(CityMap m, _PlanProjection p, Size size) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    Path poly(List<vm.Vector2> ring) {
      final path = Path();
      for (var i = 0; i < ring.length; i++) {
        final o = p.of(ring[i]);
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      return path..close();
    }

    if (m.sea != null) c.drawPath(poly(m.sea!.ring), Paint()..color = const Color(0xFF1E4F7A));
    for (final a in m.areas) {
      final color = switch (a.kind) {
        'water' || 'pool' => const Color(0xFF1E4F7A),
        'park' || 'grass' || 'pitch' => const Color(0xFF2A4A2C),
        'sand' => const Color(0xFF5A5040),
        _ => const Color(0xFF262C36),
      };
      c.drawPath(poly(a.ring), Paint()..color = color);
    }
    final bPaint = Paint()..color = const Color(0xFF3B4250);
    for (final b in m.buildings) {
      c.drawPath(poly(b.ring), bPaint);
    }
    final road = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final rankPass in [0, 1, 2, 3, 4, 5]) {
      for (final e in m.edges) {
        if (e.rank != rankPass) continue;
        road
          ..strokeWidth = math.max(0.8, e.width * p.scale)
          ..color = e.sand
              ? const Color(0xFF8A7A5C)
              : (e.rank >= 3 ? const Color(0xFFF2C94C) : (e.rank >= 1 ? const Color(0xFFD9DEE6) : const Color(0xFF8D96A3)));
        final path = Path()..moveTo(p.of(e.pts.first).dx, p.of(e.pts.first).dy);
        for (final q in e.pts.skip(1)) {
          final o = p.of(q);
          path.lineTo(o.dx, o.dy);
        }
        c.drawPath(path, road);
      }
    }
    return rec.endRecording();
  }
}

class _PlanProjection {
  _PlanProjection(CityMap m, Size size) {
    final w = m.boundsMax.x - m.boundsMin.x, h = m.boundsMax.y - m.boundsMin.y;
    scale = math.min(size.width / w, (size.height - 120) / h);
    origin = Offset((size.width - w * scale) / 2, (size.height - 120 - h * scale) / 2);
    _min = m.boundsMin;
    _maxY = m.boundsMax.y;
  }
  late final double scale, _maxY;
  late final vm.Vector2 _min;
  late final Offset origin;

  Offset of(vm.Vector2 v) => origin + Offset((v.x - _min.x) * scale, (_maxY - v.y) * scale);
}

class _PlanPainter extends CustomPainter {
  _PlanPainter(this.picture, this.m, this.p, this.sel);
  final ui.Picture picture;
  final CityMap m;
  final _PlanProjection p;
  final Poi? sel;

  @override
  void paint(Canvas c, Size size) {
    c.drawPicture(picture);
    for (final poi in m.pois) {
      final (_, color) = poiStyle(poi.kind);
      final o = p.of(poi.pos);
      c.drawCircle(o, 3.2, Paint()..color = color);
    }
    if (sel != null) {
      final o = p.of(sel!.pos);
      c.drawCircle(o, 9, Paint()..color = const Color(0x6600E676));
      c.drawCircle(o, 4.5, Paint()..color = const Color(0xFF00E676));
    }
  }

  @override
  bool shouldRepaint(_PlanPainter old) => old.sel != sel || old.picture != picture;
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
