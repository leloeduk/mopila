import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../app_state.dart';
import '../game/builders.dart' show GameAssets;
import '../services/ads.dart';
import '../services/company.dart';
import '../services/sound/sound.dart';
import '../world/billboards.dart';
import '../world/regions.dart';
import '../world/road_trip.dart';
import 'city_map.dart';
import 'city_world.dart';
import 'drive_game.dart';
import 'people.dart';
import 'traffic.dart';

/// Where the player is on the road graph.
class Track {
  Track(this.edge, this.s, this.lateral, this.dist, this.forward);
  final Edge edge;
  final double s, lateral, dist;
  final bool forward; // travelling a→b

  int get ahead => forward ? edge.b : edge.a;
  int get behind => forward ? edge.a : edge.b;

  /// Lateral offset with positive = right of the direction of travel.
  double get side => forward ? lateral : -lateral;
}

/// What the drive is about.
enum MissionKind {
  exam(L('Examen de conduite', 'Driving test')),
  free(L('Conduite libre', 'Free drive')),
  taxi(L('Taxi', 'Taxi')),
  delivery(L('Livraison', 'Delivery')),
  bus(L('Transport en commun', 'Public transport')),
  trip(L('Voyage', 'Road trip'));

  const MissionKind(this.label);
  final L label;

  /// Professional modules (scored on smooth, safe driving).
  bool get pro => this == taxi || this == delivery || this == bus;
}

/// A drive: the map (a city or a national road leg) and the job to do.
class Mission {
  const Mission(this.kind, {this.city, this.leg, this.destination, this.destPos, this.startPos});
  final MissionKind kind;

  /// City map (ignored for a trip).
  final CityInfo? city;
  final TripLeg? leg;

  /// Free drive: name of the place to drive to (from the city map).
  final String? destination;

  /// Free drive: a point picked on the plan (overrides a named place) and the
  /// point to start from. Metres, x = east, y = north.
  final vm.Vector2? destPos, startPos;

  CityInfo get cityOrDefault => city ?? AppState.instance.city;
}

/// Parsed maps kept between drives (and preloaded in the background).
final Map<String, Future<CityMap>> _mapCache = {};

/// Loads (once) the street map of [c].
Future<CityMap> loadCityMap(CityInfo c) {
  final f = _mapCache.putIfAbsent(c.id, () => CityMap.load(c.asset));
  unawaited(f.then<void>((_) {}, onError: (Object _) => _mapCache.remove(c.id)));
  return f;
}

/// A drive on a real map: the driving test, free driving, professional
/// missions (several stops) or a leg of a national road.
class CityCourse extends Course {
  CityCourse({this.seed, Mission? mission}) : mission = mission ?? Mission(MissionKind.exam, city: AppState.instance.city);
  final int? seed;
  final Mission mission;

  late CityMap map;
  late CityWorld world;
  CityWorld? _world; // null until built (dispose may come first)
  late Traffic traffic;
  late Pedestrians pedestrians;
  late DriveGame _g;
  late math.Random _rng;

  List<RouteStep> route = [];
  int step = 0;
  late int goalNode;
  late Poi goal;

  /// Every place to reach, in order ([goal] is `stops[stopIndex]`).
  final List<Poi> stops = [];
  int stopIndex = 0;
  double _stopWait = 0;
  Track? track;
  /// Times the driver left the planned route (3 stops the drive).
  int detours = 0;
  double _offRoute = 0, _speeding = 0, _speedCool = 0, _wrongWay = 0, _leftSide = 0, _leftCool = 0;
  double _offRoad = 0, _offRoadCool = 0, _hitCool = 0, _endTimer = -1, _buildingCool = 0;
  int _sawIndicator = 0;
  final Map<int, double> _lineDist = {};
  final Map<int, double> _minSpeedBefore = {};
  double elapsed = 0;
  double _meters = 0;
  int _driven = 0;

  /// Professional smoothness counters.
  int harshBrakes = 0, sharpTurns = 0;
  double _brakeHeld = 0, _turnCool = 0;
  double get timeLimit => switch (mission.kind) {
    MissionKind.exam => 15 * 60.0,
    MissionKind.free => 60 * 60.0,
    _ => 25 * 60.0,
  };
  Node? _beacon;
  bool arrived = false;

  /// Every stop reached (the last one with the car stopped).
  bool completed = false;

  MissionKind get kind => mission.kind;
  String get placeName => mission.leg != null ? app.t(mission.leg!.title) : mission.cityOrDefault.name;
  AppState get app => AppState.instance;

  @override
  Stage get stage => Stage.city;

  @override
  bool get recordsStage => kind == MissionKind.exam;

  @override
  L get title => L('${kind.label.fr} — $placeName', '${kind.label.en} — $placeName');

  /// What a stop is called for this mission.
  L _stopName(int i) => switch (kind) {
    MissionKind.taxi => i.isEven ? const L('Prendre le client', 'Pick up the passenger') : const L('Déposer le client', 'Drop off the passenger'),
    MissionKind.delivery => const L('Livrer le colis', 'Deliver the parcel'),
    MissionKind.bus => const L('Arrêt de bus', 'Bus stop'),
    _ => const L('Destination', 'Destination'),
  };

