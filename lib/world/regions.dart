import 'dart:math' as math;

import '../app_state.dart';

/// A country the game covers. Both drive on the right and follow the
/// francophone (Vienna convention) highway code.
enum Country {
  congo('CG', L('Congo-Brazzaville', 'Republic of the Congo'), 'COG', 50, 80),
  rdc('CD', L('RD Congo', 'DR Congo'), 'COD', 50, 80);

  const Country(this.code, this.name, this.outline, this.townLimit, this.roadLimit);
  final String code;
  final L name;

  /// Key in `countryOutlines`.
  final String outline;

  /// Default limits in km/h: built-up areas and national roads.
  final int townLimit, roadLimit;

  /// Countries offered in the game. The DR Congo is set aside for now (its
  /// cities, roads and maps stay in the code, ready to come back).
  static const showRdc = false;
  bool get enabled => this == congo || showRdc;

  /// The countries offered in the game.
  static List<Country> get shown => [for (final c in values) if (c.enabled) c];
}

/// A city of the map. [hasMap] cities have a 3D street map built from
/// OpenStreetMap (`assets/city/<id>.json`, see tool/fetch_city.py).
class CityInfo {
  const CityInfo(this.id, this.name, this.country, this.lat, this.lon, this.blurb, {this.hasMap = false, this.capital = false});
  final String id, name;
  final Country country;
  final double lat, lon;
  final L blurb;
  final bool hasMap, capital;

  String get asset => 'assets/city/$id.json';
}

/// Every city known to the game, shown or not (see [cities]).
const allCities = <CityInfo>[
  // ---- Congo-Brazzaville
  CityInfo('pointe_noire', 'Pointe-Noire', Country.congo, -4.778, 11.866,
      L('Centre-ville, gare, front de mer.', 'Downtown, station, seafront.'), hasMap: true),
  CityInfo('brazzaville', 'Brazzaville', Country.congo, -4.266, 15.283,
      L('Capitale : centre-ville et grands boulevards.', 'Capital city: downtown and boulevards.'), hasMap: true, capital: true),
  CityInfo('dolisie', 'Dolisie', Country.congo, -4.199, 12.667,
      L('Troisième ville du pays, carrefour du Niari.', 'Third city, hub of the Niari.'), hasMap: true),
  CityInfo('kinkala', 'Kinkala', Country.congo, -4.361, 14.760,
      L('Chef-lieu du Pool.', 'Capital of the Pool region.'), hasMap: true),
  CityInfo('nkayi', 'Nkayi', Country.congo, -4.183, 13.287, L('Bouenza.', 'Bouenza.')),
  CityInfo('madingou', 'Madingou', Country.congo, -4.153, 13.550, L('Bouenza.', 'Bouenza.')),
  CityInfo('owando', 'Owando', Country.congo, -0.482, 15.900, L('Cuvette.', 'Cuvette.')),
  CityInfo('ouesso', 'Ouesso', Country.congo, 1.614, 16.051, L('Sangha.', 'Sangha.')),
  // ---- RDC
  CityInfo('kinshasa', 'Kinshasa', Country.rdc, -4.325, 15.322,
      L('Capitale : la Gombe et le boulevard du 30 Juin.', 'Capital city: Gombe and 30 June boulevard.'), hasMap: true, capital: true),
  CityInfo('matadi', 'Matadi', Country.rdc, -5.817, 13.450,
      L('Port du Kongo-Central.', 'Port city of Kongo-Central.'), hasMap: true),
  CityInfo('lubumbashi', 'Lubumbashi', Country.rdc, -11.660, 27.479,
      L('Capitale du cuivre, Haut-Katanga.', 'Copper capital, Haut-Katanga.'), hasMap: true),
  CityInfo('mbanza_ngungu', 'Mbanza-Ngungu', Country.rdc, -5.250, 14.860, L('Kongo-Central.', 'Kongo-Central.')),
  CityInfo('boma', 'Boma', Country.rdc, -5.850, 13.050, L('Kongo-Central.', 'Kongo-Central.')),
  CityInfo('likasi', 'Likasi', Country.rdc, -10.981, 26.733, L('Haut-Katanga.', 'Haut-Katanga.')),
  CityInfo('kolwezi', 'Kolwezi', Country.rdc, -10.716, 25.472, L('Lualaba.', 'Lualaba.')),
  CityInfo('kisangani', 'Kisangani', Country.rdc, 0.515, 25.191, L('Tshopo.', 'Tshopo.')),
  CityInfo('mbuji_mayi', 'Mbuji-Mayi', Country.rdc, -6.136, 23.590, L('Kasaï-Oriental.', 'Kasaï-Oriental.')),
  CityInfo('kananga', 'Kananga', Country.rdc, -5.896, 22.417, L('Kasaï-Central.', 'Kasaï-Central.')),
  CityInfo('goma', 'Goma', Country.rdc, -1.679, 29.222, L('Nord-Kivu.', 'North Kivu.')),
  CityInfo('bukavu', 'Bukavu', Country.rdc, -2.508, 28.861, L('Sud-Kivu.', 'South Kivu.')),
];

/// The cities offered in the game (the countries [Country.enabled]).
final cities = [for (final c in allCities) if (c.country.enabled) c];

CityInfo cityById(String id) => cities.firstWhere((c) => c.id == id, orElse: () => cities.first);

/// A town on a national road, in travel order.
class Waypoint {
  const Waypoint(this.name, this.lat, this.lon, {this.forest = false});
  final String name;
  final double lat, lon;

  /// The stretch leading to this town runs through dense forest.
  final bool forest;
}

