import 'dart:math' as math;

import 'package:vector_math/vector_math.dart' as vm;

import '../app_state.dart';
import '../drive/city_map.dart';
import 'regions.dart';

/// One leg of a national road (town to town), generated as a road map the
/// city engine can drive: towns, varied rural settlements, and the landscape
/// that belongs beside the corridor.
///
/// The real distance is compressed (a 60 km leg is driven in about 3 km) so
/// a leg takes a few minutes; the compass direction is the real one.
class TripLeg {
  const TripLeg(this.corridor, this.index);
  final Corridor corridor;
  final int index;

  Waypoint get from => corridor.stops[index];
  Waypoint get to => corridor.stops[index + 1];
  double get realKm => corridor.legKm(index);

  /// The RN1's forested Mayombe mountain crossing is between Hinda and Dolisie.
  bool get isMayombe => corridor.id == 'rn1_cg' && (index == 1 || index == 2);

  /// Height of the decorative terrain around this leg's road.
  double get reliefScale {
    if (isMayombe) return 2.55;
    if (corridor.id == 'cuvette_cg') return 0.58;
    if (corridor.id == 'plateaux_cg') return 1.45;
    if (corridor.id == 'niari_cg' || corridor.id == 'lekoumou_cg') return 1.2;
    if (corridor.id == 'cote_cg') return 0.72;
    if (corridor.id != 'rn1_cg') return from.forest || to.forest ? 1.35 : 0.95;
    return switch (index) {
      3 || 4 => 0.58, // Niari valley
      5 => 1.0, // Bouenza low hills
      6 || 7 => 1.5, // Pool hills and valleys
      _ => 0.9,
    };
  }

  /// Length driven in the game, metres.
  double get length => (realKm * 32).clamp(2200.0, 4600.0);

  L get title => L('${from.name} → ${to.name}', '${from.name} → ${to.name}');

  static const _town = 520.0;

  /// The town tolls stand this far past the town limit (metres).
  static const tollPastLimit = 5.0;

  /// The toll plaza of this leg, for the RN1 legs that have one (see
  /// tool/blender/make_rn1.py): Lifoula out of Pointe-Noire,
  /// Ngamandzambala past Dolisie, Yie before Brazzaville.
  String? get toll {
    if (corridor.id != 'rn1_cg') return null;
    return switch (index) {
      0 => 'Péage de Lifoula',
      3 => 'Péage de Ngamandzambala',
      8 => 'Péage de Yie',
      _ => null,
    };
  }

  /// The river the road crosses on a bridge (fraction of the leg, name), or
  /// null. The road dips into the valley to reach it.
  (double, String)? get river {
    if (corridor.id != 'rn1_cg') return index.isOdd ? (0.62, 'Pont') : null;
    return switch (index) {
      1 => (0.55, 'Pont'),
      3 => (0.8, 'Pont sur la Loudima'),
      5 => (0.4, 'Pont'),
      8 => (0.45, 'Pont'),
      _ => null,
    };
  }

  /// Information points along the leg: where (fraction of the leg), the
  /// title on the roadside panel and what the game tells the driver there.
  List<(double, String, L)> get infos {
    const generic = [
      (
        0.3,
        'Animaux',
        L(
          'Attention : chèvres et poules traversent souvent près des villages.',
          'Watch out: goats and chickens often cross near villages.',
        ),
      ),
      (
        0.58,
        'Camions',
        L(
          'Camion lent devant ? Ne double qu\'avec une longue ligne droite bien dégagée.',
          'Slow lorry ahead? Overtake only on a long, clear straight.',
        ),
      ),
      (
        0.85,
        'Pause',
        L(
          'Sur la route, une pause toutes les 2 heures évite la somnolence.',
          'On the road, a break every 2 hours prevents drowsiness.',
        ),
      ),
    ];
    if (corridor.id != 'rn1_cg') return generic;
    final own = switch (index) {
      0 => (
        0.22,
        'RN1',
        L(
          'La RN1 relie Pointe-Noire à Brazzaville : environ 535 km de route bitumée.',
          'The RN1 links Pointe-Noire to Brazzaville: about 535 km of paved road.',
        ),
      ),
      1 => (
        0.4,
        'Mayombe',
        L(
          'Entrée dans le massif du Mayombe : forêt dense, virages serrés et fortes pentes.',
          'Entering the Mayombe range: dense forest, tight bends and steep slopes.',
        ),
      ),
      2 => (
        0.45,
        'Brouillard',
        L(
          'Le Mayombe est souvent dans la brume : allume tes feux de croisement et ralentis.',
          'The Mayombe is often misty: switch on your dipped headlights and slow down.',
        ),
      ),
      3 => (
        0.3,
        'Vallée du Niari',
        L(
          'Tu quittes la forêt : la vallée du Niari, ses plaines et ses champs.',
          'Leaving the forest: the Niari valley, its plains and fields.',
        ),
      ),
      4 => (
        0.5,
        'Canne à sucre',
        L(
          'Autour de Nkayi, les champs de canne à sucre bordent la route.',
          'Around Nkayi, sugar-cane fields line the road.',
        ),
      ),
      5 => (
        0.5,
        'Bouenza',
        L(
          'Département de la Bouenza : marchés au bord de la route, ralentis aux villages.',
          'Bouenza department: roadside markets, slow down at villages.',
        ),
      ),
      6 => (
        0.5,
        'Pool',
        L(
          'Collines du Pool : descentes longues, rétrograde au lieu de freiner sans arrêt.',
          'Pool hills: long descents, shift down instead of braking all the time.',
        ),
      ),
      7 => (
        0.5,
        'Kinkala',
        L(
          'Kinkala, chef-lieu du Pool. Brazzaville n\'est plus très loin.',
          'Kinkala, capital of the Pool. Brazzaville is not far now.',
        ),
      ),
      _ => (
        0.5,
        'Brazzaville',
        L(
          'Approche de Brazzaville : la circulation devient dense, garde tes distances.',
          'Approaching Brazzaville: traffic gets heavy, keep your distance.',
        ),
      ),
    };
    return [own, ...generic];
  }

