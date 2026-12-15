import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../app_state.dart';
import '../drive/city_map.dart';
import '../drive/ground.dart';
import '../drive/mesh_acc.dart';
import 'road_trip.dart';

double _smooth(double a, double b, double x) {
  final t = ((x - a) / (b - a)).clamp(0.0, 1.0).toDouble();
  return t * t * (3 - 2 * t);
}

double _mix(double a, double b, double t) => a + (b - a) * t;

/// Builds a visual landscape around a national-road leg.
///
/// The drivable road stays at its existing height and keeps its existing
/// collision graph. The Mayombe ground surface rises from the road shoulder
/// into a continuous wooded ridge; instanced trees and undergrowth follow that
/// surface. All extra geometry is decorative and has no collision response.
Node buildRelief(CityMap map, TripLeg leg) {
  final root = Node(name: 'relief');
  final rng = math.Random(leg.index * 97 + 5);
  final lite = !AppState.instance.highQuality;
  final mayombe = leg.isMayombe;
  final forest = [
    _mat(0.09, 0.22, 0.075),
    _mat(0.12, 0.27, 0.085),
    _mat(0.07, 0.18, 0.065),
  ];
  final savanna = [
    _mat(0.32, 0.39, 0.15),
    _mat(0.38, 0.43, 0.18),
    _mat(0.27, 0.34, 0.13),
  ];
  final rock = _mat(0.36, 0.3, 0.26);

  // Rank 4 is the generated RN1 carriageway. Its points are reused verbatim;
  // this code never changes a road node or its elevation.
  final route = <(double, vm.Vector2)>[];
  var distance = 0.0;
  for (final e in map.edges.where((e) => e.rank >= 4)) {
    for (final p in e.pts) {
      if (route.isNotEmpty) {
        final d = (p - route.last.$2).length;
        if (d < 0.01) continue;
        distance += d;
      }
      route.add((distance, p));
    }
  }
  if (route.length < 2) return root;
  final road = [for (final p in route) p.$2];
  final total = route.last.$1;
  final roadHalf = map.edges.firstWhere((e) => e.rank >= 4).width / 2;
  // Where the road crosses a river (distance along the route): the
  // hillside opens into the river bed there.
  double? riverAt;
  for (final r in map.pois.where((p) => p.kind == 'river')) {
    var bd = double.infinity;
    for (final (d, p) in route) {
      final dd = (p - r.pos).length2;
      if (dd < bd) {
        bd = dd;
        riverAt = d;
      }
    }
  }
  final riverS = riverAt;
  bool inRiver(double s, [double half = 32]) => riverS != null && (s - riverS).abs() < half;
  final villageCenters = <double>[];
  for (final village in map.pois.where((p) => p.kind == 'village')) {
    var nearestDistance = double.infinity;
    var nearestS = 0.0;
    for (final (s, point) in route) {
      final d = (point - village.pos).length2;
      if (d < nearestDistance) {
        nearestDistance = d;
        nearestS = s;
      }
    }
    villageCenters.add(nearestS);
  }
  final treeCells = <(int, int), List<vm.Vector2>>{};
  (int, int) treeCell(vm.Vector2 p) => ((p.x / 32).floor(), (p.y / 32).floor());
  for (final at in map.trees) {
    treeCells.putIfAbsent(treeCell(at), () => <vm.Vector2>[]).add(at);
  }
  double treeClearance(vm.Vector2 p) {
    final (cx, cz) = treeCell(p);
    var nearest = double.infinity;
    for (var x = cx - 1; x <= cx + 1; x++) {
      for (var z = cz - 1; z <= cz + 1; z++) {
        for (final tree in treeCells[(x, z)] ?? const <vm.Vector2>[]) {
          nearest = math.min(nearest, (tree - p).length);
        }
      }
    }
    return nearest;
  }

  double forestAt(double s) {
    if (leg.to.forest) return 1;
    if (leg.from.forest) return 1 - _smooth(0, total * 0.48, s);
    return 0;
  }

  double transitionAt(double s) {
    final ends = _smooth(420, 1050, s) * _smooth(420, 1050, total - s);
    if (mayombe) return ends;
    var village = 0.0;
    for (final centre in villageCenters) {
      village = math
          .max(village, 1 - _smooth(75, 300, (s - centre).abs()))
          .toDouble();
    }
    return ends * (1 - 0.88 * village);
  }

  // Cross-section heights form a continuous valley-to-ridge profile. The
  // surface starts outside the RN1 shoulder and fades back to the world ground.
  const offsets = [
    0.0,
    12.0,
    24.0,
    42.0,
    68.0,
    105.0,
    155.0,
    220.0,
    300.0,
    365.0,
  ];
  const forestHeights = [
    0.0,
    0.15,
    1.0,
    4.0,
    11.0,
    20.0,
    28.0,
    24.0,
    12.0,
    0.0,
  ];
  const plainHeights = [0.0, 0.08, 0.5, 1.8, 4.2, 7.0, 9.5, 8.0, 4.0, 0.0];
  final offsetsOnGround = [
    for (final d in offsets) d == 0 ? roadHalf + 1.5 : d + roadHalf - 1.5,
  ];
  double terrainHeight(double s, double offset, int side) {
    final values = List<double>.generate(offsets.length, (i) {
      final f = forestHeights[i], p = plainHeights[i];
      return _mix(p, f, forestAt(s));
    });
    var h = values.last;
    for (var i = 1; i < offsets.length; i++) {
      if (offset <= offsets[i]) {
        final t = ((offset - offsets[i - 1]) / (offsets[i] - offsets[i - 1]))
            .clamp(0.0, 1.0)
            .toDouble();
        h = _mix(values[i - 1], values[i], t);
        break;
      }
    }
    final wave =
        0.62 +
        0.38 *
            (0.5 +
                0.5 *
                    math.sin(
                      s / (mayombe ? 510 : 760) + leg.index * 1.7 + side * 0.8,
                    ));
    final local = 1 - 0.9 * (1 - transitionAt(s));
    return h * wave * local * leg.reliefScale;
  }

  // Laid on the road's own height (Ground): the hillside rises from the
  // road wherever it climbs.
  final terrain = MeshAcc(ground: true);
  final stride = lite ? 3 : 2; // route points are about 15 m apart.
  final stations = <int>[];
  for (var i = 0; i < route.length; i += stride) {
    stations.add(i);
  }
  if (stations.last != route.length - 1) stations.add(route.length - 1);
  final terrainColors = mayombe ? forest : savanna;
  // On the inside of a tight bend (the Mayombe road winds like a snake) the
  // hillside is squeezed toward the road so its rows never fold over.
  double squeeze(int i, int side) {
    final a = route[math.max(0, i - 3)].$2, b = route[i].$2, c = route[math.min(route.length - 1, i + 3)].$2;
    final t1 = b - a, t2 = c - b;
    if (t1.length2 < 1e-3 || t2.length2 < 1e-3) return 1;
    final d1 = t1.normalized(), d2 = t2.normalized();
    final turn = math.acos(d1.dot(d2).clamp(-1.0, 1.0));
    if (turn < 1e-3) return 1;
    final radius = (t1.length + t2.length) / 2 / turn;
    final t = (c - a).normalized();
    final outward = vm.Vector2(t.y, -t.x) * side.toDouble();
    if (outward.dot(d2 - d1) <= 0) return 1; // outside of the bend
    return (0.75 * (radius - offsetsOnGround[0]) / offsetsOnGround.last).clamp(0.02, 1.0).toDouble();
  }

  for (final side in [-1, 1]) {
    final rows = <List<int>>[];
    double sampleHeight(int routeIndex, int offsetIndex) {
      final sampleS = route[routeIndex].$1;
      final sampleP = route[routeIndex].$2;
      final sampleBefore = route[math.max(0, routeIndex - 1)].$2;
      final sampleAfter = route[math.min(route.length - 1, routeIndex + 1)].$2;
      final sampleTangent = (sampleAfter - sampleBefore).normalized();
      final sampleOutward =
          vm.Vector2(sampleTangent.y, -sampleTangent.x) * side.toDouble();
      final samplePoint =
          sampleP + sampleOutward * (offsetsOnGround[0] + (offsetsOnGround[offsetIndex] - offsetsOnGround[0]) * squeeze(routeIndex, side));
      // The outer edge meets the flat plain (MeshAcc adds the road height
      // back).
      if (offsetIndex == offsetsOnGround.length - 1) return -0.05 - Ground.atV(samplePoint);
      if (inRiver(sampleS) && offsetIndex > 0) return -4.5; // the river bed
      final blend = _smooth(1.5, 6.0, treeClearance(samplePoint));
      return math
          .max(0.02, terrainHeight(sampleS, offsets[offsetIndex], side) * blend)
          .toDouble();
    }

    for (
      var stationNumber = 0;
      stationNumber < stations.length;
      stationNumber++
    ) {
      final index = stations[stationNumber];
      final s = route[index].$1, p = route[index].$2;
      final before = route[math.max(0, index - 1)].$2;
      final after = route[math.min(route.length - 1, index + 1)].$2;
      final t = (after - before).normalized();
      final outward = vm.Vector2(t.y, -t.x) * side.toDouble();
      final row = <int>[];
      for (var j = 0; j < offsetsOnGround.length; j++) {
        final d = offsetsOnGround[0] + (offsetsOnGround[j] - offsetsOnGround[0]) * squeeze(index, side);
        final at = p + outward * d;
        final h = sampleHeight(index, j);
        final acrossIndex = j == offsetsOnGround.length - 1 ? j - 1 : j + 1;
        final acrossH = sampleHeight(index, acrossIndex);
        final acrossD = offsets[acrossIndex] - offsets[j];
        final dhAcross = (acrossH - h) / acrossD;
        final beforeIndex = stations[math.max(0, stationNumber - 1)];
        final afterIndex =
            stations[math.min(stations.length - 1, stationNumber + 1)];
        final beforeH = sampleHeight(beforeIndex, j);
        final afterH = sampleHeight(afterIndex, j);
        final ds = route[afterIndex].$1 - route[beforeIndex].$1;
        final dhAlong = ds > 0 ? (afterH - beforeH) / ds : 0.0;
        var nx = -dhAlong * t.x - dhAcross * outward.x;
        var nz = -dhAlong * t.y - dhAcross * outward.y;
        final normalLength = math.sqrt(nx * nx + 1 + nz * nz);
        nx /= normalLength;
        nz /= normalLength;
        final ny = 1 / normalLength;
        final shade = (0.9 + 0.08 * math.sin(s / 47 + j * 1.8 + side))
            .clamp(0.72, 1.0)
            .toDouble();
        final c =
            terrainColors[(j + (s / 210).floor().abs()) % terrainColors.length];
        terrain.color(
          c.baseColorFactor.x * shade,
          c.baseColorFactor.y * shade,
          c.baseColorFactor.z * shade,
        );
        row.add(terrain.vert(at.x, h, at.y, nx, ny, nz, at.x / 45, at.y / 45));
      }
      rows.add(row);
    }
    for (var i = 1; i < rows.length; i++) {
      for (var j = 1; j < offsetsOnGround.length; j++) {
        terrain
          ..triUp(rows[i - 1][j - 1], rows[i][j - 1], rows[i][j])
          ..triUp(rows[i - 1][j - 1], rows[i][j], rows[i - 1][j]);
      }
    }
  }
  final terrainGeometry = terrain.build();
  if (terrainGeometry != null) {
    root.add(Node(mesh: Mesh(terrainGeometry, _mat(1, 1, 1))));
  }

  // Instanced tropical canopy and undergrowth follow the generated ground
  // height. A few shared meshes keep the extra draw cost bounded.
  final trunkGeo = CylinderGeometry(
    bottomRadius: 0.16,
    topRadius: 0.09,
    height: 1,
    radialSegments: 6,
  );
  final crownGeo = IcosphereGeometry(radius: 1, subdivisions: lite ? 1 : 2);
  final bushGeo = IcosphereGeometry(radius: 1, subdivisions: 1);
  final trunkMat = _mat(0.26, 0.19, 0.11);
  final canopyMats = mayombe ? forest : savanna;
  final trunks = InstancedMesh(
    geometry: trunkGeo,
    material: trunkMat,
    cullInstances: true,
  );
  final crowns = [
    for (final m in canopyMats)
      InstancedMesh(geometry: crownGeo, material: m, cullInstances: true),
  ];
  final crownsUpper = [
    for (final m in canopyMats)
      InstancedMesh(geometry: crownGeo, material: m, cullInstances: true),
  ];
  final bushes = InstancedMesh(
    geometry: bushGeo,
    material: _mat(0.12, 0.25, 0.07),
    cullInstances: true,
  );
  final treeStride = lite ? 6 : 3; // 90 m mobile / 45 m HQ between clusters.
  for (var i = 1; i < route.length - 1; i += treeStride) {
    final s = route[i].$1;
    final forestWeight = forestAt(s);
    final sceneWeight = transitionAt(s);
    if (sceneWeight < 0.2 || inRiver(s, 45)) continue;
    final stationBefore = route[i - 1].$2, stationAfter = route[i + 1].$2;
    final tangent = (stationAfter - stationBefore).normalized();
    final normal = vm.Vector2(tangent.y, -tangent.x);
    for (final side in [-1, 1]) {
      final count = mayombe ? (lite ? 1 : 2) : 1;
      for (var k = 0; k < count; k++) {
        if (rng.nextDouble() > sceneWeight * (mayombe ? 0.85 : 0.48)) continue;
        final offset =
            roadHalf + 7 + rng.nextDouble() * (forestWeight > 0.3 ? 260 : 180);
        final p = route[i].$2 + normal * (side * offset);
        final near = map.nearestEdge(p, drivableOnly: true, radius: 16);
        if (near != null && near.dist < near.edge.width / 2 + 2) continue;
        if (map.buildingsNear(p).any((b) => (b.centre - p).length < 8) ||
            treeClearance(p) < 9) {
          continue;
        }
        final ground = terrainHeight(s, offset - roadHalf + 1.5, side) + Ground.atV(p);
        final h = forestWeight > 0.25
            ? 8 + rng.nextDouble() * 10
            : 5.5 + rng.nextDouble() * 5;
        final scale = 0.8 + rng.nextDouble() * 0.6;
        final colorIndex = rng.nextInt(crowns.length);
        final rotation = vm.Quaternion.axisAngle(
          vm.Vector3(0, 1, 0),
          rng.nextDouble() * math.pi * 2,
        );
        trunks.addInstance(
          vm.Matrix4.compose(
            vm.Vector3(p.x, ground + h * 0.45, p.y),
            vm.Quaternion.identity(),
            vm.Vector3.all(scale)..y = h * scale,
          ),
        );
        final crownRadius = (forestWeight > 0.25 ? 2.7 : 2.1) * scale;
        crowns[colorIndex].addInstance(
          vm.Matrix4.compose(
            vm.Vector3(p.x, ground + h * 0.88, p.y),
            rotation,
            vm.Vector3(crownRadius, crownRadius * 0.68, crownRadius),
          ),
        );
        crownsUpper[colorIndex].addInstance(
          vm.Matrix4.compose(
            vm.Vector3(
              p.x + (rng.nextDouble() - 0.5) * crownRadius,
              ground + h * 1.12,
              p.y + (rng.nextDouble() - 0.5) * crownRadius,
            ),
            rotation,
            vm.Vector3(
              crownRadius * 0.7,
              crownRadius * 0.62,
              crownRadius * 0.7,
            ),
          ),
        );
        if (!lite && forestWeight > 0.25 && rng.nextDouble() < 0.65) {
          final shrubOffset = roadHalf + 8 + rng.nextDouble() * 65;
          final shrub = route[i].$2 + normal * (side * shrubOffset);
          final shrubGround = terrainHeight(
            s,
            shrubOffset - roadHalf + 1.5,
            side,
          ) + Ground.atV(shrub);
          bushes.addInstance(
            vm.Matrix4.compose(
              vm.Vector3(shrub.x, shrubGround + 0.8, shrub.y),
              rotation,
              vm.Vector3(
                1.5 + rng.nextDouble(),
                0.8 + rng.nextDouble() * 0.6,
                1.5 + rng.nextDouble(),
              ),
            ),
          );
        }
      }
    }
  }
  for (final instanced in [trunks, ...crowns, ...crownsUpper, bushes]) {
    if (instanced.instanceCount > 0) {
      root.add(Node()..addComponent(InstancedMeshComponent(instanced)));
    }
  }

  // Faceted background ridges give the Mayombe its layered mountain depth.
  final hill = IcosphereGeometry(radius: 1, subdivisions: lite ? 1 : 2);
  final canopy = IcosphereGeometry(radius: 1, subdivisions: 1);
  final step = lite ? 140.0 : 95.0;
  for (var i = 0; i < road.length; i += (step / 15).round()) {
    final c = road[i];
    final s = route[i].$1;
    if (transitionAt(s) < 0.35) continue;
    final t =
        (road[math.min(i + 1, road.length - 1)] - road[math.max(i - 1, 0)])
            .normalized();
    final n = vm.Vector2(t.y, -t.x);
    for (final side in [1.0, -1.0]) {
      for (final row in [0, 1, 2]) {
        final forestWeight = forestAt(s);
        final plainBase = row == 0
            ? 14.0
            : row == 1
            ? 26.0
            : 38.0;
        final plainVariation = row == 0
            ? 18.0
            : row == 1
            ? 30.0
            : 34.0;
        final forestBase = row == 0
            ? 34.0
            : row == 1
            ? 78.0
            : 145.0;
        final forestVariation = row == 0
            ? 24.0
            : row == 1
            ? 48.0
            : 75.0;
        final h = _mix(
          plainBase + rng.nextDouble() * plainVariation,
          forestBase + rng.nextDouble() * forestVariation,
          forestWeight,
        );
        final w = h * (1.5 + rng.nextDouble() * 0.9);
        final baseDist =
            (row == 0
                ? 150.0
                : row == 1
                ? 280.0
                : 460.0) +
            rng.nextDouble() * 80;
        final dist = math.max(baseDist, w + 48.0).toDouble();
        final p = c + n * (side * dist) + t * ((rng.nextDouble() - 0.5) * 38);
        var clear = double.infinity;
        for (final q in road) {
          clear = math.min(clear, (q - p).length);
        }
        if (clear - w < 22) continue;
        final mats = forestWeight > 0.25 ? forest : savanna;
        root.add(
          Node(mesh: Mesh(hill, mats[rng.nextInt(mats.length)]))
            ..position = vm.Vector3(p.x, -h * 0.25, p.y)
            ..rotation = vm.Quaternion.axisAngle(
              vm.Vector3(0, 1, 0),
              rng.nextDouble() * math.pi,
            )
            ..scale = vm.Vector3(
              w,
              h * 1.25,
              w * (0.7 + rng.nextDouble() * 0.6),
            ),
        );
        if (forestWeight > 0.35 && !lite) {
          for (var k = 0; k < 3; k++) {
            final a = rng.nextDouble() * math.pi * 2;
            final r = w * (0.28 + rng.nextDouble() * 0.4);
            final up =
                h * 1.25 * math.sqrt(math.max(0.0, 1 - (r / w) * (r / w))) -
                h * 0.25;
            final cw = w * (0.16 + rng.nextDouble() * 0.1);
            root.add(
              Node(mesh: Mesh(canopy, forest[rng.nextInt(forest.length)]))
                ..position = vm.Vector3(
                  p.x + math.cos(a) * r,
                  up - cw * 0.25,
                  p.y + math.sin(a) * r,
                )
                ..scale = vm.Vector3(cw, cw * 0.72, cw),
            );
          }
        } else if (forestWeight <= 0.25 && rng.nextDouble() < 0.18) {
          root.add(
            Node(mesh: Mesh(canopy, rock))
              ..position = vm.Vector3(p.x, h * 0.85, p.y)
              ..scale = vm.Vector3(h * 0.35, h * 0.25, h * 0.3),
          );
        }
      }
    }
  }
  Ground.liftTree(root);
  return root;
}

PhysicallyBasedMaterial _mat(double r, double g, double b) =>
    PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(r, g, b, 1)
      ..roughnessFactor = 1
      ..metallicFactor = 0;
