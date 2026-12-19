import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../app_state.dart';
import 'auth.dart';

/// A player of the weekly competition.
class Competitor {
  Competitor(this.uid, this.name, this.points, this.drives, this.wins, this.best, this.country, this.city);
  final String uid, name, country, city;
  final int points, drives, wins, best;
}

/// The weekly "Coupe Mopila", open to every signed-in player of Congo and the
/// DRC. Each graded drive (exam, professional mission, road-trip leg) earns
/// its score in points, plus a bonus when it is passed. The week starts on
/// Monday 00:00 UTC.
///
/// competition/{week}/players/{uid}  name, country, city, points, drives, wins, best, updatedAt
class Competition {
  Competition._();
  static final Competition instance = Competition._();

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  AuthService get _auth => AuthService.instance;

  /// Most points one drive can earn (also enforced by the security rules).
  static const maxPerDrive = 120;
  static const passBonus = 20;

  bool get canPlay => _auth.available && _auth.signedIn;

  static DateTime weekStart([DateTime? now]) {
    final n = (now ?? DateTime.now()).toUtc();
    final day = DateTime.utc(n.year, n.month, n.day);
    return day.subtract(Duration(days: day.weekday - 1));
  }

  static String weekId(DateTime start) =>
      '${start.year}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}';

  static String get thisWeek => weekId(weekStart());
  static String get lastWeek => weekId(weekStart().subtract(const Duration(days: 7)));

  /// Time left in the current week.
  static Duration get timeLeft => weekStart().add(const Duration(days: 7)).difference(DateTime.now().toUtc());

  /// Points earned by a drive graded [score] (0..100).
  static int pointsFor(int score, bool passed) => (score + (passed ? passBonus : 0)).clamp(0, maxPerDrive);

  /// Points of this device's player this week (also kept offline).
  int get myPoints => AppState.instance.profile.stat('comp_$thisWeek');

  /// Adds a graded drive to the competition. Returns the points earned.
  int report({required int score, required bool passed}) {
    final pts = pointsFor(score, passed);
    final app = AppState.instance;
    final week = thisWeek;
    app.profile.stats['comp_best_$week'] = score > app.profile.stat('comp_best_$week') ? score : app.profile.stat('comp_best_$week');
    app.event('comp_$week', pts);
    if (!canPlay || pts <= 0 && !passed) return pts;
    _cache.removeWhere((k, _) => k.startsWith('$week/'));
    final c = app.city;
    final name = app.profile.name.isNotEmpty ? app.profile.name : (_auth.user?.displayName ?? 'Élève');
    _db.collection('competition').doc(week).collection('players').doc(_auth.user!.uid).set({
      'name': name.length > 30 ? name.substring(0, 30) : name,
      'country': c.country.code,
      'city': c.name,
      'points': FieldValue.increment(pts),
      'drives': FieldValue.increment(1),
      'wins': FieldValue.increment(passed ? 1 : 0),
      'best': app.profile.stat('comp_best_$week'),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)).catchError((Object e) {
      debugPrint('Competition report failed: $e');
    });
    return pts;
  }

  /// Ranking of [week], best first.
  /// Kept two minutes (a closed week for good): reopening the page costs no
  /// reads.
  final Map<String, (DateTime, List<Competitor>)> _cache = {};

  Future<List<Competitor>> ranking(String week, {int limit = 100}) async {
    final key = '$week/$limit';
    final c = _cache[key];
    final ttl = week == thisWeek ? const Duration(minutes: 2) : const Duration(hours: 12);
    if (c != null && DateTime.now().difference(c.$1) < ttl) return c.$2;
    final r = await _ranking(week, limit);
    _cache[key] = (DateTime.now(), r);
    return r;
  }

  Future<List<Competitor>> _ranking(String week, int limit) async {
    final q = await _db
        .collection('competition')
        .doc(week)
        .collection('players')
        .orderBy('points', descending: true)
        .limit(limit)
        .get();
    return [
      for (final d in q.docs)
        () {
          final j = d.data();
          int n(String k) => (j[k] as num?)?.toInt() ?? 0;
          return Competitor(
            d.id,
            j['name'] as String? ?? '?',
            n('points'),
            n('drives'),
            n('wins'),
            n('best'),
            j['country'] as String? ?? '',
            j['city'] as String? ?? '',
          );
        }(),
    ];
  }
}