  @override
  List<L> get briefing {
    final dest = stops.isEmpty ? '' : stops.last.name;
    final common = <L>[
      L('Roulez à droite, respectez les limitations (${mission.cityOrDefault.country.townLimit} km/h en ville).',
          'Keep right and respect speed limits (${mission.cityOrDefault.country.townLimit} km/h in town).'),
      const L('Feux, STOP, cédez-le-passage, priorité à droite : tout est noté.', 'Lights, STOP, give way, priority to the right: everything is marked.'),
      const L('Mettez le clignotant avant chaque changement de direction.', 'Use your indicator before every turn.'),
    ];
    return switch (kind) {
      MissionKind.exam => [
        L('L\'inspecteur vous guide jusqu\'à : $dest. Suivez ses indications et le plan.',
            'The examiner guides you to: $dest. Follow the directions and the map.'),
        ...common,
        const L('Une collision, un feu rouge ou un STOP grillé est éliminatoire.', 'A crash, a red light or a missed STOP fails the test.'),
        const L('Réussite : aucune faute éliminatoire et 5 points de pénalité au plus.', 'Pass: no disqualifying fault and at most 5 penalty points.'),
      ],
      MissionKind.free => [
        L('Destination : $dest. Le GPS vous guide ; changez de route quand vous voulez.', 'Destination: $dest. The GPS guides you; take any road you like.'),
        ...common,
      ],
      MissionKind.taxi => [
        L('${stops.length ~/ 2} courses : prenez chaque client puis déposez-le à sa destination.',
            '${stops.length ~/ 2} rides: pick up each passenger, then drop them at their destination.'),
        const L('Arrêtez-vous complètement 2 secondes à chaque point.', 'Stop completely for 2 seconds at each point.'),
        const L('Le client note votre confort : pas de freinage brusque, pas de virage trop rapide.', 'The passenger rates comfort: no harsh braking, no fast cornering.'),
        ...common,
      ],
      MissionKind.delivery => [
        L('${stops.length} colis à livrer dans l\'ordre. Le temps compte, la sécurité plus encore.',
            '${stops.length} parcels to deliver in order. Time counts, safety even more.'),
        const L('Arrêtez-vous complètement 2 secondes à chaque adresse.', 'Stop completely for 2 seconds at each address.'),
        ...common,
      ],
      MissionKind.bus => [
        L('Ligne de ${stops.length} arrêts. Marquez un arrêt complet de 3 secondes à chacun.',
            'A line of ${stops.length} stops. Stop completely for 3 seconds at each.'),
        const L('Vos passagers sont debout : conduite souple, freinage anticipé.', 'Passengers are standing: drive smoothly, brake early.'),
        ...common,
      ],
      MissionKind.trip => [
        L('Route nationale vers $dest (${mission.leg!.realKm.round()} km réels, raccourcis).',
            'National road to $dest (${mission.leg!.realKm.round()} real km, shortened).'),
        L('Hors agglomération : ${mission.leg!.corridor.country.roadLimit} km/h. Dans les villes et villages : ${mission.leg!.corridor.country.townLimit} km/h.',
            'Out of town: ${mission.leg!.corridor.country.roadLimit} km/h. In towns and villages: ${mission.leg!.corridor.country.townLimit} km/h.'),
        const L('Attention aux camions, aux motos et aux piétons en traversant les villages.', 'Watch for trucks, motorbikes and pedestrians through villages.'),
        const L('Garez-vous à l\'arrivée pour terminer l\'étape.', 'Pull over at arrival to finish the leg.'),
      ],
    };
  }

  @override
  Future<void> build(DriveGame g) async {
    _g = g;
    _rng = math.Random(seed ?? DateTime.now().millisecondsSinceEpoch);
    final leg = mission.leg;
    // The players' ads (approved ones, plus the player's own) are fetched
    // while the city is being built.
    final adsLoading = leg != null ? Future.value(const <UserAd>[]) : AdService.instance.forCity();
    final clock = Stopwatch()..start();
    void lap(String step) => debugPrint('Chargement $step : ${clock.elapsedMilliseconds} ms');
    map = leg != null ? tripMap(leg) : await loadCityMap(mission.cityOrDefault);
    lap('carte');
    world = _world = CityWorld(map, g.mats, g.signs);
    await world.build();
    lap('ville');
    g.scene.add(world.root);
    _plan();
    // Build the streets around the start before the car appears; the rest
    // of the city is built around the car while driving.
    final (startPos, _) = _startPose();
    await world.loadAround(startPos);
    lap('tuiles (${world.tileCount})');
    // Billboards, with the players' ads (approved ones, plus the player's own).
    // Never hold the start for long: without an answer the usual boards stay
    // (the answer is kept for the next drive).
    final ads = await adsLoading.timeout(const Duration(milliseconds: 1200), onTimeout: () => const <UserAd>[]);
    g.scene.add(await buildBillboards(
      map,
      g.mats,
      near: startPos,
      radius: map.tiled ? CityWorld.keepRadius : 1400,
      ads: ads,
    ));
    lap('panneaux pub');
    final people = PeopleKit();
    traffic = Traffic(g, world, taxi: leg != null ? null : mission.cityOrDefault.id, highway: leg != null, people: people)..build();
    pedestrians = Pedestrians(world, people, g.scene, count: GameAssets.mobile ? 16 : 30);
    lap('trafic et pietons');
    _beacon = Node()
      ..add(Node(mesh: Mesh(CylinderGeometry(bottomRadius: 1.2, topRadius: 1.2, height: 0.12, radialSegments: 24), g.mats.goal))
        ..position = vm.Vector3(0, 0.06, 0))
      ..add(Node(mesh: Mesh(CylinderGeometry(bottomRadius: 0.15, topRadius: 0.15, height: 14, radialSegments: 8), g.mats.goal))
        ..position = vm.Vector3(0, 7, 0));
    g.scene.add(_beacon!);
  }