  /// The map, in the same JSON layout as assets/city/*.json.
  Map<String, dynamic> buildJson() => _TripBuilder(this).build();
}

int _dm(double v) => (v * 10).round();

/// A coach company's yard on a national-road leg: [s] metres along the road,
/// on [side] (+1 right of the travel direction, -1 left); its lane joins the
/// road at [joinS]. [arrival] yards are at the far end, where the coach
/// parks.
typedef CoachYard = ({String brand, double s, int side, double joinS, bool arrival, String lane, String station});

/// The yards of [leg] (total length [total]): on the RN1, Nzoko Transport
/// and Ocean du Nord each have one at both ends, on opposite sides of the
/// road; elsewhere a plain bus station at both ends.
List<CoachYard> _yards(TripLeg leg, double total) {
  if (leg.corridor.id == 'rn1_cg') {
    return [
      (brand: 'nzoko', s: 90, side: 1, joinS: 100, arrival: false, lane: 'Sortie agence Nzoko', station: 'Gare Nzoko Transport'),
      (brand: 'ocean', s: 170, side: -1, joinS: 180, arrival: false, lane: 'Sortie agence Ocean', station: 'Gare Océan du Nord'),
      (brand: 'nzoko', s: total - 90, side: 1, joinS: total - 100, arrival: true, lane: 'Entree agence Nzoko', station: 'Gare Nzoko Transport - arrivée'),
      (brand: 'ocean', s: total - 170, side: -1, joinS: total - 180, arrival: true, lane: 'Entree agence Ocean', station: 'Gare Océan du Nord - arrivée'),
    ];
  }
  return [
    (brand: 'generic', s: 90, side: 1, joinS: 100, arrival: false, lane: 'Sortie gare routiere', station: 'Gare routière'),
    (brand: 'generic', s: total - 90, side: 1, joinS: total - 100, arrival: true, lane: 'Entree gare routiere', station: 'Gare routière - arrivée'),
  ];
}

/// Name of the lane into the arrival yard of [brand] ('nzoko', 'ocean' or
/// 'generic'), and of the lane out of its departure yard.
String coachLane(String? brand, {required bool arrival}) => switch ((brand, arrival)) {
  ('ocean', false) => 'Sortie agence Ocean',
  ('ocean', true) => 'Entree agence Ocean',
  ('generic', false) => 'Sortie gare routiere',
  ('generic', true) => 'Entree gare routiere',
  (_, false) => 'Sortie agence Nzoko',
  (_, true) => 'Entree agence Nzoko',
};

class _TripBuilder {
  _TripBuilder(this.leg)
    : rng = math.Random(leg.corridor.id.hashCode * 31 + leg.index),
      total = leg.length {
    final f = leg.from, t = leg.to;
    final dx = (t.lon - f.lon) * math.cos(f.lat * math.pi / 180),
        dz = t.lat - f.lat;
    dir = vm.Vector2(dx, dz)..normalize();
    if (dir.length2 < 0.5) dir = vm.Vector2(0, 1);
    perp = vm.Vector2(dir.y, -dir.x);
    _phase = [for (var i = 0; i < 4; i++) rng.nextDouble() * math.pi * 2];
  }

