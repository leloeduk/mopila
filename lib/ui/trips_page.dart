import 'package:material_ui/material_ui.dart';

import '../world/regions.dart';
import '../world/road_trip.dart';
import 'common.dart';
import 'launch.dart';
import '../services/sound/sound.dart';
import 'screen_music.dart';

/// National roads of both Congos, driven leg by leg (town to town).
class TripsPage extends StatelessWidget {
  const TripsPage({super.key, this.focus});

  /// Corridor to show first.
  final String? focus;

  @override
  Widget build(BuildContext context) {
    final list = [...corridors]..sort((a, b) => (a.id == focus ? 0 : 1).compareTo(b.id == focus ? 0 : 1));
    return ScreenMusic(MusicTrack.missionSelection, child: Scaffold(
      backgroundColor: const Color(0xFF0B0F1A),
      appBar: AppBar(backgroundColor: const Color(0xFF0B0F1A), title: Text(app.tr('Voyager : routes nationales', 'Road trips'))),
      body: ListenableBuilder(
        listenable: app,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Text(
              app.tr(
                'Roulez de ville en ville sur les vraies routes nationales : villages, forêt du Mayombe, camions et limitations hors agglomération. '
                    'Les distances sont raccourcies pour qu\'une étape dure quelques minutes.',
                'Drive town to town on the real national roads: villages, Mayombe forest, trucks and rural speed limits. '
                    'Distances are shortened so a leg takes a few minutes.',
              ),
              style: const TextStyle(color: Colors.white70, height: 1.4),
            ),
            const SizedBox(height: 16),
            for (final c in list) _CorridorCard(c),
          ],
        ),
      ),
    ));
  }
}

class _CorridorCard extends StatelessWidget {
  const _CorridorCard(this.c);
  final Corridor c;

  @override
  Widget build(BuildContext context) {
    final done = List.generate(c.stops.length - 1, (i) => app.tripDone(c.id, i));
    final next = done.indexOf(false);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF131A2B),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: [
                CountryFlag(c.country, width: 30),
                const SizedBox(width: 10),
                Expanded(child: Text(app.t(c.name), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
                Text('${done.where((d) => d).length}/${done.length}', style: const TextStyle(color: Colors.white60)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              '${c.totalKm.round()} km · ${c.stops.length - 1} ${app.tr('étapes', 'legs')}',
              style: const TextStyle(color: Colors.white54, fontSize: 13),
            ),
          ),
          const SizedBox(height: 6),
          for (var i = 0; i + 1 < c.stops.length; i++)
            ListTile(
              dense: true,
              leading: CircleAvatar(
                radius: 15,
                backgroundColor: done[i] ? const Color(0xFF00C853) : (i == next ? brandBlue : Colors.white10),
                child: done[i]
                    ? const Icon(Icons.check, size: 18, color: Colors.white)
                    : Text('${i + 1}', style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white)),
              ),
              title: Text('${c.stops[i].name} → ${c.stops[i + 1].name}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                '${c.legKm(i).round()} km${c.stops[i + 1].forest ? app.tr(' · forêt', ' · forest') : ''} · '
                '${app.tr('≈', '≈')}${(TripLeg(c, i).length / 1000).toStringAsFixed(1)} km ${app.tr('en jeu', 'in game')}',
              ),
              trailing: FilledButton.tonal(
                onPressed: () => startTrip(context, c, i),
                child: Text(done[i] ? app.tr('Rejouer', 'Replay') : app.tr('Rouler', 'Drive')),
              ),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