  static const _destKinds = {
    'station', 'courthouse', 'school', 'hospital', 'bank', 'post_office', 'police',
    'place_of_worship', 'marketplace', 'townhall', 'university', 'clinic', 'fuel',
    'restaurant', 'pharmacy', 'cafe', 'bar', 'college', 'cinema', 'library', 'bus_station',
  };

  /// Places reachable by road near [p].
  bool _reachable(Poi p) => (map.nodes[map.nearestNode(p.pos)] - p.pos).length < 60;

  void _plan() {
    if (kind == MissionKind.trip) {
      // From the departure town to the arrival town.
      final first = map.edges.first;
      final last = map.edges.where((e) => e.rank >= 4).last;
      final end = map.pois.firstWhere((p) => p.kind == 'town' && p.name == mission.leg!.to.name);
      stops.add(end);
      goal = end;
      goalNode = last.b;
      route = [RouteStep(first, first.a, first.b), ...?map.route(first.b, goalNode)];
      return;
    }
    final centre = map.home;
    var starts = <Edge>[];
    for (final (rank, len, radius) in [(3, 70.0, 900.0), (2, 50.0, 1200.0), (1, 30.0, 1e9)]) {
      starts = map.edges
          .where((e) => e.drivable && !e.roundabout && e.rank >= rank && e.length > len && (e.at(e.length / 2) - centre).length < radius)
          .toList();
      if (starts.length >= 3) break;
    }
    final sp = mission.startPos;
    if (sp != null) {
      final near = map
          .edgesNear(sp, 300)
          .where((e) => e.drivable && !e.roundabout && e.length > 15)
          .toList()
        ..sort((a, b) => (a.at(a.length / 2) - sp).length.compareTo((b.at(b.length / 2) - sp).length));
      if (near.isNotEmpty) starts = near.take(1).toList();
    }
    var dests = map.pois.where((p) => _destKinds.contains(p.kind) && _reachable(p)).toList();
    if (dests.length < 4) dests = map.pois.where(_reachable).toList();
    if (dests.isEmpty) {
      // A map without named places: invent addresses at road ends.
      dests = [
        for (final e in map.edges.where((e) => e.drivable && e.rank >= 1).take(400).toList()..shuffle(_rng))
          Poi(e.name ?? app.tr('Adresse', 'Address'), 'address', map.nodes[e.b]),
      ].take(12).toList();
    }
    final count = switch (kind) {
      MissionKind.taxi => 6,
      MissionKind.delivery => 4,
      MissionKind.bus => 5,
      _ => 1,
    };
    final (minLen, maxLen) = switch (kind) {
      MissionKind.exam || MissionKind.free => (1100.0, 2600.0),
      MissionKind.bus => (350.0, 900.0),
      _ => (450.0, 1500.0),
    };
    // On a whole city, only places that can be within reach of the start.
    final local = dests.where((p) => (p.pos - centre).length < maxLen + 1500).toList();
    if (local.length >= 4) dests = local;
    final wanted = mission.destPos != null
        ? Poi(mission.destination ?? app.tr('Destination', 'Destination'), 'address', mission.destPos!)
        : (mission.destination == null ? null : map.pois.where((p) => p.name == mission.destination).firstOrNull);
    for (var attempt = 0; attempt < 80; attempt++) {
      final relax = attempt > 50;
      final e = starts[_rng.nextInt(starts.length)];
      final fromA = !e.oneWay ? _rng.nextBool() : true;
      final from = fromA ? e.a : e.b, ahead = e.other(from);
      var node = ahead;
      final picked = <Poi>[];
      final steps = <RouteStep>[RouteStep(e, from, ahead)];
      var ok = true;
      for (var i = 0; i < count; i++) {
        final p = wanted ?? dests[_rng.nextInt(dests.length)];
        if (picked.contains(p) && wanted == null) {
          ok = false;
          break;
        }
        final n = map.nearestNode(p.pos);
        final r = map.route(node, n, maxCost: wanted == null && !relax ? maxLen * 1.45 : double.infinity);
        if (r == null || (r.isEmpty && wanted == null)) {
          ok = false;
          break;
        }
        final len = r.fold(0.0, (a, s) => a + s.edge.length);
        if (wanted == null && !relax && (len < minLen || len > maxLen)) {
          ok = false;
          break;
        }
        picked.add(p);
        steps.addAll(r);
        node = n;
      }
      if (!ok) continue;
      stops.addAll(picked);
      goal = stops.first;
      goalNode = map.nearestNode(goal.pos);
      // Route to the first stop only; the next legs are planned on arrival.
      final firstLeg = map.route(ahead, goalNode) ?? const <RouteStep>[];
      route = [RouteStep(e, from, ahead), ...firstLeg];
      return;
    }
    // Fallback: any reachable node.
    final e = starts.first;
    goal = wanted ?? dests.first;
    stops.add(goal);
    goalNode = map.nearestNode(goal.pos);
    route = [RouteStep(e, e.a, e.b), ...?map.route(e.b, goalNode)];
  }

