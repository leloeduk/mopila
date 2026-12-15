import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../app_state.dart';

/// What an account may do, read from Firestore at sign-in:
///
/// members/{uid}  { role: 'user' | 'admin', plan: 'free' | 'pro' }
///
/// Only an administrator writes these documents (Firebase console, or an
/// admin account): a player cannot make themself Pro or admin. The older
/// `admins/{uid}` documents (ad moderators) still count as admin.
///
/// * free: the whole game, as it is today (nothing is taken away).
/// * pro: everything in free, plus the Pro advantages ([AppState.isPro]).
/// * admin: every mode (free and Pro) and every step unlocked, plus the
///   moderation of the billboard ads.
class Membership {
  Membership._();
  static final Membership instance = Membership._();

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// Loads the role and the plan of [uid] into [AppState].
  /// End of the paid period, if the plan was bought.
  DateTime? proUntil;

  Future<void> load(String uid) async {
    final app = AppState.instance;
    proUntil = null;
    var role = 'user', plan = 'free';
    try {
      final m = await _db.collection('members').doc(uid).get().timeout(const Duration(seconds: 6));
      final d = m.data();
      if (d != null) {
        if (d['role'] == 'admin') role = 'admin';
        // A paid plan (OpenPay) runs until proUntil; one set by hand by an
        // admin has no end date.
        final until = d['proUntil'];
        final running = until is! Timestamp || until.toDate().isAfter(DateTime.now());
        if ((d['plan'] == 'pro' || d['plan'] == 'ecole') && running) plan = d['plan'] as String;
        proUntil = until is Timestamp ? until.toDate() : null;
      }
    } catch (e) {
      debugPrint('Membership not read: $e');
    }
    if (role != 'admin') {
      try {
        if ((await _db.collection('admins').doc(uid).get().timeout(const Duration(seconds: 6))).exists) role = 'admin';
      } catch (_) {}
    }
    app.setAccess(role: role, plan: plan);
  }

  void clear() => AppState.instance.setAccess(role: 'user', plan: 'free');
}
