import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_state.dart';
import 'auth.dart';

/// Links shown in the settings.
class Links {
  static const whatsappGroup = 'https://chat.whatsapp.com/KHZzvbkUJX2HamJzb8uAwG';
  static const web = 'https://mopila-fd7a6.web.app';
  static const playStore = 'https://play.google.com/store/apps/details?id=com.mopila.mopila';
}

/// A newer version published by the team: app_config/version
/// { latest: '1.2.0', minimum: '1.0.0', url: 'https://…', notes: '…' }.
/// (On the web the page itself updates; this is for the installed apps.)
class AppUpdate {
  const AppUpdate(this.latest, this.url, this.notes, {required this.required});
  final String latest, url, notes;

  /// The installed version is below `minimum`: it must be updated.
  final bool required;
}

/// Version, updates, offline mode and problem reports.
class AppInfo {
  AppInfo._();
  static final AppInfo instance = AppInfo._();

  String version = '';

  Future<void> init() async {
    try {
      final p = await PackageInfo.fromPlatform();
      version = p.version;
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    offline.value = prefs.getBool('offline_mode') ?? false;
    if (offline.value) await _applyOffline(true);
  }

  // ------------------------------------------------------------ updates

  /// The update to offer, if the team published a newer version.
  Future<AppUpdate?> checkUpdate() async {
    if (kIsWeb || version.isEmpty) return null;
    try {
      final d = (await FirebaseFirestore.instance.doc('app_config/version').get().timeout(const Duration(seconds: 6))).data();
      final latest = d?['latest'] as String?;
      if (latest == null || compareVersions(latest, version) <= 0) return null;
      final minimum = d?['minimum'] as String? ?? '0.0.0';
      return AppUpdate(
        latest,
        (d?['url'] as String?) ?? (defaultTargetPlatform == TargetPlatform.android ? Links.playStore : Links.web),
        (d?['notes'] as String?) ?? '',
        required: compareVersions(version, minimum) < 0,
      );
    } catch (_) {
      return null;
    }
  }

  /// > 0 when [a] is newer than [b] ("1.10.0" > "1.9.3").
  static int compareVersions(String a, String b) {
    List<int> parts(String v) => v.split(RegExp(r'[+\-]')).first.split('.').map((x) => int.tryParse(x) ?? 0).toList();
    final pa = parts(a), pb = parts(b);
    for (var i = 0; i < 3; i++) {
      final x = i < pa.length ? pa[i] : 0, y = i < pb.length ? pb[i] : 0;
      if (x != y) return x - y;
    }
    return 0;
  }

  // ------------------------------------------------------- offline mode

  /// Offline mode: no network use at all (the game, the code and the
  /// progress all work on the phone; the online parts wait). Changes are
  /// sent when it is turned off again.
  final ValueNotifier<bool> offline = ValueNotifier(false);

  Future<void> setOffline(bool on) async {
    offline.value = on;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('offline_mode', on);
    await _applyOffline(on);
  }

  Future<void> _applyOffline(bool on) async {
    try {
      final db = FirebaseFirestore.instance;
      on ? await db.disableNetwork() : await db.enableNetwork();
    } catch (e) {
      debugPrint('Mode hors ligne : $e');
    }
  }

  // ------------------------------------------------------------ reports

  static const reportKinds = ['bug', 'idee', 'contenu', 'paiement', 'autre'];

  Future<void> report(String kind, String message) async {
    final u = AuthService.instance.user;
    if (u == null) throw StateError('signed-out');
    await FirebaseFirestore.instance.collection('reports').add({
      'uid': u.uid,
      'kind': kind,
      'message': message.trim(),
      'email': u.email ?? '',
      'version': version,
      'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
      'at': FieldValue.serverTimestamp(),
      'status': 'new',
    });
  }

  // ------------------------------------------------------ delete account

  /// Deletes the account and everything that belongs to it (server side),
  /// then the progress kept on this device.
  Future<void> deleteAccount() async {
    await FirebaseFunctions.instanceFor(region: 'europe-west1').httpsCallable('deleteMyAccount').call<Map<String, dynamic>>({
      'confirm': 'SUPPRIMER',
      'company': AppState.instance.companyCode,
    });
    AppState.instance.resetProgress();
    await AuthService.instance.signOut();
  }
}