  final TripLeg leg;
  final math.Random rng;
  final double total;
  late vm.Vector2 dir, perp;
  late final List<double> _phase;

  final nodes = <vm.Vector2>[];
  final names = <String>[
    'RN',
    'Rue du Marché',
    'Avenue de la Gare',
    'Rue de l\'École',
    'Rue de l\'Église',
  ];
  final edges = <List<dynamic>>[];
  final lights = <int>[];
  final stops = <List<int>>[];
  final buildings = <List<dynamic>>[];
  final areas = <List<dynamic>>[];
  final trees =
      <int>[]; // Trip foliage is instanced by buildRelief on the slopes.
  final pois = <List<dynamic>>[];
  final List<vm.Vector2> _obstacles = []; // building centres (keep trees out)
  late final List<(double, double)> settlements = _makeSettlements();

  int get townLimit => leg.corridor.country.townLimit;
  int get roadLimit => leg.corridor.country.roadLimit;

  bool inTown(double s) => s < TripLeg._town || s > total - TripLeg._town;

  /// Width of the national road (final: the map does not widen it). One
  /// wide lane each way with a broad shoulder, so a vehicle can pass
  /// another one (and a coach can pass a lorry) with room to spare.
  static const roadWidth = 15.0, townWidth = 16.0;
  double halfAt(double s) => (inTown(s) ? townWidth : roadWidth) / 2;
  bool inVillage(double s) => settlements.any((v) => (s - v.$1).abs() < v.$2);

  List<(double, double)> _makeSettlements() {
    if (leg.isMayombe) return const [];
    final start = TripLeg._town + 220.0;
    final end = total - TripLeg._town - 220.0;
    final available = end - start;
    if (available < 300) return const [];
    final count = available < 900 ? 1 : 1 + rng.nextInt(2);
    return [
      for (var i = 0; i < count; i++)
        (
          start + available * ((i + 0.35 + rng.nextDouble() * 0.3) / count),
          75 + rng.nextDouble() * 115,
        ),
    ];
  }

  /// The stretch into a "forest" town is forest; leaving one, the forest
  /// thins out after a while.
  bool forestAt(double s) =>
      leg.to.forest || (leg.from.forest && s < total * 0.4);

  /// Winding of the road: 0 in towns, smooth bends in the countryside.
  double _offset(double s) {
    double ramp(double x) => (x / 350).clamp(0.0, 1.0);
    final k = math.min(
      ramp(s - TripLeg._town),
      ramp(total - TripLeg._town - s),
    );
    final v = settlements.isEmpty ? 1.0 : math.min(1.0, (s - total / 2).abs() / 260);
    final w =
        70 * math.sin(s / 900 * math.pi * 2 + _phase[0]) +
        28 * math.sin(s / 340 * math.pi * 2 + _phase[1]) +
        10 * math.sin(s / 150 * math.pi * 2 + _phase[2]) +
        // Mountain roads wind like a snake (the RN1 in the Mayombe).
        38 * mountain * math.sin(s / 420 * math.pi * 2 + _phase[3]);
    return w * k * (0.35 + 0.65 * v);
  }

  /// How mountainous the leg is: 1 in the Mayombe (Hinda → Dolisie), less
  /// out of Pointe-Noire and toward the Niari, low hills elsewhere.
  double get mountain {
    if (leg.isMayombe) return 1;
    if (leg.corridor.id == 'rn1_cg') {
      return switch (leg.index) {
        0 => 0.55,
        3 => 0.4,
        6 || 7 => 0.45,
        _ => 0.25,
      };
    }
    return (leg.reliefScale / 2.55).clamp(0.15, 0.6).toDouble();
  }

  /// Height of the road at [s] (m): flat in the towns, then climbs and
  /// descends (up to about 15 % in the Mayombe). Never below 0, where the
  /// plain lies.
  double elevation(double s) {
    double ramp(double x) {
      final t = (x / 450).clamp(0.0, 1.0);
      return t * t * (3 - 2 * t);
    }

    final k = math.min(ramp(s - TripLeg._town), ramp(total - TripLeg._town - s));
    if (k <= 0) return 0;
    final span = math.max(1.0, total - 2 * TripLeg._town);
    final u = ((s - TripLeg._town) / span).clamp(0.0, 1.0);
    final h =
        55 * math.sin(math.pi * u) +
        22 * (0.5 + 0.5 * math.sin(s / 1400 * math.pi * 2 + _phase[1])) +
        8 * (0.5 + 0.5 * math.sin(s / 520 * math.pi * 2 + _phase[2]));
    // Villages sit on a level stretch.
    final village = settlements.any((v) => (s - v.$1).abs() < v.$2 + 60) ? 0.6 : 1.0;
    // Down into the river valley, up again after the bridge.
    final r = leg.river;
    final valley = r == null ? 1.0 : 1 - 0.75 * math.exp(-math.pow((s - total * r.$1) / 260, 2));
    return h * k * mountain * village * valley;
  }

