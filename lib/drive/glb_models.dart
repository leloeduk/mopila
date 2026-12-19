import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../game/builders.dart';
import 'gpu_queue.dart';

/// Realistic models generated with Hyper3D Rodin (Higgsfield) for Pointe-Noire:
/// the blue-and-white taxi, the "foula-foula" minibus and the CFCO station.
///
/// They are optional: put the files in `assets/models/` (see
/// assets/ASSET_LICENSES.md). If one is missing, the game keeps its own
/// primitive model, so nothing breaks.
class GlbModels {
  static Node? taxi, foula, gare;

  /// City props made in Blender by tool/blender/make_props.py (metres, foot
  /// at the origin): coconut palm, double-armed street lamp (arms along local
  /// X) and the black obelisk of the CFCO station roundabout.
  static Node? palm, lamp, obelisk;
  static List<MeshPrimitive> palmParts = const [], lampParts = const [];

  /// The street lamps' glowing head (dimmed by day, bright at night).
  static PhysicallyBasedMaterial? lampGlow;

  /// The driving-school saloon (tool/blender/make_school_car.py): body only.
  static Node? schoolCar;

  /// Traffic made in Blender by tool/blender/make_city_models.py (metres,
  /// nose along +Z, wheels on y = 0): intercity coach, container truck,
  /// moto-taxi with its rider, bicycle with its rider.
  static Node? bus, truck, moto, bike, train;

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

  /// Landmark buildings of the city centre, from the same script, put on
  /// the footprints of the tall OSM buildings (see [LandmarkFit]).
  static final Map<LandmarkFit, Node> landmarks = {};
  static Future<void>? _loading;

  /// Loads the models once; later calls wait for the same load.
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    // Asked all at once (on the web the downloads overlap); on phones the
    // texture uploads still run one by one (GpuQueue).
    final m = 'assets/models/';
    final fits = LandmarkFit.all;
    final got = await Future.wait([
      for (final n in [
        'taxi_berline_pointe_noire', 'foula_foula_pointe_noire', 'gare_cfco', 'palmier', 'lampadaire', //
        'obelisque', 'bus_ligne', 'camion_conteneur', 'moto_taxi', 'velo', 'train_cfco', 'voiture_auto_ecole',
        'bus_nzoko', 'bus_ocean',
        'peage', 'peage_ngamandzambala', 'peage_yie', 'tour_nabemba', 'pont_corniche',
        'gare_nzoko', 'gare_ocean', 'peage_ville',
        for (final f in fits) f.file,
      ])
        _try('$m$n.glb'),
    ]);
    taxi = got[0];
    foula = got[1];
    gare = got[2];
    palm = got[3];
    lamp = got[4];
    obelisk = got[5];
    bus = got[6];
    truck = got[7];
    moto = got[8];
    bike = got[9];
    if (bike != null) bikeFrame = without(bike!, const {'peau', 'chemise_jaune', 'pantalon'});
    train = got[10];
    schoolCar = got[11];
    nzokoBus = got[12];
    oceanBus = got[13];
    peageLifoula = got[14];
    peageNgamandzambala = got[15];
    peageYie = got[16];
    tourNabemba = got[17];
    pontCorniche = got[18];
    gareNzoko = got[19];
    gareOcean = got[20];
    peageVille = got[21];
    for (var i = 0; i < fits.length; i++) {
      final n = got[22 + i];
      if (n != null) landmarks[fits[i]] = n;
    }
    if (palm != null) {
      palmParts = primitivesOf(palm!);
      // Fronds are cut out of their texture (alpha test, both faces modelled).
      for (final p in palmParts) {
        final mat = p.material;
        if (mat is PhysicallyBasedMaterial && mat.baseColorTexture != null) {
          mat
            ..alphaMode = AlphaMode.mask
            ..alphaCutoff = 0.5;
        }
      }
    }
    if (lamp != null) {
      lampParts = primitivesOf(lamp!);
      for (final p in lampParts) {
        final mat = p.material;
        if (mat is PhysicallyBasedMaterial && mat.emissiveFactor.xyz.length > 0.01) lampGlow = mat;
      }
    }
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

  /// Every mesh primitive under [n]. The Blender props are exported with
  /// their transforms applied, so the primitives sit in model space and can
  /// feed an [InstancedMesh] directly.
  static List<MeshPrimitive> primitivesOf(Node n) {
    final out = <MeshPrimitive>[];
    void walk(Node x) {
      final m = x.mesh;
      if (m != null) out.addAll(m.primitives);
      for (final c in x.children) {
        walk(c);
      }
    }

    walk(n);
    return out;
  }

  /// One instanced batch per primitive of a prop.
  static List<InstancedMesh> batches(List<MeshPrimitive> parts) => [
    for (final p in parts) InstancedMesh(geometry: p.geometry, material: p.material, cullInstances: true),
  ];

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

/// A landmark building model and its size in metres: [width] along its
/// local X, [depth] along Z (front toward +Z), [body] the height of the main
/// block (antennas excluded), used to follow the OSM height.
class LandmarkFit {
  const LandmarkFit(this.file, this.width, this.depth, this.body, {required this.minH, required this.maxH, this.wide = false});
  final String file;
  final double width, depth, body;

  /// OSM heights (m) this model may stand for.
  final double minH, maxH;

  /// Needs a long footprint (at least 1.5 times wider than deep).
  final bool wide;

  /// White curved offices with a central tower (photo: downtown offices).
  static const courbe = LandmarkFit('immeuble_courbe', 63.6, 32.5, 18.6, minH: 9, maxH: 22, wide: true);

  /// Cream 16-storey housing tower with a decorated brown strip.
  static const mayombe = LandmarkFit('tour_mayombe', 35.4, 15.9, 54.1, minH: 26, maxH: 90, wide: true);

  /// Blue glass offices between two white towers.
  static const bleue = LandmarkFit('tour_verre_bleue', 34.4, 17.5, 34, minH: 16, maxH: 60, wide: true);

  /// Green glass offices.
  static const vert = LandmarkFit('immeuble_verre_vert', 22.9, 23.5, 23, minH: 12, maxH: 32);

  /// Big seafront hotel: white rounded balconies on two wings, grey tower
  /// with black diamonds between them.
  static const hotel = LandmarkFit('hotel_balcons', 56.6, 21.3, 30.2, minH: 15, maxH: 45, wide: true);

  /// Turquoise curtain-wall offices with a white crown and a glass lantern.
  static const turquoise = LandmarkFit('immeuble_turquoise', 34.8, 23.6, 19, minH: 10, maxH: 28);

  /// White town hall: arcades, balconies with railings, blue trims, flag.
  static const mairie = LandmarkFit('mairie', 46.5, 17.5, 12.7, minH: 7, maxH: 16, wide: true);

  static const all = [courbe, mayombe, bleue, vert, hotel, turquoise, mairie];
}

/// The generated CFCO station: raw model 1.864 wide, 1.352 deep, 1.525 high
/// (min y -0.791), front facing +Z. Scaled to about 37 m wide with a 30 m
/// clock tower, set back from the end of the Boulevard Charles de Gaulle.
class GareFit {
  static const scale = 20.0;
  static const lift = 0.791 * scale;
  static const yaw = 0.0; // extra turn (radians) if the front faces the wrong way
  static const setBack = 40.0; // metres west of the boulevard's end
}
