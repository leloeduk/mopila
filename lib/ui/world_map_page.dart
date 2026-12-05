import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../drive/city_exam.dart';
import '../world/geo_data.dart';
import '../world/regions.dart';
import 'city_plan_page.dart';
import 'common.dart';
import 'launch.dart';
import 'trips_page.dart';

/// Map of Congo-Brazzaville and DR Congo: cities (3D ones highlighted) and
/// the national roads. Tap a city to choose it, open its plan or drive.
class WorldMapPage extends StatefulWidget {
  const WorldMapPage({super.key});

  @override
  State<WorldMapPage> createState() => _WorldMapPageState();
}

class _WorldMapPageState extends State<WorldMapPage> {
  CityInfo? _sel;
  final _tc = TransformationController();

  @override
  void initState() {
    super.initState();
    _sel = app.city;
  }

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A1424),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0F1A),
        title: Text(app.tr('Carte : Congo et RDC', 'Map: Congo and DRC')),
        actions: [
          IconButton(
            tooltip: app.tr('Routes nationales', 'National roads'),
            icon: const Icon(Icons.alt_route),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TripsPage())),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          final proj = _Projection(box.biggest);
          return Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  transformationController: _tc,
                  minScale: 1,
                  maxScale: 8,
                  child: GestureDetector(
                    onTapUp: (d) => _tap(proj, d.localPosition),
                    child: CustomPaint(size: box.biggest, painter: _WorldPainter(proj, _sel, app.lang)),
                  ),
                ),
              ),
              Positioned(left: 12, top: 10, child: _Legend()),
              if (_sel != null)
                Positioned(left: 0, right: 0, bottom: 0, child: SafeArea(top: false, child: _CityCard(city: _sel!, onChanged: () => setState(() {})))),
            ],
          );
        },
      ),
    );
  }

  void _tap(_Projection proj, Offset at) {
    final scale = _tc.value.getMaxScaleOnAxis();
    CityInfo? best;
    var bd = 26.0 / scale;
    for (final c in cities) {
      final d = (proj.of(c.lon, c.lat) - at).distance;
      if (d < bd) {
        bd = d;
        best = c;
      }
    }
    setState(() => _sel = best);
  }
}

class _Projection {
  _Projection(Size size) {
    const lon0 = 8.6, lon1 = 31.6, lat0 = -13.8, lat1 = 5.6;
    final kx = math.cos(4 * math.pi / 180);
    final w = (lon1 - lon0) * kx, h = lat1 - lat0;
    scale = math.min(size.width / w, size.height / h) * 0.96;
    origin = Offset((size.width - w * scale) / 2, (size.height - h * scale) / 2 - 40);
    _kx = kx;
    _lon0 = lon0;
    _lat1 = lat1;
  }
  late final double scale, _kx, _lon0, _lat1;
  late final Offset origin;

  Offset of(double lon, double lat) => origin + Offset((lon - _lon0) * _kx * scale, (_lat1 - lat) * scale);
}

class _WorldPainter extends CustomPainter {
  _WorldPainter(this.p, this.sel, this.lang);
  final _Projection p;
  final CityInfo? sel;
  final Lang lang;

  @override
  void paint(Canvas c, Size size) {
    Path poly(List<double> flat) {
      final path = Path();
      for (var i = 0; i + 1 < flat.length; i += 2) {
        final o = p.of(flat[i], flat[i + 1]);
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      return path..close();
    }

    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white24;
    for (final e in countryOutlines.entries) {
      final k = e.key.split('_').first;
      final fill = switch (k) {
        'COG' => const Color(0xFF1B4D33),
        'COD' => const Color(0xFF173E66),
        _ => const Color(0xFF1C2333),
      };
      final path = poly(e.value);
      c.drawPath(path, Paint()..color = fill);
      c.drawPath(path, border..color = k == 'COG' || k == 'COD' ? Colors.white54 : Colors.white12);
    }
    // Country names.
    for (final (name, lon, lat) in [
      ('CONGO', 14.6, -0.4),
      (lang == Lang.fr ? 'RD CONGO' : 'DR CONGO', 23.5, -2.6),
      ('GABON', 11.6, -0.9),
      ('ANGOLA', 17.5, -11.8),
    ]) {
      _text(c, name, p.of(lon, lat), 12, Colors.white38, bold: true, spacing: 3);
    }
    // National roads.
    final road = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final cor in corridors) {
      for (var i = 0; i + 1 < cor.stops.length; i++) {
        final a = cor.stops[i], b = cor.stops[i + 1];
        final done = AppState.instance.tripDone(cor.id, i);
        road.color = done ? const Color(0xFF00E676) : const Color(0xFFFFC107);
        c.drawLine(p.of(a.lon, a.lat), p.of(b.lon, b.lat), road);
      }
    }
    // Cities.
    for (final city in cities) {
      final o = p.of(city.lon, city.lat);
      final selected = identical(city, sel);
      if (city.hasMap) {
        c.drawCircle(o, selected ? 11 : 8, Paint()..color = const Color(0x55FFD600));
        c.drawCircle(o, 5, Paint()..color = const Color(0xFFFFD600));
      } else {
        c.drawCircle(o, 3.5, Paint()..color = Colors.white70);
      }
      if (selected) {
        c.drawCircle(
          o,
          14,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = Colors.white,
        );
      }
      if (city.hasMap || city.capital || selected) {
        // Brazzaville and Kinshasa face each other across the river: one
        // label above, one below; Kinkala to the left.
        final off = switch (city.id) {
          'kinshasa' || 'matadi' => const Offset(0, 18),
          'kinkala' => const Offset(-34, 0),
          'pointe_noire' => const Offset(-6, 16),
          _ => const Offset(0, -18),
        };
        _text(c, city.name, o + off, city.hasMap ? 12.5 : 11, Colors.white, bold: city.hasMap);
      }
    }
  }