  /// Steepest grade of the road: about 10 % in the Mayombe, 7 % elsewhere
  /// (real national roads; a loaded coach still climbs them in a low gear).
  double get maxGrade => leg.isMayombe ? 0.10 : 0.07;

  static const _elevStep = 10.0;

  /// The road's heights every 10 m, drivable: [elevation] lowered wherever
  /// it climbs or falls faster than [maxGrade] (the hills keep their shape,
  /// their too-steep flanks are cut), then eased so a climb rounds into a
  /// descent instead of folding (vertical curves, as on a real road).
  late final List<double> profile = () {
    final n = (total / _elevStep).floor() + 1;
    final h = [for (var i = 0; i < n; i++) elevation(i * _elevStep)];
    final rise = maxGrade * _elevStep;
    // Lower envelope with slope <= maxGrade (never above the raw profile,
    // so the flat towns stay at 0).
    for (var i = 1; i < n; i++) {
      h[i] = math.min(h[i], h[i - 1] + rise);
    }
    for (var i = n - 2; i >= 0; i--) {
      h[i] = math.min(h[i], h[i + 1] + rise);
    }
    // Moving averages over +-20 m, three times: smooth curves, and the
    // grade limit still holds (an average of limited slopes is limited).
    for (var pass = 0; pass < 3; pass++) {
      final src = List<double>.of(h);
      for (var i = 0; i < n; i++) {
        var sum = 0.0, k = 0;
        for (var j = math.max(0, i - 2); j <= math.min(n - 1, i + 2); j++) {
          sum += src[j];
          k++;
        }
        h[i] = sum / k;
      }
    }
    for (var i = 0; i < n; i++) {
      if (inTown(i * _elevStep)) h[i] = 0;
    }
    return h;
  }();

  vm.Vector2 at(double s) => dir * s + perp * _offset(s);

  vm.Vector2 tangent(double s) => (at(s + 2) - at(s - 2)).normalized();

  int node(vm.Vector2 p) {
    nodes.add(p);
    return nodes.length - 1;
  }

  void edge(
    int a,
    int b,
    List<vm.Vector2> inner,
    double width,
    int rank,
    int name,
    int vmax,
  ) {
    edges.add([
      a,
      b,
      [
        for (final p in inner) ...[_dm(p.x), _dm(p.y)],
      ],
      width,
      rank,
      name,
      0,
      0,
      0,
      vmax,
      1,
    ]);
  }