/// A national road the player can drive, leg by leg.
class Corridor {
  const Corridor(this.id, this.name, this.country, this.stops);
  final String id;
  final L name;
  final Country country;
  final List<Waypoint> stops;

  /// Real road distance of leg [i] (stops[i] → stops[i+1]) in km, estimated
  /// from the straight line.
  double legKm(int i) => haversineKm(stops[i].lat, stops[i].lon, stops[i + 1].lat, stops[i + 1].lon) * 1.25;

  double get totalKm {
    var t = 0.0;
    for (var i = 0; i + 1 < stops.length; i++) {
      t += legKm(i);
    }
    return t;
  }
}

/// Every national road known to the game (see [corridors]).
const allCorridors = <Corridor>[
  Corridor('rn1_cg', L('RN1 : Pointe-Noire → Brazzaville', 'RN1: Pointe-Noire → Brazzaville'), Country.congo, [
    Waypoint('Pointe-Noire', -4.778, 11.866),
    Waypoint('Hinda', -4.570, 12.050),
    Waypoint('Mvouti', -4.250, 12.467, forest: true),
    Waypoint('Dolisie', -4.199, 12.667, forest: true),
    Waypoint('Loudima', -4.110, 13.060),
    Waypoint('Nkayi', -4.183, 13.287),
    Waypoint('Madingou', -4.153, 13.550),
    Waypoint('Mindouli', -4.276, 14.355),
    Waypoint('Kinkala', -4.361, 14.760),
    Waypoint('Brazzaville', -4.266, 15.283),
  ]),
  Corridor('rn2_cg', L('RN2 : Brazzaville → Ouesso', 'RN2: Brazzaville → Ouesso'), Country.congo, [
    Waypoint('Brazzaville', -4.266, 15.283),
    Waypoint('Ngo', -2.480, 15.750),
    Waypoint('Gamboma', -1.876, 15.865),
    Waypoint('Owando', -0.482, 15.900),
    Waypoint('Makoua', -0.005, 15.625, forest: true),
    Waypoint('Ouesso', 1.614, 16.051, forest: true),
  ]),
  Corridor('cote_cg', L('Côte : Pointe-Noire → Loango → Madingo-Kayes', 'Coast: Pointe-Noire → Loango → Madingo-Kayes'), Country.congo, [
    Waypoint('Pointe-Noire', -4.778, 11.866),
    Waypoint('Loango', -4.655, 11.807),
    Waypoint('Diosso', -4.580, 11.833),
    Waypoint('Madingo-Kayes', -4.160, 11.310, forest: true),
  ]),
  Corridor('niari_cg', L('Niari : Dolisie → Makabana → Mossendjo', 'Niari: Dolisie → Makabana → Mossendjo'), Country.congo, [
    Waypoint('Dolisie', -4.199, 12.667),
    Waypoint('Kimongo', -4.010, 12.580),
    Waypoint('Makabana', -3.480, 12.600, forest: true),
    Waypoint('Mossendjo', -2.950, 12.730, forest: true),
  ]),
  Corridor('lekoumou_cg', L('Lékoumou : Nkayi → Sibiti', 'Lékoumou: Nkayi → Sibiti'), Country.congo, [
    Waypoint('Nkayi', -4.183, 13.287),
    Waypoint('Mouyondzi', -3.990, 13.930),
    Waypoint('Sibiti', -3.680, 13.350, forest: true),
  ]),
  Corridor('plateaux_cg', L('Plateaux : Brazzaville → Ngo → Djambala', 'Plateaux: Brazzaville → Ngo → Djambala'), Country.congo, [
    Waypoint('Brazzaville', -4.266, 15.283),
    Waypoint('Odziba', -3.570, 15.480),
    Waypoint('Ngo', -2.480, 15.750),
    Waypoint('Djambala', -2.540, 14.750),
  ]),
  Corridor('cuvette_cg', L('Cuvette-Ouest : Owando → Ewo → Kellé', 'Cuvette-Ouest: Owando → Ewo → Kellé'), Country.congo, [
    Waypoint('Owando', -0.482, 15.900),
    Waypoint('Ewo', -0.877, 14.820, forest: true),
    Waypoint('Kellé', -0.065, 14.500, forest: true),
  ]),
  Corridor('rn1_cd', L('RN1 : Kinshasa → Matadi → Boma', 'RN1: Kinshasa → Matadi → Boma'), Country.rdc, [
    Waypoint('Kinshasa', -4.325, 15.322),
    Waypoint('Kasangulu', -4.590, 15.170),
    Waypoint('Kisantu', -5.130, 15.100),
    Waypoint('Mbanza-Ngungu', -5.250, 14.860),
    Waypoint('Kimpese', -5.556, 14.433),
    Waypoint('Matadi', -5.817, 13.450),
    Waypoint('Boma', -5.850, 13.050, forest: true),
  ]),
  Corridor('rn1_katanga', L('Lubumbashi → Likasi → Kolwezi', 'Lubumbashi → Likasi → Kolwezi'), Country.rdc, [
    Waypoint('Lubumbashi', -11.660, 27.479),
    Waypoint('Likasi', -10.981, 26.733),
    Waypoint('Kolwezi', -10.716, 25.472),
  ]),
];

/// The national roads offered in the game.
final corridors = [for (final c in allCorridors) if (c.country.enabled) c];

double haversineKm(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371.0;
  final dLat = (lat2 - lat1) * math.pi / 180, dLon = (lon2 - lon1) * math.pi / 180;
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1 * math.pi / 180) * math.cos(lat2 * math.pi / 180) * math.pow(math.sin(dLon / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}