  /// Plans the drive from where the car is to the next stop.
  void _nextStop() {
    stopIndex++;
    goal = stops[stopIndex];
    goalNode = map.nearestNode(goal.pos);
    arrived = false;
    _stopWait = 0;
    final gp = map.nodes[goalNode];
    _beacon!.position = vm.Vector3(gp.x, 0, gp.y);
    final t = track;
    if (t != null) {
      final r = map.route(t.ahead, goalNode);
      if (r != null) {
        route = [RouteStep(t.edge, t.behind, t.ahead), ...r];
        step = 0;
        return;
      }
    }
    final n = map.nearestNode(_g.pos);
    route = map.route(n, goalNode) ?? route;
    step = 0;
  }

  /// Free drive: a new destination picked on the map. Plans the route from
  /// where the car is; false if no road leads there.
  bool goTo(Poi p) {
    if (kind != MissionKind.free) return false;
    final n = map.nearestNode(p.pos);
    final t = track;
    List<RouteStep>? r;
    if (t != null) {
      final rest = map.route(t.ahead, n);
      if (rest != null) r = [RouteStep(t.edge, t.behind, t.ahead), ...rest];
    }
    r ??= map.route(map.nearestNode(_g.pos), n);
    if (r == null || r.isEmpty) return false;
    stops
      ..clear()
      ..add(p);
    stopIndex = 0;
    goal = p;
    goalNode = n;
    arrived = false;
    completed = false;
    _stopWait = 0;
    route = r;
    step = 0;
    final gp = map.nodes[goalNode];
    _beacon?.position = vm.Vector3(gp.x, 0, gp.y);
    return true;
  }

  /// Route length left, in metres (for the map).
  double get routeLeft {
    var d = 0.0;
    for (var i = step; i < route.length; i++) {
      d += route[i].edge.length;
    }
    return d;
  }

  /// Where the car starts: on the first road of the route, in its lane.
  (vm.Vector2, double) _startPose() {
    final first = route.first;
    final e = first.edge;
    final fwd = first.from == e.a;
    final s = fwd ? e.length * 0.25 : e.length * 0.75;
    var d = e.dirAt(s);
    if (!fwd) d = -d;
    final p = e.at(s) + vm.Vector2(d.y, -d.x) * (CityWorld.laneOffset(e) + (e.oneWay ? e.width / 4 : 0.4));
    return (p, math.atan2(d.x, d.y));
  }

  @override
  void start(DriveGame g) {
    final (p, heading) = _startPose();
    g.placeCar(p, heading);
    step = 0;
    final gp = map.nodes[goalNode];
    _beacon!.position = vm.Vector3(gp.x, 0, gp.y);
    traffic.clear();
    pedestrians.clear();
    // Fill the streets before the car moves.
    for (var i = 0; i < 40; i++) {
      traffic.update(0.5);
      pedestrians.update(p, 0.5);
    }
    world.updateLights(0);
  }

  @override
  void dispose() => _world?.dispose();

  @override
  Course fresh() => CityCourse(mission: mission);

  // ------------------------------------------------------------ guidance

  int _turnAt(int i) {
    if (i + 1 >= route.length) return 3;
    final a = route[i], b = route[i + 1];
    if (b.edge.roundabout && !a.edge.roundabout) return 2;
    final deg = (map.incident[a.to] ?? const []).where((e) => e.drivable).length;
    final ang = turnAngle(map.arriveDir(a.edge, a.to), map.leaveDir(b.edge, a.to));
    if (deg < 3 && ang.abs() < 1.2) return 0;
    if (ang.abs() < 0.5) return 0;
    return ang > 0 ? 1 : -1;
  }

