import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../drive/city_map.dart';
import '../drive/gpu_queue.dart';
import '../drive/ground.dart';
import 'road_trip.dart';

/// Décors réels de la RN1 et du Mayombe (maquette `town`, voir
/// tool/town_import/rn1_split.py) posés de part et d'autre de la route
/// synthétique d'un trajet, comme paysages seulement : aucun nœud de la carte
/// jouable, aucune collision et aucun élément de gameplay ne sont modifiés.
///
/// Chaque secteur de 10 km de la RN1 (terrain MNT seul, sans le ruban routier)
/// devient un diorama réduit placé à côté de la route du jeu, à la distance où
/// le brouillard et la caméra le laissent voir ; le module Mayombe (forêt
/// seule, découpé en 4 morceaux) est posé de même sur les legs forestiers.
///
/// Optimisation : l'index ne contient que quelques Ko ; aucun GLB n'est
/// préchargé. Les dioramas ne sont chargés qu'à l'approche de leur portion de
/// route, une seule tâche lourde à la fois (GpuQueue), et déchargés une fois
/// dépassés.
class RoadScenery {
  RoadScenery._(
    this.leg,
    this.map,
    this._samples,
    this._len,
    this._json,
    this.lite,
  );

  final TripLeg leg;
  final CityMap map;
  final List<(double, vm.Vector2)> _samples;
  final double _len;
  final Map<String, dynamic> _json;
  final bool lite;
  final Node root = Node(name: 'rn1-scenery');

  final List<_Diorama> _dioramas = [];
  bool _disposed = false;
  bool _loading = false;
  double _progress = 0;

  static const double _unloadMargin = 220.0;

  /// Index de la RN1 et du Mayombe pour les trajets sur la RN1, sinon null.
  /// Ne charge aucun modèle : seul l'index (quelques Ko) est lu.
  static Future<RoadScenery?> load(
    CityMap map,
    TripLeg leg, {
    bool lite = false,
  }) async {
    if (leg.corridor.id != 'rn1_cg') return null;
    final samples = _routeSamples(map);
    if (samples.length < 2) return null;
    try {
      final text = await rootBundle.loadString('assets/city/rn1_index.json');
      final j = jsonDecode(text) as Map<String, dynamic>;
      final rs = RoadScenery._(
        leg,
        map,
        samples,
        samples.last.$1,
        j,
        lite,
      );
      rs._plan();
      return rs;
    } catch (e) {
      debugPrint('Décor RN1 indisponible : $e');
      return null;
    }
  }

  /// Rien n'est chargé avant le départ : les dioramas arrivent en roulant.
  Future<void> preload(vm.Vector2 p) async {}

  /// À chaque image : décharge ce qui est dépassé, charge le prochain
  /// morceau utile (un seul à la fois).
  void stream(vm.Vector2 p) {
    if (_disposed || _dioramas.isEmpty) return;
    _progress = _alongRoute(p);
    final here = vm.Vector3(p.x, 0, p.y);
    final candidates = <(double, _Piece)>[];
    for (final d in _dioramas) {
      final ahead = (_progress - d.station).abs();
      if (ahead > d.trigger + _unloadMargin) {
        d.unload();
        continue;
      }
      if (ahead > d.trigger) continue;
      for (final piece in d.pieces) {
        if (piece.node != null || piece.loading || piece.failed) continue;
        candidates.add(((here - piece.center).length2, piece));
      }
    }
    if (_loading || candidates.isEmpty) return;
    candidates.sort((a, b) => a.$1.compareTo(b.$1));
    unawaited(_loadPiece(candidates.first.$2));
  }

  Future<void> _loadPiece(_Piece piece) async {
    if (_disposed || piece.loading) return;
    piece.loading = true;
    _loading = true;
    try {
      final Node scene;
      try {
        scene = await GpuQueue.run(
          () => loadScene(piece.file),
          urgent: true,
        );
      } catch (e) {
        debugPrint('Décor RN1 ${piece.file} non chargé : $e');
        piece.failed = true;
        return;
      }
      if (_disposed) {
        scene.detach();
        return;
      }
      final d = piece.diorama;
      if ((_progress - d.station).abs() > d.trigger + _unloadMargin) {
        scene.detach();
        return;
      }
      if (!d.attached) {
        root.add(d.node);
        d.attached = true;
      }
      d.node.add(scene);
      piece.node = scene;
    } finally {
      piece.loading = false;
      _loading = false;
    }
  }

  void dispose() {
    _disposed = true;
    for (final d in _dioramas) {
      d.unload();
    }
    root.detach();
  }

  // ------------------------------------------------------------ placement

