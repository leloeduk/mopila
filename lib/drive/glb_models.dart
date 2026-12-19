import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../game/builders.dart';
import 'gpu_queue.dart';

/// Realistic models generated with Hyper3D Rodin (Higgsfield) for
/// Pointe-Noire: the blue-and-white taxi and the "foula-foula" minibus.
///
/// They are optional: put the files in `assets/models/` (see
/// assets/ASSET_LICENSES.md). If one is missing, the game keeps its own
/// primitive model, so nothing breaks.
///
/// Les immeubles, tours, palmiers, lampadaires, la gare et le train
/// procéduraux ont été retirés : ils doublonnaient les GLB réels de la
/// maquette `town` (assets/town, chargés par TownMap).
class GlbModels {
  static Node? taxi, foula;

  /// The driving-school saloon (tool/blender/make_school_car.py): body only.
  static Node? schoolCar;

  /// Traffic made in Blender by tool/blender/make_city_models.py (metres,
  /// nose along +Z, wheels on y = 0): intercity coach, container truck,
  /// moto-taxi with its rider, bicycle with its rider.
  static Node? bus, truck, moto, bike;

  /// The bicycle without its Blender rider (a still figure): a cyclist who
  /// pedals ([PeopleKit.cyclist]) sits on it instead.
  static Node? bikeFrame;

  /// The two real lines of the Pointe-Noire–Brazzaville corridor, with their
  /// liveries, from tool/blender/make_buses.py: Nzoko Transport (teal) and
  /// Ocean du Nord (mint). Same rig as [bus], so either can stand in for it.
  static Node? nzokoBus, oceanBus;

  /// Both liveried coaches that loaded, in a stable order.
  static List<Node> get coaches => [
    ?nzokoBus,
    ?oceanBus,
  ];

  /// The paysages of tool/blender/make_rn1.py (metres, foot at the origin,
  /// front toward +Z): the three RN1 toll plazas, the Tour Nabemba, the
  /// Corniche bridge and the two companies' bus stations.
  static Node? peageLifoula, peageNgamandzambala, peageYie;

  /// The plain toll plaza ("PÉAGE") at the way in and out of every town.
  static Node? peageVille;
  static Node? tourNabemba, pontCorniche, gareNzoko, gareOcean;

  /// The toll plaza of a station name ("Péage de Lifoula"), or null.
  static Node? peageOf(String place) {
    final p = place.toLowerCase();
    if (p.contains('lifoula')) return peageLifoula;
    if (p.contains('ngamandzambala')) return peageNgamandzambala;
    if (p.contains('yie')) return peageYie;
    if (p.contains('péage') || p.contains('peage')) return peageVille ?? peageLifoula;
    return null;
  }

  static Future<void>? _loading;

