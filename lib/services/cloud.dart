import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../app_state.dart';

class LeaderEntry {
  LeaderEntry(this.uid, this.name, this.xp, this.level, this.licensed, this.streak);
  final String uid, name;
  final int xp, level, streak;
  final bool licensed;
}

/// Keeps the signed-in learner's progress in Firestore and publishes their
/// public score to the leaderboard.
///
/// users/{uid}        full progress (private)
/// leaderboard/{uid}  name, xp, level, licensed, streak (readable by everyone signed in)
class CloudSync {
  CloudSync._();
  static final CloudSync instance = CloudSync._();

  String? _uid;
  Timer? _debounce;
  bool _listening = false;
  String _lastPushed = '';

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// Pulls the cloud copy, merges it with the device copy, then keeps
  /// pushing changes. A brand-new account inherits the guest progress.
  Future<void> start(String uid, {Profile? carryOver}) async {
    _uid = uid;
    final app = AppState.instance;
    try {
      final snap = await _db.collection('users').doc(uid).get().timeout(const Duration(seconds: 6));
      var p = app.profile;
      if (snap.exists && snap.data() != null) {
        p = Profile.merge(p, Profile.fromJson(snap.data()!));
      } else if (carryOver != null && !carryOver.isEmpty) {
        final name = p.name;
        p = Profile.merge(p, carryOver)..name = name.isNotEmpty ? name : carryOver.name;
      }
      app.adopt(p);
    } catch (e) {
      debugPrint('Cloud pull failed: $e');
    }
    if (!_listening) {
      app.addListener(_changed);
      _listening = true;
    }
    // A write only completes when the server answers: never wait for it
    // (offline or slow network would hold up the start).
    unawaited(push());
  }

  void stop() {
    _uid = null;
    _debounce?.cancel();
  }

  /// At most one write every [_minGap] while playing (a drive changes the
  /// progress many times a minute): with thousands of players the writes,
  /// and the bill, stay bounded. [flush] sends at once (end of a drive, app
  /// sent to the background).
  static const _minGap = Duration(seconds: 30);
  DateTime _lastPushAt = DateTime.fromMillisecondsSinceEpoch(0);

  void _changed() {
    if (_uid == null || _debounce?.isActive == true) return;
    final since = DateTime.now().difference(_lastPushAt);
    final wait = since >= _minGap ? const Duration(seconds: 3) : _minGap - since;
    _debounce = Timer(wait, push);
  }

  /// Sends the pending progress now.
  Future<void> flush() {
    _debounce?.cancel();
    return push();
  }

  String _lastBoard = '';

  Future<void> push() async {
    final uid = _uid;
    if (uid == null) return;
    final app = AppState.instance;
    if (app.profileId != uid) return;
    final data = app.profile.toJson();
    final key = jsonEncode(data);
    if (key == _lastPushed) return;
    _lastPushed = key;
    _lastPushAt = DateTime.now();
    final board = {
      'name': app.profile.name.isEmpty ? 'Élève' : app.profile.name,
      'xp': app.profile.xp,
      'level': app.level,
      'licensed': app.licensed,
      'streak': app.streak,
    };
    final boardKey = jsonEncode(board);
    try {
      final batch = _db.batch()..set(_db.collection('users').doc(uid), data);
      // The public line only when it changed (most changes are private).
      if (boardKey != _lastBoard) {
        batch.set(_db.collection('leaderboard').doc(uid), {...board, 'updatedAt': FieldValue.serverTimestamp()});
      }
      await batch.commit().timeout(const Duration(seconds: 20));
      _lastBoard = boardKey;
    } catch (e) {
      _lastPushed = '';
      debugPrint('Cloud push failed: $e');
    }
  }

  /// The leaderboard, kept two minutes: opening the page again costs no
  /// reads.
  final Map<int, (DateTime, List<LeaderEntry>)> _boardCache = {};

  Future<List<LeaderEntry>> leaderboard({int limit = 50, bool fresh = false}) async {
    final c = _boardCache[limit];
    if (!fresh && c != null && DateTime.now().difference(c.$1) < const Duration(minutes: 2)) return c.$2;
    final r = await _leaderboard(limit);
    _boardCache[limit] = (DateTime.now(), r);
    return r;
  }

  Future<List<LeaderEntry>> _leaderboard(int limit) async {
    final q = await _db.collection('leaderboard').orderBy('xp', descending: true).limit(limit).get().timeout(const Duration(seconds: 10));
    return [
      for (final d in q.docs)
        LeaderEntry(
          d.id,
          d.data()['name'] as String? ?? '?',
          (d.data()['xp'] as num?)?.toInt() ?? 0,
          (d.data()['level'] as num?)?.toInt() ?? 1,
          d.data()['licensed'] == true,
          (d.data()['streak'] as num?)?.toInt() ?? 0,
        ),
    ];
  }
}
