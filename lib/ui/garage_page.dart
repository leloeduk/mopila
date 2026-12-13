import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../drive/player_vehicle.dart';

/// Garage: pick what to drive (driving-school car, moto, bicycle, bus,
/// lorry) and the car's paint. Saved on the device, used by every drive.
class GaragePage extends StatelessWidget {
  const GaragePage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final current = PlayerVehicle.current;
        return Scaffold(
          appBar: AppBar(title: Text(app.tr('Mon véhicule', 'My vehicle'))),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                app.tr('Choisis ce que tu conduis dans les villes.', 'Pick what you drive in the cities.'),
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 12),
              for (final v in PlayerVehicle.all)
                Card(
                  color: v.kind == current.kind ? const Color(0xFF1B3A5C) : null,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: v.kind == current.kind ? const Color(0xFF4FC3F7) : Colors.white12, width: 1.5),
                  ),
                  child: ListTile(
                    leading: Icon(v.icon, size: 34),
                    title: Text(_name(app, v), style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(_about(app, v)),
                    trailing: v.kind == current.kind ? const Icon(Icons.check_circle, color: Color(0xFF4FC3F7)) : null,
                    onTap: () => app.setVehicle(kind: v.kind.name),
                  ),
                ),
              if (current.kind == PlayerVehicleKind.car) ...[
                const SizedBox(height: 18),
                Text(app.tr('Couleur de la voiture', 'Car colour'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (var i = 0; i < PlayerVehicle.colors.length; i++)
                      Tooltip(
                        message: PlayerVehicle.colors[i].$1,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => app.setVehicle(color: i),
                          child: Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: PlayerVehicle.colors[i].$2,
                              shape: BoxShape.circle,
                              border: Border.all(color: app.carColor == i ? Colors.white : Colors.white24, width: app.carColor == i ? 4 : 1.5),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  static String _name(AppState app, PlayerVehicle v) => switch (v.kind) {
    PlayerVehicleKind.car => app.tr('Voiture d\'auto-école', 'Driving-school car'),
    PlayerVehicleKind.moto => app.tr('Moto', 'Motorbike'),
    PlayerVehicleKind.bike => app.tr('Vélo', 'Bicycle'),
    PlayerVehicleKind.bus => app.tr('Bus de ligne', 'Coach'),
    PlayerVehicleKind.truck => app.tr('Poids lourd porte-conteneur', 'Container lorry'),
  };

  static String _about(AppState app, PlayerVehicle v) => switch (v.kind) {
    PlayerVehicleKind.car => app.tr('Permis B, 150 km/h max, couleur au choix', 'Licence B, 150 km/h top, any colour'),
    PlayerVehicleKind.moto => app.tr('Agile, 130 km/h max, casque obligatoire', 'Nimble, 130 km/h top, helmet on'),
    PlayerVehicleKind.bike => app.tr('Doux, 30 km/h max, pense aux autres', 'Gentle, 30 km/h top, mind the others'),
    PlayerVehicleKind.bus => app.tr('12 m de long, larges virages, 95 km/h max', '12 m long, wide turns, 95 km/h top'),
    PlayerVehicleKind.truck => app.tr('16 m de long, lourd, 85 km/h max', '16 m long, heavy, 85 km/h top'),
  };
}
