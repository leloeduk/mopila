import 'package:material_ui/material_ui.dart';

import '../drive/city_exam.dart';
import '../world/regions.dart';
import '../world/road_trip.dart';
import 'drive_page.dart';

/// Opens a drive for [mission]. Free driving never counts for the licence.
Future<void> startDrive(BuildContext context, Mission mission) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => DrivePage(course: CityCourse(mission: mission), practice: mission.kind == MissionKind.free),
  ),
);

Future<void> startTrip(BuildContext context, Corridor c, int leg) =>
    startDrive(context, Mission(MissionKind.trip, leg: TripLeg(c, leg)));

/// Icon and colour for a place on the maps.
(IconData, Color) poiStyle(String kind) => switch (kind) {
  'hospital' || 'clinic' || 'pharmacy' || 'doctors' => (Icons.local_hospital, const Color(0xFFFF5252)),
  'school' || 'university' || 'college' || 'kindergarten' => (Icons.school, const Color(0xFFFFD740)),
  'place_of_worship' => (Icons.church, const Color(0xFFE0E0E0)),
  'bank' || 'atm' => (Icons.account_balance, const Color(0xFF69F0AE)),
  'fuel' => (Icons.local_gas_station, const Color(0xFFFF9100)),
  'police' || 'courthouse' || 'townhall' => (Icons.account_balance_outlined, const Color(0xFF448AFF)),
  'restaurant' || 'cafe' || 'bar' || 'fast_food' => (Icons.restaurant, const Color(0xFFFFAB40)),
  'marketplace' => (Icons.storefront, const Color(0xFFFF6E40)),
  'station' || 'bus_station' => (Icons.train, const Color(0xFF40C4FF)),
  'town' || 'village' => (Icons.location_city, const Color(0xFFFFFFFF)),
  _ => (Icons.place, const Color(0xFFB0BEC5)),
};
