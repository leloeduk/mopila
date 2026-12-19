import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'city_map.dart';
import 'gpu_queue.dart';

/// Carte du bâti de Pointe-Noire et des quartiers issus de la maquette
/// `town` (GLB générés par Blender, voir tool/town_import/town_maps.py).
///
/// Repère de la maquette : X est, Y haut, Z sud, origine 4,8° S / 11,85° E.
/// Repère de la carte mopila : x est, y nord (les nœuds de scène sont placés
/// en Vector3(x, altitude, y)). L'importateur flutter_scene niant Z, une
/// position (gx, gy, gz) de la maquette se pose en :
///   (x0 + gx, gy, y0 - gz) où (x0, y0) = map.toLocal(-4.8, 11.85).
///
/// Les calculs de distance et les zones (tuiles, quartiers) restent dans le
/// repère glTF monde (x est, z sud, mètres).
///
/// Optimisation :
/// - les tuiles de base (LOD0 proche, LOD1 plus loin) se chargent par
///   proximité, une seule tâche lourde à la fois ;
/// - chaque quartier ne s'active que dans une zone compacte (hystérésis) ;
///   ses couches de contexte masquent alors les tuiles de base qu'elles
///   remplacent ; les détails (et les gros GLB découpés en morceaux) se
///   chargent par proximité ;
/// - aucun asset lourd n'est préchargé avant le départ.
class TownMap {
  TownMap._(this.map, this._index, this.lite);

  final CityMap map;
  final _TownIndex _index;
  final bool lite;
  final Node root = Node(name: 'town');

  late final double _x0, _y0;
  double get _lod0Radius => lite ? 380.0 : 650.0;
  double get _tileDropRadius => lite ? 1050.0 : 1750.0;
  static const double _unloadMargin = 90.0;

  final List<_TileEntry> _tiles = [];
  final List<_LayerEntry> _layers = [];
  final Map<String, _Site> _sites = {};
  final Map<String, List<_Site>> _conflicts = {};
  final Map<String, List<_LayerEntry>> _contextBySite = {};
  final Map<String, double> _lod0ByGroup = {};
  bool _disposed = false;
  int _loading = 0;

  /// Index nul si la ville n'a pas de carte town (Brazzaville, Dolisie...).
  static Future<TownMap?> load(CityMap map, {bool lite = false}) async {
    if (!TownMapApplies.forMap(map)) return null;
    try {
      final text = await rootBundle.loadString('assets/city/town_index.json');
      final j = jsonDecode(text) as Map<String, dynamic>;
      final tm = TownMap._(map, _TownIndex(j), lite);
      tm._prepare();
      return tm;
    } catch (e) {
      debugPrint('Carte town indisponible : $e');
      return null;
    }
  }

  void _prepare() {
    _x0 = map.toLocal(-4.8, 11.85).x;
    _y0 = map.toLocal(-4.8, 11.85).y;

    for (final t in _index.tiles) {
      final world = _Rect(
        t.ox - 500,
        t.oz - 500,
        t.ox + 500,
        t.oz + 500,
      );
      _tiles.add(
        _TileEntry(
          t,
          '${t.ox.round()}_${t.oz.round()}',
          t.ox,
          t.oz,
          world,
          vm.Vector3(_x0 + t.ox, 0, _y0 - t.oz),
        ),
      );
    }

    for (final s in _index.sites) {
      _sites[s.id] = s;
      if (s.conflict != null) {
        _conflicts.putIfAbsent(s.conflict!, () => []).add(s);
      }
    }

    for (final l in _index.layers) {
      final site = _sites[l.site];
      if (site == null) continue;
      final world = _Rect(
        l.ox + l.minX,
        l.oz + l.minZ,
        l.ox + l.maxX,
        l.oz + l.maxZ,
      );
      final e = _LayerEntry(
        l,
        world,
        vm.Vector3(_x0 + l.ox, l.oy, _y0 - l.oz),
      );
      _layers.add(e);
      if (l.kind == 'context') {
        _contextBySite.putIfAbsent(l.site, () => []).add(e);
      }
      if (l.lod == 0) {
        final cur = _lod0ByGroup[l.group];
        if (cur == null || l.radius < cur) _lod0ByGroup[l.group] = l.radius;
      }
    }
  }