  Map<String, dynamic> build() {
    // ---- Main road: split at side streets, at zone changes and every 180 m
    // (short edges let traffic spawn near the player).
    final cuts = <double>{0, total};
    final side =
        <
          double,
          int
        >{}; // s -> which sides get a street (1 right, -1 left, 2 both)
    // Each town has its own street plan (drawn from its name): leaving
    // Pointe-Noire does not look like leaving Dolisie or Brazzaville.
    for (final (town, fromEnd) in [(leg.from.name, false), (leg.to.name, true)]) {
      final r = math.Random(town.hashCode);
      final count = 3 + r.nextInt(2);
      var s = 120.0 + r.nextDouble() * 30;
      for (var i = 0; i < count && s < TripLeg._town - 90; i++) {
        final kind = r.nextDouble() < 0.35 ? 2 : (r.nextBool() ? 1 : -1);
        final at = fromEnd ? total - s : s;
        // Not across a coach yard.
        if (!_yards(leg, total).any((y) => (at - (y.s + 18)).abs() < 52 || (at - y.joinS).abs() < 20)) {
          side[at] = fromEnd && kind != 2 ? -kind : kind;
        }
        s += 75 + r.nextDouble() * 60;
      }
    }
    for (final (centre, radius) in settlements) {
      final left = centre - radius * 0.45, right = centre + radius * 0.4;
      side[left] = rng.nextBool() ? 1 : -1;
      side[right] = rng.nextBool() ? 1 : -1;
    }
    // Road nodes where the agency lanes join (departure and arrival yards).
    cuts.addAll(side.keys);
    for (final y in _yards(leg, total)) {
      cuts.add(y.joinS);
    }
    cuts.addAll([TripLeg._town, total - TripLeg._town]);
    for (final (centre, radius) in settlements) {
      cuts.addAll([centre - radius, centre + radius]);
    }
    final sorted = cuts.toList()..sort();
    final fine = <double>[];
    for (var i = 0; i + 1 < sorted.length; i++) {
      fine.add(sorted[i]);
      final gap = sorted[i + 1] - sorted[i];
      final n = (gap / 180).floor();
      for (var k = 1; k <= n; k++) {
        if (gap * k / (n + 1) > 20) fine.add(sorted[i] + gap * k / (n + 1));
      }
    }
    fine.add(total);
    final nodeAt = <double, int>{};
    for (final s in fine) {
      nodeAt[s] = node(at(s));
    }
    for (var i = 0; i + 1 < fine.length; i++) {
      final s0 = fine[i], s1 = fine[i + 1];
      final inner = <vm.Vector2>[];
      for (var s = s0 + 15; s < s1 - 5; s += 15) {
        inner.add(at(s));
      }
      final mid = (s0 + s1) / 2;
      final limit = inTown(mid) || inVillage(mid) ? townLimit : roadLimit;
      edge(nodeAt[s0]!, nodeAt[s1]!, inner, inTown(mid) ? townWidth : roadWidth, 4, 0, limit);
    }

    // Each coach company's yard: a parking lot by the road, its station
    // building behind it and a short lane between the lot and the road. The
    // coach leaves its own company's yard at the start of the leg and, at the
    // end, turns into the same company's yard to park.
    const roadHalf = townWidth / 2;
    for (final y in _yards(leg, total)) {
      final t = tangent(y.s), n = vm.Vector2(t.y, -t.x) * y.side.toDouble();
      final c = at(y.s) + n * (roadHalf + 14);
      final ring = [c - t * 16 - n * 9, c + t * 16 - n * 9, c + t * 16 + n * 9, c - t * 16 + n * 9];
      areas.add([
        'lot',
        [
          for (final p in ring) ...[_dm(p.x), _dm(p.y)],
        ],
        [0, 1, 2, 0, 2, 3],
      ]);
      // Lane: from the middle of the lot to the road, slightly angled.
      names.add(y.lane);
      final yard = node(c);
      final mid = at((y.s + y.joinS) / 2) + n * (roadHalf + 5);
      edge(yard, nodeAt[y.joinS]!, [mid], 8, 1, names.length - 1, 20);
    }

    // ---- Side streets (stop sign where they meet the national road).
    var street = 1;
    for (final e in side.entries) {
      final s = e.key;
      final n = nodeAt[s]!;
      final t = tangent(s);
      final normal = vm.Vector2(t.y, -t.x);
      final crossing = e.value == 2;
      for (final sgn in crossing ? [1, -1] : [e.value]) {
        final len = 80 + rng.nextDouble() * 60;
        final end = node(at(s) + normal * (len * sgn));
        final mid = at(s) + normal * (len * sgn * 0.5);
        edge(n, end, [mid], 7.5, 1, street, 30);
        final k = edges.length - 1;
        if (!crossing) stops.add([k, n]);
        if (!leg.isMayombe && (inTown(s) || inVillage(s))) {
          final size = _sizeOf(s < total / 2 ? leg.from.name : leg.to.name);
          _streetHouses(
            at(s),
            normal * sgn.toDouble(),
            len,
            t,
            rural: inVillage(s) || size == 0,
          );
        }
      }
      street = street % 4 + 1;
      if (crossing) lights.add(n);
    }

    // ---- Buildings along the road in towns and the village.
    for (final sgn in [1, -1]) {
      // Only Pointe-Noire and Brazzaville are cities; Dolisie and Nkayi are
      // towns; every other stop of the RN1 is a village of low houses.
      final a = _sizeOf(leg.from.name), b = _sizeOf(leg.to.name);
      _rowAlong(
        0,
        TripLeg._town - 20,
        sgn,
        big: a == 2,
        sparse: a == 0,
        town: a == 1,
        rural: a == 0,
      );
      _rowAlong(
        total - TripLeg._town + 20,
        total,
        sgn,
        big: b == 2,
        sparse: b == 0,
        town: b == 1,
        rural: b == 0,
      );
      for (final (centre, radius) in settlements) {
        _rowAlong(
          centre - radius,
          centre + radius,
          sgn,
          big: false,
          sparse: true,
          rural: true,
        );
      }
    }
    // A few farms in the countryside.
    for (
      var s = TripLeg._town + 200;
      s < total - TripLeg._town - 200;
      s += 260 + rng.nextDouble() * 300
    ) {
      if (inVillage(s)) continue;
      final sgn = rng.nextBool() ? 1 : -1;
      final t = tangent(s);
      _box(
        at(s) + vm.Vector2(t.y, -t.x) * (sgn * (16 + rng.nextDouble() * 10)),
        t,
        8,
        6,
        1,
        1,
      );
    }

    // ---- Landscape: grass or forest strips along the road, trees.
    final riverS = leg.river == null ? null : total * leg.river!.$1;
    for (var s = 0.0; s < total; s += 20) {
      final s1 = math.min(total, s + 20);
      if (riverS != null && (s + 10 - riverS).abs() < 30) continue;
      final kind = inTown((s + s1) / 2)
          ? 'lot'
          : (forestAt(s) ? 'park' : 'grass');
      for (final sgn in [1, -1]) {
        final a0 = at(s), a1 = at(s1);
        final t0 = tangent(s), t1 = tangent(s1);
        final n0 = vm.Vector2(t0.y, -t0.x) * sgn.toDouble(),
            n1 = vm.Vector2(t1.y, -t1.x) * sgn.toDouble();
        // From the road's edge outward: the grass used to start 6.5 m from
        // the centre, on the asphalt itself, and hid the outer lanes.
        final near = math.max(halfAt(s), halfAt(s1)) + 0.4;
        // The hillsides (relief.dart) cover the rest.
        final far = kind == 'lot' ? 30.0 : 60.0;
        final ring = [
          a0 + n0 * near,
          a1 + n1 * near,
          a1 + n1 * far,
          a0 + n0 * far,
        ];
        areas.add([
          kind,
          [
            for (final p in ring) ...[_dm(p.x), _dm(p.y)],
          ],
          [0, 1, 2, 0, 2, 3],
        ]);
      }
    }
    // Keep the existing collision-aware roadside trees. buildRelief blends
    // the hillside around their bases and adds elevated forest canopy.
    _trees();

    // ---- Places.
    final a = at(0), b = at(total);
    pois
      ..add([leg.from.name, 'town', _dm(a.x), _dm(a.y)])
      ..add([leg.to.name, 'town', _dm(b.x), _dm(b.y)])
      ..add([
        'Station-service',
        'fuel',
        _dm(at(300).x + perp.x * 14),
        _dm(at(300).y + perp.y * 14),
      ]);
    for (var i = 0; i < settlements.length; i++) {
      final p = at(settlements[i].$1);
      pois.add([
        i.isEven ? 'Village' : 'Hameau',
        'village',
        _dm(p.x),
        _dm(p.y),
      ]);
    }
    // The station buildings stand beside their yard, on the side the lane
    // turns toward, entrance toward the road: the coach pulls out past its
    // station at the start, and sees it ahead before turning in at the end
    // (city_world.dart places the company's model on each). Behind the yard
    // they stood behind the chase camera, out of sight.
    for (final y in _yards(leg, total)) {
      final t = tangent(y.s), n = vm.Vector2(t.y, -t.x) * y.side.toDouble();
      final p = at(y.s) + n * (roadHalf + 14 + 6) + t * 36;
      pois.add([y.station, 'bus_station', _dm(p.x), _dm(p.y)]);
    }
    final river = leg.river;
    if (river != null && riverS != null) {
      // The river: a winding band of water across the road, 26 m wide,
      // under the bridge (city_exam builds the bridge on the 'river' place).
      final c = at(riverS), t = tangent(riverS);
      final n = vm.Vector2(t.y, -t.x);
      final ring = <vm.Vector2>[], back = <vm.Vector2>[];
      for (var o = -300.0; o <= 300.0; o += 20) {
        final mid = c + n * o + t * (22 * math.sin(o / 70 + _phase[3]));
        ring.add(mid + t * 13);
        back.add(mid - t * 13);
      }
      final pts = [...ring, ...back.reversed];
      final m = ring.length;
      final tris = <int>[];
      for (var i = 0; i + 1 < m; i++) {
        final a = i, b = i + 1, cc = 2 * m - 2 - i, d = 2 * m - 1 - i;
        tris.addAll([a, b, cc, a, cc, d]);
      }
      areas.add([
        'water',
        [for (final p in pts) ...[_dm(p.x), _dm(p.y)]],
        tris,
      ]);
      pois.add([river.$2, 'river', _dm(c.x), _dm(c.y)]);
    }
    for (final (f, title, _) in leg.infos) {
      final s = total * f;
      final t = tangent(s);
      final p = at(s) + vm.Vector2(t.y, -t.x) * 10;
      pois.add([title, 'info', _dm(p.x), _dm(p.y)]);
    }
    final toll = leg.toll;
    if (toll != null) {
      // The toll plaza stands across the road, two thirds of the way along.
      final p = at(total * 0.68);
      pois.add([toll, 'toll', _dm(p.x), _dm(p.y)]);
    }
    // A toll at the way out of the departure town and at the way into the
    // arrival town, just past the town limit: every driver must stop there.
    for (final (s, name) in [
      (TripLeg._town + TripLeg.tollPastLimit, 'Péage de sortie ${leg.from.name}'),
      (total - TripLeg._town - TripLeg.tollPastLimit, 'Péage d\'entrée ${leg.to.name}'),
    ]) {
      final p = at(s);
      pois.add([name, 'toll', _dm(p.x), _dm(p.y)]);
    }

    var x0 = double.infinity,
        z0 = double.infinity,
        x1 = -double.infinity,
        z1 = -double.infinity;
    for (final p in nodes) {
      x0 = math.min(x0, p.x);
      z0 = math.min(z0, p.y);
      x1 = math.max(x1, p.x);
      z1 = math.max(z1, p.y);
    }
    return {
      'name': '${leg.from.name} → ${leg.to.name}',
      'attribution': 'Mopila',
      'trip': true,
      'origin': [leg.from.lat, leg.from.lon],
      'bounds': [_dm(x0 - 60), _dm(z0 - 60), _dm(x1 + 60), _dm(z1 + 60)],
      'nodes': [
        for (final p in nodes) ...[_dm(p.x), _dm(p.y)],
      ],
      'names': names,
      'edges': edges,
      'lights': lights,
      'lightSource': [for (final _ in lights) 'sim'],
      'stops': stops,
      'yields': <List<int>>[],
      'buildings': buildings,
      'areas': areas,
      'sea': <dynamic>[],
      'rails': <dynamic>[],
      'trees': trees,
      'pois': pois,
      // Road height every 10 m: x, z, height (decimetres).
      'elev': [
        for (var i = 0; i < profile.length; i++) ...[
          _dm(at(i * _elevStep).x),
          _dm(at(i * _elevStep).y),
          _dm(profile[i]),
        ],
      ],
    };
  }