  void _plan() {
    final stops = ((_json['stopsKm'] as List?) ?? const [])
        .cast<num>()
        .map((e) => e.toDouble())
        .toList();
    final sectors = ((_json['sectors'] as List?) ?? const [])
        .cast<Map<String, dynamic>>();
    if (stops.length < leg.index + 2 || sectors.isEmpty) return;
    final k0 = stops[leg.index], k1 = stops[leg.index + 1];
    final realKm = math.max(1e-3, k1 - k0);

    // ---- Secteurs réels de 10 km : 2 ou 3 dioramas représentatifs du leg.
    final overlapping = [
      for (final s in sectors)
        if ((s['km1'] as num).toDouble() > k0 + 1.5 &&
            (s['km0'] as num).toDouble() < k1 - 1.5)
          s,
    ];
    final pool = overlapping.isNotEmpty ? overlapping : _nearestSectors(sectors, k0, k1);
    final count = math.min(pool.length, _len >= 3300 ? 3 : 2);
    for (var j = 0; j < count; j++) {
      final i = count == 1 ? 0 : (j * (pool.length - 1) / (count - 1)).round();
      final s = pool[i];
      final kmMid =
          ((s['km0'] as num).toDouble() + (s['km1'] as num).toDouble()) / 2;
      final u = ((kmMid - k0) / realKm).clamp(0.10, 0.90).toDouble();
      final side = j.isEven ? 1.0 : -1.0;
      _addSector(s, u * _len, side);
    }

    // ---- Massif du Mayombe : un module de 2,6 km (forêt seule) sur les legs
    // forestiers, au km 136 réel (leg Mvouti → Dolisie) ou vers la fin du leg
    // Hinda → Mvouti.
    final may = _json['mayombe'] as Map<String, dynamic>?;
    if (may != null && leg.isMayombe) {
      final chunks = ((may['chunks'] as List?) ?? const [])
          .cast<Map<String, dynamic>>();
      if (chunks.isNotEmpty) {
        final km = (may['km'] as num?)?.toDouble() ?? 136.0;
        final u = k1 > km + 1
            ? ((km - k0) / realKm).clamp(0.12, 0.88).toDouble()
            : 0.78;
        _addMayombe(chunks, u * _len);
      }
    }
  }

  static List<Map<String, dynamic>> _nearestSectors(
    List<Map<String, dynamic>> sectors,
    double k0,
    double k1,
  ) {
    var best = sectors.first;
    var bestD = double.infinity;
    for (final s in sectors) {
      final a = (s['km0'] as num).toDouble(), b = (s['km1'] as num).toDouble();
      final d = b < k0 ? k0 - b : (a > k1 ? a - k1 : 0.0);
      if (d < bestD) {
        bestD = d;
        best = s;
      }
    }
    return [best];
  }

  void _addSector(Map<String, dynamic> s, double station, double side) {
    final start = _pair(s['start']);
    final mid = _pair(s['mid']);
    final fwd = _pair(s['fwd']);
    final along = (s['along'] as List).cast<num>();
    final along0 = along[0].toDouble(), along1 = along[1].toDouble();
    final lat = (s['lat'] as List).cast<num>();
    final lat0 = lat[0].toDouble(), lat1 = lat[1].toDouble();
    final alt = (s['alt'] as num).toDouble();
    final (pos, tan) = _at(station);
    final F = tan, R = vm.Vector2(tan.y, -tan.x);
    final gamma = math.atan2(fwd.x, fwd.y); // repère réel : X = droite, Z = route
    final beta = math.atan2(F.x, F.y) - gamma; // réel -> tangent synthétique
    final span = math.max(1.0, along1 - along0);
    final hA = (_len * 0.78 / span).clamp(0.085, 0.24).toDouble();
    final hL = hA * 0.52;
    const v = 0.42;
    const near = 235.0;
    final shift = side > 0 ? near - hL * lat0 : -near - hL * lat1;
    final anchor = pos + R * shift;
    final baseY = Ground.atV(anchor) + 2.0;
    final m = vm.Matrix4.identity()
      ..translateByDouble(anchor.x, baseY, anchor.y, 1.0)
      ..multiply(vm.Matrix4.rotationY(beta))
      ..multiply(vm.Matrix4.diagonal3Values(hL, v, hA))
      ..multiply(vm.Matrix4.rotationY(-gamma))
      ..translateByDouble(-mid.x, -alt, -mid.y, 1.0);
    final midAlong = (mid.x - start.x) * fwd.x + (mid.y - start.y) * fwd.y;
    final back = hA * math.max(0.0, midAlong - along0);
    final ahead = hA * math.max(0.0, along1 - midAlong);
    final d = _Diorama(
      station: station,
      trigger: math.max(back, ahead) + 260.0,
      transform: m,
      side: side,
      lite: lite,
    );
    d.pieces.add(
      _Piece(
        s['file'] as String,
        m.transform3(vm.Vector3(mid.x, 0, mid.y)),
        d,
      ),
    );
    _dioramas.add(d);
  }

  static const _mayScale = 0.24, _mayHeight = 0.55, _mayRefY = -35.0;
  static const _mayNear = 150.0;

