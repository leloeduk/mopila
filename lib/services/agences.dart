import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// A coach company whose station ("agence") has a 3D model.
enum AgenceBrand {
  nzoko('Gare Nzoko', 0xFFE5362F),
  ocean('Ocean du Nord', 0xFF2D9A5B);

  const AgenceBrand(this.label, this.color);
  final String label;
  final int color;
}

/// A station put on the city map by an administrator, standing where
/// OpenStreetMap knows of none (the Nzoko station, for one): its position on
/// the city map, and the direction its entrance faces (toward the road).
class AgencePlace {
  const AgencePlace({required this.brand, required this.cityId, required this.at, required this.facing});

  final AgenceBrand brand;
  final String cityId;
  final vm.Vector2 at, facing;

  /// One station per company and per city: placing it again moves it.
  String get id => '${cityId}_${brand.name}';

  Map<String, Object> toJson() => {
    'brand': brand.name,
    'city': cityId,
    'x': at.x,
    'z': at.y,
    'fx': facing.x,
    'fz': facing.y,
  };

  static AgencePlace? fromJson(Map<String, dynamic> j) {
    final brand = AgenceBrand.values.where((b) => b.name == j['brand']).firstOrNull;
    if (brand == null || j['city'] is! String) return null;
    double d(String k) => (j[k] as num?)?.toDouble() ?? 0;
    final f = vm.Vector2(d('fx'), d('fz'));
    return AgencePlace(
      brand: brand,
      cityId: j['city'] as String,
      at: vm.Vector2(d('x'), d('z')),
      facing: f.length < 1e-3 ? vm.Vector2(0, -1) : f.normalized(),
    );
  }
}

/// The stations placed by administrators, for every player:
///
/// agences/{city}_{brand}  { brand, city, x, z, fx, fz, by, at }
///
/// Everyone reads them; only an administrator writes (see firestore.rules).
/// The last list read is kept on the phone, so the stations stand in the
/// city offline too.
class AgenceService extends ChangeNotifier {
  AgenceService._();
  static final AgenceService instance = AgenceService._();

  static const _prefsKey = 'agences_v1';
  final Map<String, AgencePlace> _places = {};

  List<AgencePlace> forCity(String cityId) => [
    for (final p in _places.values)
      if (p.cityId == cityId) p,
  ];

  List<AgencePlace> get all => _places.values.toList();

  /// The copy kept on the phone first, then the server's (when online).
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null) _set((jsonDecode(raw) as List).cast<Map<String, dynamic>>());
    } catch (e) {
      debugPrint('Agences (copie locale) : $e');
    }
    try {
      final snap = await FirebaseFirestore.instance.collection('agences').get().timeout(const Duration(seconds: 6));
      final list = [for (final d in snap.docs) d.data()];
      _set(list);
      await _keep();
    } catch (e) {
      debugPrint('Agences non lues : $e');
    }
  }

  void _set(List<Map<String, dynamic>> list) {
    _places.clear();
    for (final j in list) {
      final p = AgencePlace.fromJson(j);
      if (p != null) _places[p.id] = p;
    }
    notifyListeners();
  }

  Future<void> _keep() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode([for (final p in _places.values) p.toJson()]));
  }

  /// Administrators only: puts (or moves) [p] for everyone.
  Future<void> save(AgencePlace p, {required String uid}) async {
    await FirebaseFirestore.instance.collection('agences').doc(p.id).set({
      ...p.toJson(),
      'by': uid,
      'at': FieldValue.serverTimestamp(),
    });
    _places[p.id] = p;
    notifyListeners();
    await _keep();
  }
}