  /// A building centred at [c], facing along [t]: a plain rectangle, or for
  /// houses one time in three an L-shaped plan (a wing at the back), so the
  /// streets do not repeat the same box.
  void _box(
    vm.Vector2 c,
    vm.Vector2 t,
    double w,
    double d,
    int floors,
    int style,
  ) {
    final n = vm.Vector2(t.y, -t.x);
    final hw = t * (w / 2), hd = n * (d / 2);
    List<vm.Vector2> ring;
    List<int> tris;
    final shape = style == 1 && w > 8 ? rng.nextInt(3) : 0;
    if (shape == 1) {
      // L: full width at the front, a narrower wing at the back on one side.
      final cut = 0.4 + rng.nextDouble() * 0.2,
          back = 0.35 + rng.nextDouble() * 0.2;
      final side = rng.nextBool() ? 1.0 : -1.0;
      final o = c - hw * side - hd;
      final tt = t * side;
      vm.Vector2 at(double x, double y) => o + tt * (x * w) + n * (y * d);
      ring = [
        at(0, 0),
        at(1, 0),
        at(1, 1 - back),
        at(cut, 1 - back),
        at(cut, 1),
        at(0, 1),
      ];
      // Fan from the inner-corner-free vertex 0 (the L is star-shaped from it).
      tris = [0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 5];
    } else {
      ring = [c - hw - hd, c + hw - hd, c + hw + hd, c - hw + hd];
      tris = [0, 1, 2, 0, 2, 3];
    }
    // Counter-clockwise (x east, z north).
    var area = 0.0;
    for (var i = 0; i < ring.length; i++) {
      final p = ring[i], q = ring[(i + 1) % ring.length];
      area += p.x * q.y - q.x * p.y;
    }
    if (area < 0) {
      ring = ring.reversed.toList();
      final k = ring.length - 1;
      tris = [for (final i in tris) k - i];
    }
    final h = floors * 3.1 + rng.nextDouble() * 0.7;
    buildings.add([
      _dm(h),
      style,
      [
        for (final p in ring) ...[_dm(p.x), _dm(p.y)],
      ],
      tris,
    ]);
    _obstacles.add(c);
  }