  void _addMayombe(List<Map<String, dynamic>> chunks, double station) {
    final (pos, tan) = _at(station);
    final F = tan, R = vm.Vector2(tan.y, -tan.x);
    final beta = math.atan2(F.x, F.y); // module centré : X = est, Z = nord
    const half = 1300.0 * _mayScale;
    // Côté le moins encombré par les dioramas de secteurs déjà posés.
    final side = _freeSide(station, half);
    final shift = side > 0 ? _mayNear + half : -_mayNear - half;
    final anchor = pos + R * shift;
    final baseY = Ground.atV(anchor) + 4.0;
    final m = vm.Matrix4.identity()
      ..translateByDouble(anchor.x, baseY, anchor.y, 1.0)
      ..multiply(vm.Matrix4.rotationY(beta))
      ..multiply(
        vm.Matrix4.diagonal3Values(_mayScale, _mayHeight, _mayScale),
      )
      ..translateByDouble(0, -_mayRefY, 0, 1.0);
    final d = _Diorama(
      station: station,
      trigger: half + 430.0,
      transform: m,
      side: side,
      lite: lite,
    );
    for (final c in chunks) {
      final mn = (c['min'] as List).cast<num>();
      final mx = (c['max'] as List).cast<num>();
      final cx = (mn[0].toDouble() + mx[0].toDouble()) / 2;
      final cz = -(mn[2].toDouble() + mx[2].toDouble()) / 2;
      d.pieces.add(
        _Piece(c['file'] as String, m.transform3(vm.Vector3(cx, 0, cz)), d),
      );
    }
    _dioramas.add(d);
  }

  double _freeSide(double station, double half) {
    var right = 0.0, left = 0.0;
    for (final d in _dioramas) {
      final r = d.trigger * 0.6 + half;
      final overlap = math.max(0.0, r - (station - d.station).abs());
      if (d.side > 0) {
        right += overlap;
      } else {
        left += overlap;
      }
    }
    return right <= left ? 1.0 : -1.0;
  }

  static vm.Vector2 _pair(Object? raw) {
    final l = (raw as List).cast<num>();
    return vm.Vector2(l[0].toDouble(), l[1].toDouble());
  }

  // ------------------------------------------------------------- geometry

  static List<(double, vm.Vector2)> _routeSamples(CityMap map) {
    final out = <(double, vm.Vector2)>[];
    var d = 0.0;
    for (final e in map.edges.where((e) => e.rank >= 4)) {
      for (final p in e.pts) {
        if (out.isNotEmpty) {
          final step = (p - out.last.$2).length;
          if (step < 0.01) continue;
          d += step;
        }
        out.add((d, p));
      }
    }
    return out;
  }

  /// Point et tangente de la route synthétique à la distance [d].
  (vm.Vector2, vm.Vector2) _at(double d) {
    final s = _samples;
    d = d.clamp(0.0, _len).toDouble();
    var lo = 0, hi = s.length - 1;
    while (lo + 1 < hi) {
      final m = (lo + hi) >> 1;
      if (s[m].$1 <= d) {
        lo = m;
      } else {
        hi = m;
      }
    }
    final a = s[lo], b = s[hi];
    final span = b.$1 - a.$1;
    final t = span <= 1e-6 ? 0.0 : (d - a.$1) / span;
    final pos = a.$2 + (b.$2 - a.$2) * t;
    final i0 = math.max(0, lo - 1), i1 = math.min(s.length - 1, hi + 1);
    var tan = s[i1].$2 - s[i0].$2;
    if (tan.length2 < 1e-9) tan = b.$2 - a.$2;
    tan.normalize();
    return (pos, tan);
  }

  /// Distance le long de la route synthétique du point le plus proche de [p].
  double _alongRoute(vm.Vector2 p) {
    final s = _samples;
    var best = double.infinity, out = 0.0;
    for (var i = 1; i < s.length; i++) {
      final a = s[i - 1].$2, b = s[i].$2;
      final ab = b - a;
      final l2 = ab.length2;
      final t = l2 <= 1e-9 ? 0.0 : ((p - a).dot(ab) / l2).clamp(0.0, 1.0);
      final q = a + ab * t;
      final dd = (p - q).length2;
      if (dd < best) {
        best = dd;
        out = s[i - 1].$1 + (s[i].$1 - s[i - 1].$1) * t;
      }
    }
    return out;
  }
}

class _Diorama {
  _Diorama({
    required this.station,
    required this.trigger,
    required this.transform,
    required this.side,
    required this.lite,
  }) {
    node.localTransform = transform;
  }

  final double station;
  final double trigger;
  final vm.Matrix4 transform;
  final double side;
  final bool lite;
  final Node node = Node(name: 'rn1-diorama');
  final List<_Piece> pieces = [];
  bool attached = false;

  void unload() {
    for (final p in pieces) {
      p.node?.detach();
      p.node = null;
      p.failed = false;
    }
    if (attached) {
      node.detach();
      attached = false;
    }
  }
}

class _Piece {
  _Piece(this.file, this.center, this.diorama);
  final String file;
  final vm.Vector3 center;
  final _Diorama diorama;
  Node? node;
  bool loading = false;
  bool failed = false;
}