  /// Met à jour les sites actifs (hystérésis, groupes exclusifs).
  void _updateSites(double wx, double wz) {
    for (final s in _sites.values) {
      if (s.conflict != null) continue;
      if (s.active) {
        if (!s.leave.contains(wx, wz)) s.active = false;
      } else if (s.trigger.contains(wx, wz)) {
        s.active = true;
      }
    }
    for (final group in _conflicts.values) {
      _Site? current;
      for (final s in group) {
        if (s.active) {
          current = s;
          break;
        }
      }
      _Site? best;
      var bestScore = double.infinity;
      for (final s in group) {
        final isCurrent = identical(s, current);
        final candidate = isCurrent
            ? s.leave.contains(wx, wz)
            : s.trigger.contains(wx, wz);
        if (!candidate) continue;
        final dx = wx - s.ax, dz = wz - s.az;
        var score = math.sqrt(dx * dx + dz * dz);
        // Hystérésis : le prototype en place garde la priorité à distance
        // comparable de son ancre.
        if (isCurrent) score -= 45.0;
        if (score < bestScore) {
          bestScore = score;
          best = s;
        }
      }
      for (final s in group) {
        s.active = identical(s, best);
      }
    }
  }

  bool _contextReady(String siteId) {
    final list = _contextBySite[siteId];
    if (list == null || list.isEmpty) return false;
    for (final l in list) {
      if (l.state.node == null) return false;
    }
    return true;
  }

  /// Rectangles couverts par les quartiers actifs dont la couche de contexte
  /// est entièrement chargée (on ne masque les tuiles qu'à ce moment-là).
  List<_Rect> _coverRects() {
    final out = <_Rect>[];
    for (final s in _sites.values) {
      if (!s.active || s.cover == null) continue;
      if (_contextReady(s.id)) out.add(s.cover!);
    }
    return out;
  }

  bool _covered(List<_Rect> rects, double wx, double wz) {
    for (final r in rects) {
      if (r.contains(wx, wz)) return true;
    }
    return false;
  }

  /// Charge les tuiles proches avant le départ. Les quartiers et les gros
  /// GLB ne sont jamais préchargés : ils arrivent pendant la conduite.
  Future<void> preload(
    vm.Vector2 p, {
    Duration budget = const Duration(seconds: 6),
  }) async {
    if (_disposed) return;
    final sw = Stopwatch()..start();
    final wx = p.x - _x0, wz = _y0 - p.y;
    final near = [
      for (final t in _tiles)
        if (t.world.dist(wx, wz) <= 520.0) t,
    ]..sort((a, b) => a.world.dist(wx, wz).compareTo(b.world.dist(wx, wz)));
    for (final t in near) {
      if (_disposed || sw.elapsed > budget) return;
      final st = t.state;
      if (st.node != null || st.loading || st.failed) continue;
      final covered = _covered(_coverRects(), t.wx, t.wz);
      if (covered) continue;
      final d = t.world.dist(wx, wz);
      await _loadTile(t, d <= _lod0Radius ? 0 : 1);
    }
  }