  void _text(Canvas c, String s, Offset at, double size, Color color, {bool bold = false, double spacing = 0}) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontSize: size,
          color: color,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
          letterSpacing: spacing,
          shadows: const [Shadow(blurRadius: 4, color: Colors.black)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_WorldPainter old) => old.sel != sel || old.lang != lang;
}

class _Legend extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(color: const Color(0xCC0B0F1A), borderRadius: BorderRadius.circular(12)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _row(const Icon(Icons.circle, size: 12, color: Color(0xFFFFD600)), app.tr('Ville en 3D', '3D city')),
        _row(const Icon(Icons.circle, size: 8, color: Colors.white70), app.tr('Bientôt', 'Coming soon')),
        _row(Container(width: 14, height: 3, color: const Color(0xFFFFC107)), app.tr('Route nationale', 'National road')),
        _row(Container(width: 14, height: 3, color: const Color(0xFF00E676)), app.tr('Étape faite', 'Leg done')),
      ],
    ),
  );

  Widget _row(Widget w, String t) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [SizedBox(width: 16, child: Center(child: w)), const SizedBox(width: 6), Text(t, style: const TextStyle(fontSize: 12))],
    ),
  );
}

class _CityCard extends StatelessWidget {
  const _CityCard({required this.city, required this.onChanged});
  final CityInfo city;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final current = app.cityId == city.id;
    final roads = corridors.where((c) => c.stops.any((s) => s.name == city.name)).toList();
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(16),
      constraints: const BoxConstraints(maxWidth: 560),
      decoration: BoxDecoration(
        color: const Color(0xF2131A2B),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 18)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CountryFlag(city.country, width: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Text(city.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              ),
              if (city.hasMap)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: const Color(0x33FFD600), borderRadius: BorderRadius.circular(99)),
                  child: Text(app.tr('3D', '3D'), style: const TextStyle(color: Color(0xFFFFD600), fontWeight: FontWeight.w900)),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text('${app.t(city.country.name)} · ${app.t(city.blurb)}', style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 12),
          if (city.hasMap)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => startDrive(context, Mission(MissionKind.free, city: city)),
                  icon: const Icon(Icons.directions_car),
                  label: Text(app.tr('Conduire ici', 'Drive here')),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CityPlanPage(city: city))),
                  icon: const Icon(Icons.map_outlined),
                  label: Text(app.tr('Plan de la ville', 'City plan')),
                ),
                OutlinedButton.icon(
                  onPressed: current
                      ? null
                      : () {
                          app.setCity(city.id);
                          onChanged();
                        },
                  icon: Icon(current ? Icons.check : Icons.push_pin_outlined),
                  label: Text(current ? app.tr('Ma ville', 'My city') : app.tr('Choisir', 'Choose')),
                ),
              ],
            )
          else
            Text(
              app.tr('Cette ville arrivera bientôt en 3D.', 'This city is coming soon in 3D.'),
              style: const TextStyle(color: Colors.white54),
            ),
          if (roads.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final r in roads)
                  ActionChip(
                    avatar: const Icon(Icons.alt_route, size: 18),
                    label: Text(app.t(r.name)),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TripsPage(focus: r.id))),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
