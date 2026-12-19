import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../drive/player_vehicle.dart';
import '../services/sound/sound.dart';
import 'common.dart';

/// Garage: pick what to drive (driving-school car, moto, bicycle, bus,
/// lorry) and the car's paint. Saved on the device, used by every drive.
/// Each vehicle shows its licence, its top speed, its pull and its size.
class GaragePage extends StatelessWidget {
  const GaragePage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final current = PlayerVehicle.current;
        final wide = MediaQuery.sizeOf(context).width > 640;
        return Scaffold(
          appBar: AppBar(title: Text(app.tr('Mon véhicule', 'My vehicle'))),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    app.tr('Choisis ce que tu conduis dans les villes et sur les routes. Tout se conduit : '
                        'le choix est gardé pour toutes tes conduites.',
                        'Pick what you drive in town and on the roads. Everything is drivable: the choice is kept for every drive.'),
                    style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.35),
                  ),
                  const SizedBox(height: 14),
                  // Cards take the height their content needs (a fixed grid
                  // aspect ratio overflowed on phones and with larger text).
                  LayoutBuilder(
                    builder: (context, box) {
                      final w = wide ? (box.maxWidth - 12) / 2 : box.maxWidth;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final v in PlayerVehicle.all)
                            SizedBox(
                              width: w,
                              child: _VehicleCard(v: v, selected: v.kind == current.kind, onTap: () {
                                Sound.instance.ui(Sfx.select);
                                app.setVehicle(kind: v.kind.name);
                              }),
                            ),
                        ],
                      );
                    },
                  ),
                  if (current.kind == PlayerVehicleKind.car) ...[
                    const SizedBox(height: 22),
                    Text(app.tr('Couleur de la voiture', 'Car colour'),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Colors.white)),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (var i = 0; i < PlayerVehicle.colors.length; i++) _Paint(index: i),
                      ],
                    ),
                    if (!app.isPro) ...[
                      const SizedBox(height: 8),
                      Text(app.tr('🔒 Les peintures dorées et spéciales sont réservées aux comptes Pro.', '🔒 Gold and special paints are for Pro accounts.'),
                          style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                    ],
                  ],
                  const SizedBox(height: 18),
                  Text(
                    app.tr('Astuce : en conduite, touche l\'icône caméra pour la vue intérieure, et glisse sur l\'écran pour regarder tout autour.',
                        'Tip: while driving, tap the camera icon for the driver\'s view, and drag on the screen to look all around.'),
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({required this.v, required this.selected, required this.onTap});
  final PlayerVehicle v;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final (name, licence, about) = switch (v.kind) {
      PlayerVehicleKind.car => (app.tr('Voiture d\'auto-école', 'Driving-school car'), 'B', app.tr('Double commande, panneau AUTO-ÉCOLE', 'Dual controls, school sign')),
      PlayerVehicleKind.moto => (app.tr('Moto', 'Motorbike'), 'A', app.tr('Agile, casque obligatoire', 'Nimble, helmet on')),
      PlayerVehicleKind.bike => (app.tr('Vélo', 'Bicycle'), '—', app.tr('Doux, pense aux autres', 'Gentle, mind the others')),
      PlayerVehicleKind.bus => (app.tr('Bus de ligne', 'Coach'), 'D', app.tr('12 m, larges virages', '12 m, wide turns')),
      PlayerVehicleKind.truck => (app.tr('Poids lourd porte-conteneur', 'Container lorry'), 'C', app.tr('16 m, lourd, freine tôt', '16 m, heavy, brake early')),
    };
    final accent = selected ? const Color(0xFF4FC3F7) : Colors.white24;
    return Material(
      color: selected ? const Color(0xFF1B3A5C) : const Color(0xFF131A2B),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: accent, width: selected ? 2.5 : 1.2)),
          child: Row(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(color: selected ? const Color(0xFF4FC3F7) : Colors.white10, borderRadius: BorderRadius.circular(14)),
                child: Icon(v.icon, size: 38, color: selected ? Colors.black : Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: Colors.white)),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: Duo.blue, borderRadius: BorderRadius.circular(6)),
                          child: Text(app.tr('Permis $licence', 'Licence $licence'),
                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Colors.white)),
                        ),
                      ],
                    ),
                    Text(about, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    const SizedBox(height: 6),
                    _Bar(app.tr('Vitesse', 'Speed'), '${(v.topSpeed * 3.6).round()} km/h', v.topSpeed / 42),
                    _Bar(app.tr('Reprise', 'Pull'), '', v.accel / 4.2),
                    _Bar(app.tr('Taille', 'Size'), '${(v.halfLength * 2).toStringAsFixed(1)} m', v.halfLength / 8.3),
                  ],
                ),
              ),
              if (selected) const Icon(Icons.check_circle, color: Color(0xFF4FC3F7)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar(this.label, this.value, this.f);
  final String label, value;
  final double f;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Row(
      children: [
        SizedBox(width: 58, child: Text(label, style: const TextStyle(fontSize: 11, color: Colors.white70))),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: f.clamp(0.05, 1.0),
              minHeight: 6,
              backgroundColor: Colors.white12,
              valueColor: const AlwaysStoppedAnimation(Color(0xFF2EE6A6)),
            ),
          ),
        ),
        SizedBox(width: 62, child: Text(value, textAlign: TextAlign.right, style: const TextStyle(fontSize: 11, color: Colors.white))),
      ],
    ),
  );
}

class _Paint extends StatelessWidget {
  const _Paint({required this.index});
  final int index;

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final (name, color) = PlayerVehicle.colors[index];
    final locked = index >= PlayerVehicle.firstProColor && !app.isPro;
    final on = app.carColor == index;
    return Tooltip(
      message: name,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: locked
            ? () {
                Sound.instance.refuse();
                ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(app.tr('Peinture réservée aux comptes Pro.', 'Paint for Pro accounts.'))));
              }
            : () {
                Sound.instance.ui(Sfx.select);
                app.setVehicle(color: index);
              },
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: on ? Colors.white : Colors.white24, width: on ? 4 : 1.5),
          ),
          child: locked ? const Icon(Icons.lock, size: 18, color: Colors.white) : null,
        ),
      ),
    );
  }
}