  /// Shops and houses lining the road between [s0] and [s1] on side [sgn].
  /// 2: city (Pointe-Noire, Brazzaville), 1: town (Dolisie, Nkayi),
  /// 0: village.
  static int _sizeOf(String name) {
    final n = name.toLowerCase();
    if (n.contains('pointe-noire') || n.contains('brazzaville')) return 2;
    if (n.contains('dolisie') || n.contains('nkayi')) return 1;
    return 0;
  }

  /// No roadside houses on a coach yard, its station or a toll plaza.
  bool _nearAgency(double s) =>
      _yards(leg, total).any((y) => (s - (y.s + 20)).abs() < 52) ||
      [
        TripLeg._town + TripLeg.tollPastLimit,
        total - TripLeg._town - TripLeg.tollPastLimit,
        if (leg.toll != null) total * 0.68,
      ].any((t) => (s - t).abs() < 40);

  void _rowAlong(
    double s0,
    double s1,
    int sgn, {
    required bool big,
    bool sparse = false,
    bool town = false,
    bool rural = false,
  }) {
    var s = s0 + 8;
    while (s < s1 - 8) {
      final w = rural ? 5.5 + rng.nextDouble() * 7.5 : 8 + rng.nextDouble() * 7;
      final d = rural ? 4.5 + rng.nextDouble() * 5.5 : 8 + rng.nextDouble() * 6;
      final nearStreet = [
        130.0,
        250.0,
        380.0,
        total - 130,
        total - 250,
        total - 380,
        total / 2 - 90,
        total / 2 + 70,
      ].any((j) => (j - s).abs() < w / 2 + 9);
      if (!nearStreet &&
          !_nearAgency(s) &&
          (!sparse || rng.nextDouble() < 0.6)) {
        final t = tangent(s);
        final setback = (big ? 5.5 : 4.0) + 5.5 + d / 2 + rng.nextDouble() * 2;
        final c = at(s) + vm.Vector2(t.y, -t.x) * (setback * sgn);
        final floors = rural
            ? 1
            : big
            ? 1 + rng.nextInt(rng.nextDouble() < 0.3 ? 4 : 2)
            : town
            ? (rng.nextDouble() < 0.25 ? 2 : 1)
            : 1;
        final style = rural
            ? [9, 9, 9, 10, 10, 1][rng.nextInt(6)]
            : big
            ? [1, 1, 3, 3, 2, 4][rng.nextInt(6)]
            : town
            ? [1, 1, 3, 2][rng.nextInt(4)]
            : (rng.nextDouble() < 0.2 ? 2 : 1);
        _box(c, t, w, d, floors, style);
      }
      s += w + (sparse ? 10 + rng.nextDouble() * 18 : 2 + rng.nextDouble() * 5);
    }
  }