  /// Appelé à chaque image avec la position de la voiture.
  void stream(vm.Vector2 p) {
    if (_disposed) return;
    final wx = p.x - _x0, wz = _y0 - p.y;
    _updateSites(wx, wz);
    final covers = _coverRects();
    final candidates = <_Cand>[];

    // ---- Tuiles de bâti
    for (final t in _tiles) {
      final st = t.state;
      final d = t.world.dist(wx, wz);
      final covered = _covered(covers, t.wx, t.wz);
      if (st.node != null && (covered || d > _tileDropRadius)) {
        st.node!.detach();
        st.node = null;
        st.lod = null;
        st.failed = false;
      }
      if (covered) continue;
      final int? want = d <= _lod0Radius
          ? 0
          : (d <= _tileDropRadius ? 1 : null);
      if (want == null) {
        st.failed = false;
        continue;
      }
      if (st.node != null && st.lod == want) continue;
      if (st.loading || st.failed) continue;
      candidates.add(_Cand(d, tile: t, lod: want));
    }

    // ---- Quartiers (contexte, détails, morceaux, LOD)
    for (var i = 0; i < _layers.length; i++) {
      final l = _layers[i];
      final st = l.state;
      final site = _sites[l.json.site];
      if (site == null || !site.active) {
        if (st.node != null) {
          st.node!.detach();
          st.node = null;
        }
        st.failed = false;
        continue;
      }
      final d = l.world.dist(wx, wz);
      if (l.json.kind != 'context' && st.node != null &&
          d > l.json.radius + _unloadMargin) {
        st.node!.detach();
        st.node = null;
      }
      final bool want;
      if (l.json.kind == 'context') {
        want = true;
      } else if (l.json.lod == 1) {
        final near = _lod0ByGroup[l.json.group] ?? l.json.radius;
        want = d > near && d <= l.json.radius;
      } else {
        want = d <= l.json.radius;
      }
      if (!want || st.node != null || st.loading || st.failed) continue;
      var score = d;
      if (l.json.kind == 'context') score -= 80.0;
      candidates.add(_Cand(score, layer: i));
    }

    if (_loading > 0 || candidates.isEmpty) return;
    candidates.sort((a, b) => a.score.compareTo(b.score));
    final c = candidates.first;
    if (c.tile != null) {
      unawaited(_loadTile(c.tile!, c.lod!));
    } else {
      unawaited(_loadLayer(c.layer));
    }
  }

  Future<void> _loadTile(_TileEntry t, int lod) async {
    final st = t.state;
    if (_disposed || st.loading) return;
    st.loading = true;
    _loading++;
    try {
      final paths = lod == 0 ? t.json.lod0 : t.json.lod1;
      final group = Node(name: 'town-tile-${t.key}')..position = t.pos;
      var any = false;
      for (final path in paths) {
        if (_disposed) return;
        try {
          final scene = await GpuQueue.run(
            () => loadScene(path),
            urgent: true,
          );
          group.add(scene);
          any = true;
        } catch (e) {
          debugPrint('Tuile town $path non chargée : $e');
        }
      }
      if (_disposed) return;
      if (!any) {
        st.failed = true;
        return;
      }
      if (_covered(_coverRects(), t.wx, t.wz)) return;
      final old = st.node;
      st.node = group;
      st.lod = lod;
      root.add(group);
      old?.detach();
    } finally {
      st.loading = false;
      _loading--;
    }
  }

  Future<void> _loadLayer(int i) async {
    if (_disposed) return;
    final l = _layers[i];
    final st = l.state;
    if (st.loading) return;
    st.loading = true;
    _loading++;
    try {
      Node? scene;
      try {
        scene = await GpuQueue.run(
          () => loadScene(l.json.file),
          urgent: true,
        );
      } catch (e) {
        debugPrint('Quartier town ${l.json.file} non chargé : $e');
        st.failed = true;
        return;
      }
      if (_disposed || scene == null) return;
      final site = _sites[l.json.site];
      if (site == null || !site.active) return;
      if (l.json.lod >= 0) {
        // Couches LOD exclusives d'un même groupe (gare) : une seule à la fois.
        for (final o in _layers) {
          if (identical(o, l) || o.json.group != l.json.group) continue;
          final os = o.state;
          os.node?.detach();
          os.node = null;
        }
      }
      final group = Node(name: 'town-${l.json.group}')..position = l.pos;
      group.add(scene);
      final old = st.node;
      st.node = group;
      root.add(group);
      old?.detach();
    } finally {
      st.loading = false;
      _loading--;
    }
  }

  void dispose() {
    _disposed = true;
    for (final t in _tiles) {
      t.state.node?.detach();
      t.state.node = null;
    }
    for (final l in _layers) {
      l.state.node?.detach();
      l.state.node = null;
    }
    root.detach();
  }
}

/// Selon la ville, la carte town remplace ou non le bâti procédural.
class TownMapApplies {
  static bool forMap(CityMap map) =>
      map.name == 'Pointe-Noire' && map.attribution.contains('OpenStreetMap');
}

class _Rect {
  const _Rect(this.x0, this.z0, this.x1, this.z1);
  final double x0, z0, x1, z1;

