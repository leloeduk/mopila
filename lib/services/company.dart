import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../app_state.dart';
import 'auth.dart';

/// A driver's results as seen by their company.
class DriverReport {
  DriverReport(this.uid, this.name, this.missions, this.passed, this.scoreSum, this.best, this.lastAt, this.byKind);
  final String uid, name;
  final int missions, passed, scoreSum, best;
  final DateTime? lastAt;
  final Map<String, int> byKind;

  int get average => missions == 0 ? 0 : (scoreSum / missions).round();
}

/// Professional module for companies (taxi, moto-taxi, delivery, transport):
/// a company gets a code, its drivers join with it, and every professional
/// mission they drive is reported to the company.
///
/// companies/{code}                 name, owner (uid), ownerName, createdAt
/// companies/{code}/drivers/{uid}   name, missions, passed, scoreSum, best, lastAt, kinds
class CompanyService {
  CompanyService._();
  static final CompanyService instance = CompanyService._();

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  AuthService get _auth => AuthService.instance;
  AppState get _app => AppState.instance;

  bool get available => _auth.available && _auth.signedIn;

  /// Code of the company this user manages, if any.
  String? get ownedCode => _app.companyOwned;

  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  Future<String> create(String name) async {
    final uid = _auth.user!.uid;
    final rng = math.Random.secure();
    for (var attempt = 0; attempt < 5; attempt++) {
      final code = List.generate(6, (_) => _alphabet[rng.nextInt(_alphabet.length)]).join();
      final ref = _db.collection('companies').doc(code);
      final exists = (await ref.get()).exists;
      if (exists) continue;
      await ref.set({
        'name': name.trim(),
        'owner': uid,
        'ownerName': _app.profile.name,
        'createdAt': FieldValue.serverTimestamp(),
      });
      _app.setCompanyOwned(code);
      return code;
    }
    throw StateError('code');
  }

  /// Name of the company with [code], or null if there is none.
  Future<String?> companyName(String code) async {
    final snap = await _db.collection('companies').doc(code.trim().toUpperCase()).get();
    if (!snap.exists) return null;
    return snap.data()!['name'] as String?;
  }

  /// Joins the company [code]. Returns its name, or null if the code is unknown.
  Future<String?> join(String code) async {
    code = code.trim().toUpperCase();
    final name = await companyName(code);
    if (name == null) return null;
    final uid = _auth.user!.uid;
    await _db.collection('companies').doc(code).collection('drivers').doc(uid).set({
      'name': _app.profile.name.isEmpty ? (_auth.user!.displayName ?? 'Chauffeur') : _app.profile.name,
      'joinedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    _app.setCompany(code);
    return name;
  }

  void leave() => _app.setCompany(null);

  /// Reports a finished professional mission to the driver's company.
  Future<void> report({required String kind, required bool success, required int score}) async {
    final code = _app.companyCode;
    if (code == null || !available) return;
    try {
      await _db.collection('companies').doc(code).collection('drivers').doc(_auth.user!.uid).set({
        'name': _app.profile.name.isEmpty ? 'Chauffeur' : _app.profile.name,
        'missions': FieldValue.increment(1),
        'passed': FieldValue.increment(success ? 1 : 0),
        'scoreSum': FieldValue.increment(score),
        'best': _app.profile.stat('pro_best_$kind') > score ? _app.profile.stat('pro_best_$kind') : score,
        'kinds': {kind: FieldValue.increment(1)},
        'lastAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Company report failed: $e');
    }
  }

  /// Drivers of the company [code] (owner only).
  Future<List<DriverReport>> drivers(String code) async {
    final q = await _db.collection('companies').doc(code).collection('drivers').get();
    final out = <DriverReport>[];
    for (final d in q.docs) {
      final j = d.data();
      int n(String k) => (j[k] as num?)?.toInt() ?? 0;
      out.add(DriverReport(
        d.id,
        j['name'] as String? ?? '?',
        n('missions'),
        n('passed'),
        n('scoreSum'),
        n('best'),
        (j['lastAt'] as Timestamp?)?.toDate(),
        ((j['kinds'] as Map?) ?? const {}).map((k, v) => MapEntry(k as String, (v as num).toInt())),
      ));
    }
    out.sort((a, b) => b.average.compareTo(a.average));
    return out;
  }
}