  int _exitNumber(int entry) {
    var exits = 0;
    for (var k = entry + 1; k < route.length && route[k].edge.roundabout; k++) {
      final node = route[k].to;
      final outs = (map.incident[node] ?? const <Edge>[])
          .where((e) => !e.roundabout && e.drivable && map.canDrive(e, node))
          .length;
      if (k + 1 < route.length && !route[k + 1].edge.roundabout) return exits + 1;
      exits += outs > 0 ? 1 : 0;
    }
    return math.max(1, exits);
  }

  @override
  Guidance? get guidance {
    final app = AppState.instance;
    if (arrived) {
      return Guidance(text: app.tr('Garez-vous à droite et arrêtez-vous', 'Pull over on the right and stop'), turn: 3);
    }
    final t = track;
    var dist = 0.0;
    if (t != null && identical(t.edge, route[step].edge)) {
      dist = t.forward ? t.edge.length - t.s : t.s;
    } else {
      dist = (map.nodes[route[step].to] - _g.pos).length;
    }
    for (var i = step; i < route.length; i++) {
      final turn = _turnAt(i);
      if (turn != 0) {
        final next = i + 1 < route.length ? route[i + 1].edge.name : goal.name;
        final text = switch (turn) {
          1 => app.tr('Tournez à droite', 'Turn right'),
          -1 => app.tr('Tournez à gauche', 'Turn left'),
          2 => app.tr('Au rond-point, prenez la ${_ord(_exitNumber(i), true)} sortie',
              'At the roundabout, take the ${_ord(_exitNumber(i), false)} exit'),
          _ => '${app.t(_stopName(stopIndex))} : ${goal.name}',
        };
        return Guidance(text: text, distance: dist, turn: turn, street: turn == 3 ? null : next);
      }
      if (i + 1 < route.length) dist += route[i + 1].edge.length;
    }
    return Guidance(text: goal.name, distance: dist, turn: 3);
  }

  static String _ord(int n, bool fr) {
    if (fr) return n == 1 ? '1re' : '${n}e';
    return switch (n) { 1 => '1st', 2 => '2nd', 3 => '3rd', _ => '${n}th' };
  }

  @override
  int? get speedLimit => track?.edge.maxSpeed ?? 50;

  /// Remaining route as polylines (for the mini-map).
  List<List<vm.Vector2>> get routeLines => [
    for (var i = step; i < route.length; i++) route[i].edge.pts,
  ];

  // ------------------------------------------------------------ marking

  Track? _locate() {
    final near = map.nearestEdge(_g.pos, radius: 12);
    if (near == null) return null;
    final e = near.edge;
    if (near.dist > e.width / 2 + 8) return null;
    final fwd = _g.forward.dot(e.dirAt(near.s)) >= 0;
    // While reversing, the direction of travel is behind the car.
    final travelFwd = _g.speed < -0.2 ? !fwd : fwd;
    return Track(e, near.s, near.lateral, near.dist, travelFwd);
  }