  factory _Rect.fromList(List<dynamic> l) => _Rect(
    (l[0] as num).toDouble(),
    (l[1] as num).toDouble(),
    (l[2] as num).toDouble(),
    (l[3] as num).toDouble(),
  );

  bool contains(double x, double z) =>
      x >= x0 && x <= x1 && z >= z0 && z <= z1;

  double dist(double x, double z) {
    final dx = math.max(0.0, math.max(x0 - x, x - x1));
    final dz = math.max(0.0, math.max(z0 - z, z - z1));
    return math.sqrt(dx * dx + dz * dz);
  }
}

class _Site {
  _Site(this.id, this.ax, this.az, this.trigger, this.leave, this.cover,
      this.conflict);
  final String id;
  final double ax, az;
  final _Rect trigger, leave;
  final _Rect? cover;
  final String? conflict;
  bool active = false;
}

class _TownIndex {
  _TownIndex(this.j) {
    tiles = [
      for (final raw in (j['tiles'] as List? ?? const []))
        _TileJson(raw as Map<String, dynamic>),
    ];
    layers = [
      for (final raw in (j['quartier_layers'] as List? ?? const []))
        _LayerJson(raw as Map<String, dynamic>),
    ];
    sites = [
      for (final raw in (j['sites'] as List? ?? const []))
        _siteFromJson(raw as Map<String, dynamic>),
    ];
  }
  final Map<String, dynamic> j;
  late final List<_TileJson> tiles;
  late final List<_LayerJson> layers;
  late final List<_Site> sites;

  static _Site _siteFromJson(Map<String, dynamic> s) {
    final a = (s['anchor'] as List).cast<num>();
    return _Site(
      s['id'] as String,
      a[0].toDouble(),
      a[1].toDouble(),
      _Rect.fromList(s['trigger'] as List),
      _Rect.fromList(s['leave'] as List),
      s['cover'] == null ? null : _Rect.fromList(s['cover'] as List),
      s['conflict'] as String?,
    );
  }
}

class _TileJson {
  _TileJson(Map<String, dynamic> j)
    : ox = ((j['origin'] as List)[0] as num).toDouble(),
      oz = ((j['origin'] as List)[2] as num).toDouble(),
      lod0 = (j['lod0'] as List).cast<String>(),
      lod1 = (j['lod1'] as List).cast<String>();
  final double ox, oz;
  final List<String> lod0, lod1;
}

class _LayerJson {
  _LayerJson(Map<String, dynamic> j)
    : file = j['file'] as String,
      group = j['group'] as String,
      site = j['site'] as String,
      kind = (j['kind'] as String?) ?? 'detail',
      lod = (j['lod'] as num).toInt(),
      radius = (j['radius'] as num).toDouble() {
    final o = (j['origin'] as List).cast<num>();
    ox = o[0].toDouble();
    oy = o[1].toDouble();
    oz = o[2].toDouble();
    final mn = (j['min'] as List).cast<num>();
    final mx = (j['max'] as List).cast<num>();
    minX = mn[0].toDouble();
    minZ = mn[2].toDouble();
    maxX = mx[0].toDouble();
    maxZ = mx[2].toDouble();
  }
  final String file, group, site, kind;
  final int lod;
  final double radius;
  late final double ox, oy, oz, minX, minZ, maxX, maxZ;
}

class _TileEntry {
  _TileEntry(this.json, this.key, this.wx, this.wz, this.world, this.pos);
  final _TileJson json;
  final String key;
  final double wx, wz;
  final _Rect world;
  final vm.Vector3 pos;
  final _TileState state = _TileState();
}

class _TileState {
  Node? node;
  int? lod;
  bool loading = false;
  bool failed = false;
}

class _LayerEntry {
  _LayerEntry(this.json, this.world, this.pos);
  final _LayerJson json;
  final _Rect world;
  final vm.Vector3 pos;
  final _LayerState state = _LayerState();
}

class _LayerState {
  Node? node;
  bool loading = false;
  bool failed = false;
}

class _Cand {
  _Cand(this.score, {this.tile, this.layer = -1, this.lod});
  final double score;
  final _TileEntry? tile;
  final int layer;
  final int? lod;
}
