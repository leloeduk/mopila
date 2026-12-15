import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mopila/drive/city_map.dart';
import 'package:mopila/world/regions.dart';
import 'package:mopila/world/road_trip.dart';

void main() {
  final rn1 = allCorridors.singleWhere((c) => c.id == 'rn1_cg');

  test('RN1 builds a connected bus departure from both company agencies', () {
    for (var i = 0; i + 1 < rn1.stops.length; i++) {
      final map = tripMap(TripLeg(rn1, i));
      final lastRoad = map.edges.lastWhere((e) => e.rank >= 4);

      for (final name in ['Sortie agence Nzoko', 'Sortie agence Ocean']) {
        final exit = map.edges.singleWhere((e) => e.name == name);
        expect(exit.rank, 1);
        expect(map.route(exit.b, lastRoad.b), isNotNull);
      }
      expect(
        map.pois.where((p) => p.kind == 'bus_station').length,
        greaterThanOrEqualTo(3),
      );
    }
  });

  test(
    'Mayombe legs show forest and mountains without a generated village',
    () {
      for (var i = 0; i + 1 < rn1.stops.length; i++) {
        final leg = TripLeg(rn1, i);
        if (!leg.isMayombe) continue;
        final map = CityMap.fromJson(leg.buildJson());

        expect(map.pois.where((p) => p.kind == 'village'), isEmpty);
        expect(map.trees, isNotEmpty);
        expect(leg.reliefScale, greaterThan(2));
      }
    },
  );

  test(
    'rural RN1 legs use settlements that vary away from the route midpoint',
    () {
      final offsets = <double>[];
      for (var i = 0; i + 1 < rn1.stops.length; i++) {
        final leg = TripLeg(rn1, i);
        if (leg.isMayombe) continue;
        final map = tripMap(leg);
        final villages = map.pois.where((p) => p.kind == 'village').toList();
        // The real middle of the leg: half of the national road's length
        // (not the middle of whichever road piece happens to be in the
        // middle of the list, which moves when the road gets new nodes).
        final road = map.edges.where((e) => e.rank >= 4).toList();
        final half = road.fold<double>(0, (a, e) => a + e.length) / 2;
        var acc = 0.0;
        var routeMid = road.first.at(0);
        for (final e in road) {
          if (acc + e.length >= half) {
            routeMid = e.at(half - acc);
            break;
          }
          acc += e.length;
        }
        expect(villages, isNotEmpty);
        expect(map.buildings.any((b) => b.style == 9 || b.style == 10), isTrue);
        offsets.add(villages.map((p) => (p.pos - routeMid).length).reduce(math.max));
      }
      // Villages are not all stuck in the middle of their leg, and not all
      // at the same place either.
      expect(offsets.where((d) => d > 30).length, greaterThanOrEqualTo(offsets.length ~/ 2));
      expect(offsets.toSet().length, greaterThan(1));
    },
  );

  test('each coach company has a yard, a lane and its station at both ends of the RN1 legs', () {
    for (var i = 0; i + 1 < rn1.stops.length; i++) {
      final map = tripMap(TripLeg(rn1, i));
      for (final brand in ['nzoko', 'ocean']) {
        for (final arrival in [false, true]) {
          final lane = map.edges.where((e) => e.name == coachLane(brand, arrival: arrival)).toList();
          expect(lane, hasLength(1), reason: 'leg $i $brand arrival=$arrival');
          final yard = map.nodes[lane.single.a];
          // The station of the same company stands right behind the yard,
          // and no other company's station is next to it.
          final stations = map.pois.where((p) => p.kind == 'bus_station' && (p.pos - yard).length < 40).toList();
          expect(stations, hasLength(1), reason: 'leg $i $brand arrival=$arrival');
          expect(stations.single.name.toLowerCase(), contains(brand == 'nzoko' ? 'nzoko' : 'océan'));
          // The route can reach the yard from the road.
          final road = map.edges.where((e) => e.rank >= 4).toList();
          expect(map.route(road.first.a, lane.single.a), isNotNull);
        }
      }
    }
  });

  test('every leg has a toll just past the limit of both towns', () {
    for (var i = 0; i + 1 < rn1.stops.length; i++) {
      final leg = TripLeg(rn1, i);
      final tolls = tripMap(leg).pois.where((p) => p.kind == 'toll').map((p) => p.name).toList();
      expect(tolls, contains('Péage de sortie ${leg.from.name}'));
      expect(tolls, contains('Péage d\'entrée ${leg.to.name}'));
    }
  });

}
