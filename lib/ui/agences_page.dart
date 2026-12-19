import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../app_state.dart';
import '../drive/city_exam.dart';
import '../services/agences.dart';
import '../world/regions.dart';
import 'common.dart';
import 'launch.dart';

/// A company's bus station ("agence") and where OpenStreetMap puts it.
class _Agence {
  const _Agence({
    required this.brand,
    required this.city,
    required this.cityId,
    required this.line,
    required this.poi,
    required this.pos,
    required this.color,
    required this.agency,
  });

  final String brand, city, cityId, line;

  /// The company's bus you drive there ('ocean' or 'nzoko').
  final String agency;

  /// Name of the place on the city map, as OpenStreetMap has it.
  final String poi;
  final vm.Vector2 pos;
  final Color color;
}

/// The agences of the two coach companies. Ocean du Nord's agency in
/// Pointe-Noire is OSM node 5558733323; its Brazzaville buses stop at the bus
/// station by the CFCO railway station (the only one the map knows).
final _agences = <_Agence>[
  _Agence(
    brand: 'Ocean du Nord',
    city: 'Pointe-Noire',
    cityId: 'pointe_noire',
    line: 'Gare routière : départ et arrivée des bus pour Brazzaville.',
    poi: 'Agence océan du nord',
    pos: vm.Vector2(2699.8, -1024.3),
    color: Color(0xFF2D9A5B),
    agency: 'ocean',
  ),
  _Agence(
    brand: 'Ocean du Nord',
    city: 'Brazzaville',
    cityId: 'brazzaville',
    line: 'Arrêt des bus, à côté de la gare CFCO.',
    poi: 'Gare CFCO',
    pos: vm.Vector2(474.2, -215.2),
    color: Color(0xFF2D9A5B),
    agency: 'ocean',
  ),
];

/// Stations an administrator placed in the 3D cities ([AgenceService]).
List<_Agence> _placed() => [
  for (final p in AgenceService.instance.all)
    _Agence(
      brand: p.brand.label,
      city: cityById(p.cityId).name,
      cityId: p.cityId,
      line: 'Agence placée sur la carte par l\'équipe Mopila.',
      poi: p.brand.label,
      pos: p.at,
      color: Color(p.brand.color),
      agency: p.brand.name,
    ),
];

/// The companies' stations, each with a button that drives you to the front
/// of the building at the wheel of the company's bus: it starts on the
/// street a few hundred metres away,
/// in free driving.
class AgencesPage extends StatelessWidget {
  const AgencesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    return Scaffold(
      appBar: AppBar(title: Text(app.tr('Agences de bus', 'Bus agencies'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                app.tr(
                  'Les gares des compagnies, là où OpenStreetMap les place. '
                      '« Y aller » te dépose sur la rue à côté : tu arrives devant la façade.',
                  'The companies\' stations, where OpenStreetMap puts them. '
                      '"Go" drops you on the street beside it: you arrive at the front.',
                ),
                style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.35),
              ),
              const SizedBox(height: 16),
              ListenableBuilder(
                listenable: AgenceService.instance,
                builder: (context, _) => Column(
                  children: [
                    for (final a in [..._agences, ..._placed()]) _AgenceCard(agence: a, app: app),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Duo.card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Duo.line, width: 2),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, color: Duo.yellow),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        app.tr(
                          app.isAdmin
                              ? 'Admin : pour poser une agence absente de la carte (Gare Nzoko…), conduis jusqu\'à son emplacement réel, '
                                  'arrête-toi et touche le bouton agence en haut à droite. Elle est posée à droite de la voiture, pour tous les joueurs.'
                              : 'D\'autres agences (Gare Nzoko…) apparaîtront ici dès qu\'elles seront placées sur la carte.',
                          app.isAdmin
                              ? 'Admin: to place an agency missing from the map (Nzoko station…), drive to its real spot, '
                                  'stop and tap the agency button at the top right. It is placed on the right of the car, for every player.'
                              : 'More agencies (Nzoko station…) will show here once they are placed on the map.',
                        ),
                        style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.3),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AgenceCard extends StatelessWidget {
  const _AgenceCard({required this.agence, required this.app});

  final _Agence agence;
  final AppState app;

  void _go(BuildContext context) {
    // Start a few hundred metres up the road: the mission puts the car on the
    // nearest street, then the arrows lead to the station.
    final start = agence.pos + vm.Vector2(0, 260);
    startDrive(
      context,
      Mission(
        MissionKind.free,
        city: cityById(agence.cityId),
        destination: agence.poi,
        destPos: agence.pos,
        startPos: start,
        // You arrive at a coach station at the wheel of the company's bus.
        vehicleKind: 'bus',
        busAgency: agence.agency,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Duo.card,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Duo.line, width: 2),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: agence.color.withValues(alpha: .2), shape: BoxShape.circle),
              child: Icon(Icons.directions_bus_rounded, color: agence.color, size: 26),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(agence.brand, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(agence.city, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(agence.line, style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.3)),
        const SizedBox(height: 12),
        ChunkyButton(
          height: 46,
          color: agence.color,
          onTap: () => _go(context),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.navigation_rounded, size: 18),
              const SizedBox(width: 8),
              Text(app.tr('Y ALLER EN VOITURE', 'DRIVE THERE'), style: const TextStyle(fontWeight: FontWeight.w900)),
            ],
          ),
        ),
      ],
    ),
  );
}