  @override
  void update(DriveGame g, double dt) {
    world.stream(g.pos);
    world.updateLights(g.time);
    traffic.update(dt);
    pedestrians.update(g.pos, dt);
    if (g.phase != DrivePhase.driving) return;
    elapsed += dt;
    // Distance driven (counts for challenges and badges, per 100 m).
    _meters += g.speed.abs() * dt;
    if (_meters >= 100) {
      _meters -= 100;
      _driven += 100;
      AppState.instance
        ..event('meters', 100)
        ..event(mission.leg == null ? 'city_${mission.cityOrDefault.id}' : 'road_meters', 100)
        ..addXp(2);
      if (g.isNight && _driven == 500) AppState.instance.event('night_drive');
    }
    if (_endTimer >= 0) {
      _endTimer -= dt;
      if (_endTimer < 0) g.finish();
      return;
    }
    _hitCool = math.max(0, _hitCool - dt);
    _speedCool = math.max(0, _speedCool - dt);
    _leftCool = math.max(0, _leftCool - dt);
    _offRoadCool = math.max(0, _offRoadCool - dt);
    _buildingCool = math.max(0, _buildingCool - dt);
    final t = track = _locate();

    // Collision with another road user.
    final hit = traffic.hitPlayer();
    if (hit != null && _hitCool <= 0) {
      _hitCool = 3;
      g.crashSound(math.max(g.speed.abs(), hit.speed.abs() + 3));
      g.speed = 0;
      hit.speed = 0;
      _fault(const L('Collision avec un autre usager', 'Collision with another road user'), Severity.eliminatory);
    }

    if (t != null) {
      _junctionChecks(t);
      _laneChecks(t, dt);
      _progress(t, dt);
    } else {
      _offRoad += dt;
    }

    // Off the carriageway (pavement, verge).
    final onRoad = t != null && (t.dist <= t.edge.width / 2 + 0.6 || _nearJunction(g.pos));
    if (!onRoad && g.speed.abs() > 1) {
      _offRoad += dt;
      if (_offRoad > 0.6 && _offRoadCool <= 0) {
        _offRoadCool = 8;
        _fault(const L('Sortie de chaussée / trottoir', 'Left the carriageway / kerb'), Severity.minor);
      }
    } else {
      _offRoad = 0;
    }

    // Speed.
    final limit = speedLimit ?? 50;
    final over = g.kmh - limit;
    if (over > 5) {
      _speeding += dt;
      if (_speedCool <= 0 && (_speeding > 2.5 || over > 20)) {
        _speedCool = 12;
        _fault(
          L('Excès de vitesse (${g.kmh.round()} km/h pour $limit)', 'Speeding (${g.kmh.round()} km/h in a $limit zone)'),
          over > 20 ? Severity.serious : Severity.minor,
        );
      }
    } else {
      _speeding = 0;
    }

    // Comfort (professional modules): long hard braking, fast cornering.
    if (kind.pro) {
      _turnCool = math.max(0, _turnCool - dt);
      if (g.brake && g.speed > 9.7) {
        _brakeHeld += dt;
        if (_brakeHeld > 1.0 && _brakeHeld - dt <= 1.0) {
          harshBrakes++;
          g.say(app.tr('Freinage brusque : anticipez !', 'Harsh braking: anticipate!'), color: const Color(0xFFFFC107));
        }
      } else {
        _brakeHeld = 0;
      }
      final lateral = g.speed * g.speed / g.wheelBase * math.tan(g.steer);
      if (lateral.abs() > 3.6 && _turnCool <= 0) {
        _turnCool = 4;
        sharpTurns++;
        g.say(app.tr('Virage trop rapide : les passagers sont secoués', 'Cornering too fast: passengers shaken'),
            color: const Color(0xFFFFC107));
      }
    }

    // Arrival at the current stop.
    final toGoal = (map.nodes[goalNode] - g.pos).length;
    if (step >= route.length - 1 && toGoal < 30) {
      if (!arrived) {
        arrived = true;
        g.say(switch (kind) {
          MissionKind.taxi || MissionKind.delivery || MissionKind.bus =>
            '${app.t(_stopName(stopIndex))} : ${app.tr('arrêtez-vous', 'stop here')}',
          _ => app.tr('Vous êtes arrivé. Garez-vous et arrêtez-vous.', 'You have arrived. Pull over and stop.'),
        });
      }
      if (g.kmh < 1) {
        _stopWait += dt;
        final need = kind == MissionKind.bus ? 3.0 : (kind.pro ? 2.0 : 0.0);
        if (_stopWait >= need) {
          if (stopIndex < stops.length - 1) {
            g.say(
              switch (kind) {
                MissionKind.taxi => stopIndex.isEven
                    ? app.tr('Client à bord. Direction : ${stops[stopIndex + 1].name}', 'Passenger on board. To: ${stops[stopIndex + 1].name}')
                    : app.tr('Course terminée. Client suivant : ${stops[stopIndex + 1].name}', 'Ride done. Next passenger: ${stops[stopIndex + 1].name}'),
                MissionKind.delivery => app.tr('Colis livré ! Suivant : ${stops[stopIndex + 1].name}', 'Parcel delivered! Next: ${stops[stopIndex + 1].name}'),
                _ => app.tr('Arrêt suivant : ${stops[stopIndex + 1].name}', 'Next stop: ${stops[stopIndex + 1].name}'),
              },
              color: const Color(0xFF69F0AE),
              time: 3.5,
            );
            app.addXp(10);
            _nextStop();
          } else {
            completed = true;
            _endTimer = 1.0;
          }
        }
      } else {
        _stopWait = 0;
      }
    }
    if (elapsed > timeLimit) {
      g.say(AppState.instance.tr('Temps écoulé', 'Time is up'));
      _endTimer = 1.5;
    }
  }

  bool _nearJunction(vm.Vector2 p) {
    for (final e in map.edgesNear(p)) {
      for (final n in [e.a, e.b]) {
        if ((map.nodes[n] - p).length < world.stopLineDistance(n) * 1.25 + 1) return true;
      }
    }
    return false;
  }

  void _fault(L label, Severity s) {
    _g.addFault(label, s);
    if (s == Severity.eliminatory && !_g.practice) _endTimer = 2.5;
  }

