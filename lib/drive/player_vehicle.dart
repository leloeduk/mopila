import 'package:material_ui/material_ui.dart' show Color, IconData, Icons;

import '../app_state.dart';

/// What the player drives, chosen in the garage.
enum PlayerVehicleKind { car, moto, bike, bus, truck }

/// Size, engine and camera of the player's vehicle. The car is the
/// driving-school car (with its roof sign); the others use the city models.
class PlayerVehicle {
  const PlayerVehicle({
    required this.kind,
    required this.label,
    required this.icon,
    required this.wheelBase,
    required this.halfLength,
    required this.halfWidth,
    required this.topSpeed,
    required this.accel,
    required this.circles,
    required this.radius,
    required this.camBack,
    required this.camHeight,
    required this.eyeHeight,
    required this.seat,
    this.eyeAboveSeat = 0.52,
  });

  final PlayerVehicleKind kind;
  final String label;
  final IconData icon;
  final double wheelBase, halfLength, halfWidth;

  /// Top speed (m/s) and pull at low speed (m/s²).
  final double topSpeed, accel;

  /// Body circles along the vehicle (m from its centre, + forward) and their
  /// radius, for walls, obstacles and other road users.
  final List<double> circles;
  final double radius;

  /// Chase camera distance and height; driver's eye height (hood view).
  final double camBack, camHeight, eyeHeight;

  /// Driver's seat in the vehicle (x right, y up, z forward, metres) and the
  /// eyes above it: the cockpit camera sits there.
  final (double, double, double) seat;
  final double eyeAboveSeat;

  static const car = PlayerVehicle(
    kind: PlayerVehicleKind.car, label: 'Voiture', icon: Icons.directions_car,
    wheelBase: 2.7, halfLength: 2.3, halfWidth: 0.97, topSpeed: 42, accel: 3.2,
    circles: [1.45, 0, -1.45], radius: 0.98, camBack: 6.8, camHeight: 2.7, eyeHeight: 1.4, seat: (-0.36, 0.72, 0.1), eyeAboveSeat: 0.5,
  );
  static const moto = PlayerVehicle(
    kind: PlayerVehicleKind.moto, label: 'Moto', icon: Icons.two_wheeler,
    wheelBase: 1.4, halfLength: 1.0, halfWidth: 0.4, topSpeed: 36, accel: 4.2,
    circles: [0.5, -0.5], radius: 0.45, camBack: 4.6, camHeight: 2.1, eyeHeight: 1.55, seat: (0, 0.82, -0.05), eyeAboveSeat: 0.78,
  );
  static const bike = PlayerVehicle(
    kind: PlayerVehicleKind.bike, label: 'Vélo', icon: Icons.pedal_bike,
    wheelBase: 1.1, halfLength: 0.9, halfWidth: 0.35, topSpeed: 8.5, accel: 1.5,
    circles: [0.45, -0.45], radius: 0.4, camBack: 4.0, camHeight: 1.9, eyeHeight: 1.6, seat: (0, 0.95, -0.1), eyeAboveSeat: 0.72,
  );
  static const bus = PlayerVehicle(
    kind: PlayerVehicleKind.bus, label: 'Bus', icon: Icons.directions_bus,
    wheelBase: 6.2, halfLength: 6.05, halfWidth: 1.25, topSpeed: 27, accel: 1.5,
    circles: [4.8, 2.4, 0, -2.4, -4.8], radius: 1.3, camBack: 15, camHeight: 5.2, eyeHeight: 2.6, seat: (-0.75, 1.5, 4.75), eyeAboveSeat: 0.6,
  );
  static const truck = PlayerVehicle(
    kind: PlayerVehicleKind.truck, label: 'Poids lourd', icon: Icons.local_shipping,
    wheelBase: 7.5, halfLength: 8.3, halfWidth: 1.25, topSpeed: 24, accel: 1.1,
    circles: [7, 4.7, 2.3, 0, -2.3, -4.7, -7], radius: 1.3, camBack: 19, camHeight: 6.2, eyeHeight: 2.8, seat: (-0.6, 1.85, 7.2), eyeAboveSeat: 0.6,
  );

  static const all = [car, moto, bike, bus, truck];

  /// Paints offered for the driving-school car.
  static const colors = <(String, Color)>[
    ('Blanc', Color(0xFFDADCE0)),
    ('Rouge', Color(0xFFB3261E)),
    ('Bleu nuit', Color(0xFF14306B)),
    ('Jaune', Color(0xFFE8B300)),
    ('Vert', Color(0xFF1B6E3A)),
    ('Noir', Color(0xFF1A1C20)),
    ('Gris', Color(0xFF7C8088)),
    ('Orange', Color(0xFFD9661F)),
    // Pro paints.
    ('Or (Pro)', Color(0xFFD4A017)),
    ('Vert Congo (Pro)', Color(0xFF009543)),
    ('Bleu électrique (Pro)', Color(0xFF1E6BFF)),
    ('Bordeaux (Pro)', Color(0xFF6D0F1F)),
  ];

  /// The paints from this index on are for Pro accounts.
  static const firstProColor = 8;

  /// The player's choice (garage), saved on the device.
  static PlayerVehicle get current {
    // ?vehicle=moto in the web address overrides the garage (tests, links).
    final k = Uri.base.queryParameters['vehicle'] ?? AppState.instance.vehicleKind;
    return all.firstWhere((v) => v.kind.name == k, orElse: () => car);
  }

  static Color get currentColor {
    final app = AppState.instance;
    var i = app.carColor.clamp(0, colors.length - 1);
    if (i >= firstProColor && !app.isPro) i = 0;
    return colors[i].$2;
  }
}