  /// Houses on both sides of a side street from [start] along [normal].
  void _streetHouses(
    vm.Vector2 start,
    vm.Vector2 normal,
    double len,
    vm.Vector2 roadDir, {
    bool rural = false,
  }) {
    for (var d = 22.0; d < len - 6; d += (rural ? 14 : 16) + rng.nextDouble() * 6) {
      for (final sgn in [1, -1]) {
        if (rng.nextDouble() < (rural ? 0.35 : 0.25)) continue;
        // A village: small earth-brick or plank houses with thatch or sheet
        // roofs, set back irregularly in their yard.
        final c = start + normal * d + roadDir * (sgn * (3.25 + 3 + (rural ? 4 + rng.nextDouble() * 5 : 5)));
        _box(
          c,
          normal,
          rural ? 5.5 + rng.nextDouble() * 4 : 8 + rng.nextDouble() * 6,
          rural ? 4.5 + rng.nextDouble() * 3 : 7 + rng.nextDouble() * 3,
          rural ? 1 : (rng.nextDouble() < 0.3 ? 2 : 1),
          rural ? [9, 9, 10, 10, 1][rng.nextInt(5)] : (rng.nextDouble() < 0.15 ? 2 : 1),
        );
      }
    }
  }

  void _trees() {
    var count = 0;
    for (var s = 30.0; s < total - 30 && count < 2600; s += 1) {
      final town = inTown(s) || inVillage(s);
      final forest = forestAt(s);
      final density = town ? 0.04 : (forest ? 0.9 : 0.22);
      if (rng.nextDouble() > density) continue;
      final r = leg.river;
      if (r != null && (s - total * r.$1).abs() < 40) continue; // the river
      final t = tangent(s);
      final n = vm.Vector2(t.y, -t.x);
      final sgn = rng.nextBool() ? 1 : -1;
      final dist =
          halfAt(s) + (town ? 2.5 : 5.0) +
          math.pow(rng.nextDouble(), forest ? 1.2 : 0.8) * (forest ? 120 : 160);
      final p = at(s) + n * (dist * sgn);
      if (_obstacles.any((o) => (o - p).length2 < 120)) continue;
      trees.addAll([_dm(p.x), _dm(p.y)]);
      count++;
    }
  }
}

/// Builds the drivable map of a leg.
CityMap tripMap(TripLeg leg) => CityMap.fromJson(leg.buildJson());