  void _junctionChecks(Track t) {
    final g = _g;
    final node = t.ahead;
    final key = t.edge.id * 2 + (t.forward ? 1 : 0);
    final ap = world.approach(t.edge, node);
    final d = t.forward ? ap.s - t.s : t.s - ap.s;
    if (d > 0 && d < 15) {
      _minSpeedBefore[key] = math.min(_minSpeedBefore[key] ?? 99, g.speed.abs());
    }
    final last = _lineDist[key];
    _lineDist[key] = d;
    if (last == null || !(last > 0 && d <= 0) || g.speed < 0.3) return;
    if (last > 3) return; // jumped (re-located on another road)
    final minSpeed = _minSpeedBefore.remove(key) ?? 99;
    final ctrl = map.control(t.edge, node);
    final centre = map.nodes[node];
    final r = world.stopLineDistance(node);
    switch (ctrl) {
      case Control.light:
        final st = world.junctions[node]?.stateFor(t.edge, g.time) ?? 2;
        if (st == 0) {
          _fault(const L('Feu rouge non respecté', 'Ran a red light'), Severity.eliminatory);
        } else if (st == 1 && g.speed < 11) {
          _fault(const L('Feu orange franchi alors que l\'arrêt était possible', 'Went through amber when you could stop'), Severity.minor);
        }
      case Control.stop:
        if (minSpeed > 0.25) {
          _fault(const L('STOP : arrêt complet non marqué', 'STOP sign: no full stop'), Severity.eliminatory);
        } else if (traffic.vehicleApproaching(centre, r + 16)) {
          _fault(const L('Refus de priorité au STOP', 'Failed to give way at the STOP'), Severity.serious);
        } else {
          AppState.instance
            ..event('stop_ok')
            ..addXp(5, const L('STOP parfait', 'Perfect stop'));
        }
      case Control.giveWay || Control.roundabout:
        if (traffic.vehicleApproaching(centre, r + 14)) {
          _fault(const L('Refus de priorité (cédez-le-passage)', 'Failed to give way'), Severity.serious);
        } else if (g.kmh > 30) {
          _fault(const L('Cédez-le-passage abordé trop vite', 'Approached the give-way too fast'), Severity.minor);
        }
      case Control.none:
        final deg = (map.incident[node] ?? const []).length;
        if (deg >= 3 && traffic.vehicleFromRight(centre, map.arriveDir(t.edge, node))) {
          _fault(const L('Priorité à droite non respectée', 'Ignored priority to the right'), Severity.serious);
        }
    }
  }

  void _laneChecks(Track t, double dt) {
    final g = _g;
    final e = t.edge;
    final moving = g.speed > 1.5;
    // Against a one-way street.
    if (e.oneWay && moving && !t.forward && t.dist < e.width / 2 + 1 && !_nearJunction(g.pos)) {
      _wrongWay += dt;
      if (_wrongWay > 1.2) {
        _wrongWay = -999;
        _fault(const L('Circulation en sens interdit', 'Drove the wrong way down a one-way street'), Severity.eliminatory);
      }
    } else if (_wrongWay > 0) {
      _wrongWay = 0;
    }
    // Left half of a two-way road.
    if (e.twoWay && moving && t.side < -0.4 && t.dist < e.width / 2 && !_nearJunction(g.pos)) {
      _leftSide += dt;
      if (_leftSide > 2.5 && _leftCool <= 0) {
        _leftCool = 10;
        _leftSide = 0;
        _fault(const L('Circulation à gauche de la chaussée', 'Driving on the left side of the road'), Severity.serious);
      }
    } else {
      _leftSide = math.max(0, _leftSide - dt);
    }
  }

  void _progress(Track t, double dt) {
    final g = _g;
    final cur = route[step];
    final onCur = identical(t.edge, cur.edge);
    if (onCur) {
      final toNode = t.forward == (cur.to == cur.edge.b) ? (cur.to == cur.edge.b ? cur.edge.length - t.s : t.s) : 999.0;
      if (toNode < 45 && g.indicator != 0) _sawIndicator = g.indicator;
      _offRoute = 0;
      return;
    }
    if (step + 1 < route.length && identical(t.edge, route[step + 1].edge)) {
      // Passed the junction: was the indicator right?
      final turn = _turnAt(step);
      final want = turn == 2 ? 0 : turn;
      if ((want == 1 || want == -1) && !cur.edge.roundabout) {
        if (_sawIndicator == 0) {
          _fault(const L('Changement de direction sans clignotant', 'Turned without indicating'), Severity.minor);
        } else if (_sawIndicator != want) {
          _fault(const L('Mauvais clignotant', 'Wrong indicator'), Severity.serious);
        } else {
          AppState.instance
            ..event('indicator_ok')
            ..addXp(3);
        }
      }
      if (cur.edge.roundabout && !route[step + 1].edge.roundabout && _sawIndicator != 1) {
        _fault(const L('Sortie de rond-point sans clignotant droit', 'Left the roundabout without indicating right'), Severity.minor);
      }
      step++;
      _sawIndicator = g.indicator;
      return;
    }
    if (_nearJunction(g.pos)) return;
    _offRoute += dt;
    if (_offRoute > 1.5) {
      _offRoute = 0;
      final from = t.ahead;
      final r = map.route(from, goalNode);
      if (r != null && map.canDrive(t.edge, t.behind)) {
        route = [RouteStep(t.edge, t.behind, from), ...r];
        step = 0;
        detours++;
        final app = AppState.instance;
        if (detours >= 3) {
          g.stopDrive(app.tr("3 sorties de l'itinéraire : la conduite est arrêtée.", '3 times off the route: the drive is stopped.'));
        } else {
          g.say(
            app.tr("Hors itinéraire $detours/3 : suivez le trajet indiqué. Je recalcule…",
                'Off route $detours/3: follow the planned route. Recalculating…'),
            color: const Color(0xFFFFC107),
            time: 3.5,
            sfx: Sfx.faultMinor,
          );
        }
      }
    }
  }