  /// Loads the models once; later calls wait for the same load.
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    // Asked all at once (on the web the downloads overlap); on phones the
    // texture uploads still run one by one (GpuQueue).
    final m = 'assets/models/';
    final got = await Future.wait([
      for (final n in [
        'taxi_berline_pointe_noire', 'foula_foula_pointe_noire', //
        'bus_ligne', 'camion_conteneur', 'moto_taxi', 'velo', 'voiture_auto_ecole',
        'bus_nzoko', 'bus_ocean',
        'peage', 'peage_ngamandzambala', 'peage_yie', 'tour_nabemba', 'pont_corniche',
        'gare_nzoko', 'gare_ocean', 'peage_ville',
      ])
        _try('$m$n.glb'),
    ]);
    taxi = got[0];
    foula = got[1];
    bus = got[2];
    truck = got[3];
    moto = got[4];
    bike = got[5];
    if (bike != null) bikeFrame = without(bike!, const {'peau', 'chemise_jaune', 'pantalon'});
    schoolCar = got[6];
    nzokoBus = got[7];
    oceanBus = got[8];
    peageLifoula = got[9];
    peageNgamandzambala = got[10];
    peageYie = got[11];
    tourNabemba = got[12];
    pontCorniche = got[13];
    gareNzoko = got[14];
    gareOcean = got[15];
    peageVille = got[16];
  }

  /// A copy of [n] without the primitives whose material is named in
  /// [materials] (the original keeps them).
  static Node without(Node n, Set<String> materials) {
    final copy = n.clone();
    void walk(Node x) {
      final m = x.mesh;
      if (m != null) {
        x.mesh = Mesh.primitives(primitives: [
          for (final p in m.primitives)
            if (!materials.contains(p.material.name)) MeshPrimitive(p.geometry, p.material),
        ]);
      }
      for (final c in x.children) {
        walk(c);
      }
    }

    walk(copy);
    return copy;
  }

  /// The glTF importer bakes models into the engine's own axes by negating
  /// Z, so a model whose front faces glTF +Z faces -Z once loaded. Wrap it in
  /// this half turn to put its front back on +Z (what [facing] and the traffic
  /// code expect). Without it every GLB vehicle drove backwards.
  static Node front(Node model) =>
      Node()..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), 3.141592653589793)..add(model);

  static Future<Node?> _try(String path) async {
    try {
      return await GpuQueue.run(() => loadScene(path));
    } catch (e) {
      debugPrint('Optional model $path not loaded: $e');
      return null;
    }
  }
}

/// Size and placement of a generated model. The raw GLB is about 1.9 units
/// long, centred on the origin, nose along +Z.
class GlbFit {
  const GlbFit({
    required this.scale,
    required this.lift,
    required this.halfLength,
    required this.halfWidth,
    required this.lightHeight,
    this.lights = true,
  });
  final double scale; // raw units -> metres
  final double lift; // raises the model so its wheels touch y = 0
  final double halfLength, halfWidth, lightHeight;

  /// Whether brake lights and indicators are added (not on a bicycle).
  final bool lights;

  /// Blender models are already in metres with their wheels on the ground.
  static const bus = GlbFit(scale: 1, lift: 0, halfLength: 6.05, halfWidth: 1.25, lightHeight: 0.8);
  static const truck = GlbFit(scale: 1, lift: 0, halfLength: 8.26, halfWidth: 1.25, lightHeight: 1.0);
  static const moto = GlbFit(scale: 1, lift: 0, halfLength: 0.99, halfWidth: 0.3, lightHeight: 0.62);
  static const bike = GlbFit(scale: 1, lift: 0, halfLength: 0.87, halfWidth: 0.3, lightHeight: 0.6, lights: false);

  /// Corolla-sized taxi, 4.5 m long (raw: 1.844 long, min y -0.353).
  static const taxi = GlbFit(scale: 2.44, lift: 0.861, halfLength: 2.25, halfWidth: 0.78, lightHeight: 0.78);

  /// Hiace-sized minibus, 4.4 m long (raw: 1.873 long, min y -0.447).
  static const foula = GlbFit(scale: 2.35, lift: 1.05, halfLength: 2.2, halfWidth: 0.85, lightHeight: 0.9);
}

/// A traffic vehicle that shows a generated GLB model. It keeps the brake
/// lights and turn signals of [Vehicle] (small light boxes at the corners),
/// so the traffic code drives it exactly like the primitive models.
class GlbVehicle extends Vehicle {
  GlbVehicle(super.a, Node model, GlbFit f) {
    root.add(
      GlbModels.front(
        model.clone()
          ..scale = vm.Vector3.all(f.scale)
          ..position = vm.Vector3(0, f.lift, 0),
      ),
    );
    if (!f.lights) return;
    final x = f.halfWidth * 0.75, z = f.halfLength + 0.01;
    root
      ..add(tailLight(a.lightBox, x, f.lightHeight, -z))
      ..add(tailLight(a.lightBox, -x, f.lightHeight, -z))
      ..add(indicator(f.halfWidth, f.lightHeight - 0.05, z - 0.05))
      ..add(indicator(-f.halfWidth, f.lightHeight - 0.05, z - 0.05));
  }
}