  @override
  double? collideStatic(DriveGame g) {
    double? impact;
    for (var i = 0; i < 3; i++) {
      final c = g.bodyCircles[i];
      for (final b in map.buildingsNear(c)) {
        final r = g.bodyRadius;
        if (c.x < b.min.x - r || c.x > b.max.x + r || c.y < b.min.y - r || c.y > b.max.y + r) continue;
        final ring = b.ring;
        var inside = false;
        var best = double.infinity;
        vm.Vector2? q;
        for (var k = 0, j = ring.length - 1; k < ring.length; j = k++) {
          final a = ring[j], bb = ring[k];
          if ((bb.y > c.y) != (a.y > c.y) && c.x < (a.x - bb.x) * (c.y - bb.y) / (a.y - bb.y) + bb.x) inside = !inside;
          final d = a - bb;
          final l2 = d.length2;
          final tt = l2 == 0 ? 0.0 : ((c - bb).dot(d) / l2).clamp(0.0, 1.0);
          final p = bb + d * tt;
          final dist = (c - p).length;
          if (dist < best) {
            best = dist;
            q = p;
          }
        }
        if (q == null) continue;
        if (inside) {
          final dir = q - c;
          g.pos += dir.length2 > 0 ? dir.normalized() * (best + r) : vm.Vector2(0, r);
        } else if (best < r) {
          g.pos += (c - q) / best * (r - best);
        } else {
          continue;
        }
        impact = g.speed.abs();
      }
    }
    if (impact != null && impact > 1.5 && _buildingCool <= 0) {
      _buildingCool = 4;
      _fault(const L('Choc contre un obstacle (mur, bâtiment)', 'Hit an obstacle (wall, building)'), Severity.serious);
    }
    return impact;
  }

  @override
  (bool, int) grade(DriveGame g) {
    final pen = g.penalty;
    if (g.eliminated) return (false, 0);
    switch (kind) {
      case MissionKind.exam || MissionKind.free:
        final ok = pen <= 5 && arrived;
        return (ok, math.max(0, 100 - pen * 6 - (arrived ? 0 : 30)));
      case MissionKind.trip:
        final sc = math.max(0, 100 - pen * 5 - (completed ? 0 : 40));
        return (completed && pen <= 8, sc);
      case MissionKind.taxi || MissionKind.delivery || MissionKind.bus:
        final sc = math.max(0, 100 - pen * 6 - harshBrakes * 5 - sharpTurns * 4 - (completed ? 0 : 40));
        return (completed && sc >= 70, sc);
    }
  }

  @override
  void finished(DriveGame g) {
    if (g.practice) return;
    final app = AppState.instance;
    if (kind.pro) {
      app.recordPro(kind.name, success: g.passed, score: g.score, done: stopIndex + (completed ? 1 : 0));
      unawaited(CompanyService.instance.report(kind: kind.name, success: g.passed, score: g.score));
    } else if (kind == MissionKind.trip && g.passed) {
      final leg = mission.leg!;
      app.recordTrip(leg.corridor.id, leg.index, leg.realKm);
    }
  }

  @override
  L get resultSummary {
    if (_g.eliminated) {
      return kind == MissionKind.exam
          ? const L("Faute éliminatoire : l'inspecteur a arrêté l'examen.", 'Disqualifying fault: the examiner stopped the test.')
          : const L('Faute éliminatoire : la mission est arrêtée.', 'Disqualifying fault: the mission is stopped.');
    }
    if (kind.pro) {
      final done = stopIndex + (completed ? 1 : 0);
      final base = L(
        'Étapes : $done/${stops.length} · freinages brusques : $harshBrakes · virages trop rapides : $sharpTurns.',
        'Stops: $done/${stops.length} · harsh braking: $harshBrakes · fast corners: $sharpTurns.',
      );
      if (!completed) return L('Mission non terminée. ${base.fr}', 'Mission not finished. ${base.en}');
      return _g.passed
          ? L('Mission réussie, conduite professionnelle ! ${base.fr}', 'Mission passed, professional driving! ${base.en}')
          : L('Mission terminée mais conduite à améliorer. ${base.fr}', 'Mission done, but driving needs work. ${base.en}');
    }
    if (kind == MissionKind.trip) {
      if (!completed) return const L('Étape non terminée.', 'Leg not finished.');
      return _g.passed
          ? L('Bienvenue à ${stops.last.name} ! Étape validée.', 'Welcome to ${stops.last.name}! Leg completed.')
          : const L('Arrivé, mais trop de fautes en route.', 'Arrived, but too many faults on the way.');
    }
    if (!arrived) return const L('Destination non atteinte.', 'Destination not reached.');
    if (_g.penalty > 5) {
      return L('Trop de pénalités (${_g.penalty} points, 5 au maximum).', 'Too many penalties (${_g.penalty} points, 5 maximum).');
    }
    return const L('Conduite sûre et respectueuse du code. Félicitations !', 'Safe, law-abiding driving. Congratulations!');
  }
}
