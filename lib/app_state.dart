import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'world/regions.dart';

enum Lang { fr, en }

/// A bilingual string. `t(lang)` picks the right one.
class L {
  const L(this.fr, this.en);
  final String fr, en;
  String t(Lang lang) => lang == Lang.fr ? fr : en;
}

/// The three steps of the licence, in order.
enum Stage { code, plateau, city }

// ------------------------------------------------------------ gamification

/// Something worth celebrating on screen.
class Reward {
  Reward(this.icon, this.title, {this.subtitle, this.xp = 0, this.big = false});
  final String icon;
  final L title;
  final L? subtitle;
  final int xp;
  final bool big;
}

class Achievement {
  const Achievement(this.id, this.icon, this.title, this.desc, this.earned);
  final String id, icon;
  final L title, desc;
  final bool Function(Profile p) earned;
}

final achievements = <Achievement>[
  Achievement('first', '🚦', const L('Premiers pas', 'First steps'), const L('Répondre à une première question', 'Answer a first question'),
      (p) => p.stat('code_answered') >= 1),
  Achievement('code_ok', '📘', const L('Code en poche', 'Code passed'), const L('Réussir l\'examen du code', 'Pass the code exam'),
      (p) => p.passed[Stage.code]!),
  Achievement('code_40', '🧠', const L('Sans faute', 'Flawless'), const L('Obtenir 40/40 au code', 'Score 40/40 on the code'),
      (p) => p.stat('code_perfect') >= 1),
  Achievement('scholar', '🎓', const L('Studieux', 'Scholar'), const L('200 bonnes réponses au code', '200 correct code answers'),
      (p) => p.stat('code_correct') >= 200),
  Achievement('clean', '🟠', const L('Pas un plot', 'Not a cone'),
      const L('Réussir un exercice du plateau sans toucher de plot', 'Pass a yard exercise without touching a cone'),
      (p) => p.stat('clean_exercise') >= 1),
  Achievement('creneau', '🅿️', const L('Roi du créneau', 'Parking king'), const L('Réussir un créneau', 'Pass a parallel park'),
      (p) => p.stat('parallel_ok') >= 1),
  Achievement('yard_ok', '🏁', const L('Plateau validé', 'Yard passed'), const L('Réussir l\'épreuve du plateau', 'Pass the yard test'),
      (p) => p.passed[Stage.plateau]!),
  Achievement('stop20', '🛑', const L('Pro du STOP', 'STOP pro'), const L('20 arrêts parfaits au STOP', '20 perfect stops at STOP signs'),
      (p) => p.stat('stop_ok') >= 20),
  Achievement('blink50', '↪️', const L('Clignotant d\'or', 'Golden indicator'), const L('Signaler 50 changements de direction', 'Indicate 50 turns'),
      (p) => p.stat('indicator_ok') >= 50),
  Achievement('km10', '🛣️', const L('Explorateur', 'Explorer'), const L('Rouler 10 km en ville', 'Drive 10 km in town'),
      (p) => p.stat('meters') >= 10000),
  Achievement('night', '🌙', const L('Oiseau de nuit', 'Night owl'), const L('Conduire 500 m de nuit', 'Drive 500 m at night'),
      (p) => p.stat('night_drive') >= 1),
  Achievement('perfect_city', '💎', const L('Conduite parfaite', 'Perfect drive'),
      const L('Réussir l\'examen en ville sans aucune faute', 'Pass the city test with no fault'),
      (p) => p.stat('city_perfect') >= 1),
  Achievement('licence', '🪪', const L('Permis obtenu', 'Licensed'), const L('Valider les trois étapes', 'Pass all three steps'),
      (p) => Stage.values.every((s) => p.passed[s]!)),
  Achievement('traveller', '🧭', const L('Grand voyageur', 'Traveller'), const L('Terminer une étape de route nationale', 'Finish a national road leg'),
      (p) => p.stat('trip_legs') >= 1),
  Achievement('rn1', '🛣️', const L('Pointe-Noire – Brazzaville', 'Pointe-Noire – Brazzaville'),
      const L('Parcourir toute la RN1 du Congo', 'Drive the whole RN1 of Congo'), (p) => p.stat('trip_rn1_cg_all') >= 1),
  Achievement('pro', '🚕', const L('Chauffeur pro', 'Pro driver'), const L('Réussir 5 missions professionnelles', 'Pass 5 professional missions'),
      (p) => p.stat('pro_ok') >= 5),
  Achievement('student', '📚', const L('Bon élève', 'Good student'), const L('Terminer 5 leçons du cours', 'Finish 5 course lessons'),
      (p) => p.stat('lesson_done') >= 5),
  if (Country.showRdc) Achievement('two_congos', '🤝', const L('Deux rives', 'Both banks'),
      const L('Conduire à Brazzaville et à Kinshasa', 'Drive in Brazzaville and in Kinshasa'),
      (p) => p.stat('city_brazzaville') >= 1 && p.stat('city_kinshasa') >= 1),
  Achievement('streak7', '🔥', const L('Une semaine de feu', 'On fire'), const L('Série de 7 jours', '7-day streak'),
      (p) => p.bestStreak >= 7),
  Achievement('stage1', '🥉', const L('Première étape', 'First stage'), const L('Terminer une étape du code', 'Complete a code stage'),
      (p) => p.stat('code_stage') >= 1),
  Achievement('stage3', '🥈', const L('Trois étapes', 'Three stages'), const L('Terminer 3 étapes du code', 'Complete 3 code stages'),
      (p) => p.stat('code_stage') >= 3),
  Achievement('stage6', '🥇', const L('Expert du code', 'Code expert'), const L('Terminer 6 étapes du code', 'Complete 6 code stages'),
      (p) => p.stat('code_stage') >= 6),
  Achievement('perfect10', '🎯', const L('Dix sur dix', 'Ten out of ten'), const L('Une série parfaite (10/10)', 'A perfect series (10/10)'),
      (p) => p.stat('series_perfect') >= 1),
  Achievement('streak30', '🌋', const L('Un mois de feu', 'A month on fire'), const L('Série de 30 jours', '30-day streak'),
      (p) => p.bestStreak >= 30),
  Achievement('series25', '📗', const L('Marathon du code', 'Code marathon'), const L('Réussir 25 séries', 'Pass 25 series'),
      (p) => p.stat('series_passed') >= 25),
  Achievement('lvl5', '⭐', const L('Conducteur confirmé', 'Seasoned driver'), const L('Atteindre le niveau 5', 'Reach level 5'),
      (p) => levelOf(p.xp) >= 5),
];

/// Cumulative XP needed to reach [level] (level 1 = 0 XP).
int xpForLevel(int level) => 50 * (level - 1) * level;

int levelOf(int xp) {
  var l = 1;
  while (xp >= xpForLevel(l + 1)) {
    l++;
  }
  return l;
}

const _titles = [
  L('Piéton', 'Pedestrian'),
  L('Apprenti', 'Apprentice'),
  L('Élève conducteur', 'Learner driver'),
  L('Conducteur', 'Driver'),
  L('Conducteur confirmé', 'Seasoned driver'),
  L('Pilote urbain', 'City pilot'),
  L('As du volant', 'Ace driver'),
  L('Légende de la route', 'Road legend'),
];

L levelTitle(int level) => _titles[math.min(level, _titles.length) - 1];

/// A daily challenge.
class Challenge {
  const Challenge(this.id, this.text, this.stat, this.target, {this.needs});
  final String id;
  final L text;
  final String stat;
  final int target;

  /// Only offered once this stage is unlocked.
  final Stage? needs;
}

const challengePool = <Challenge>[
  Challenge('code10', L('Réponds juste à 10 questions du code', 'Answer 10 code questions correctly'), 'code_correct', 10),
  Challenge('series1', L('Réussis une série de 10 questions', 'Pass a 10-question series'), 'series_passed', 1),
  Challenge('series2', L('Réussis 2 séries de 10 questions', 'Pass two 10-question series'), 'series_passed', 2),
  Challenge('exam1', L('Passe un examen blanc du code', 'Take a mock code exam'), 'code_exam', 1),
  Challenge('practice1', L('Termine une révision par thème', 'Finish a topic practice'), 'practice_done', 1),
  Challenge('km2', L('Roule 2 km en ville', 'Drive 2 km in town'), 'meters', 2000),
  Challenge('lesson1', L('Termine une leçon du cours', 'Finish a course lesson'), 'lesson_done', 1),
  Challenge('pro1', L('Réussis une mission pro (taxi, livraison, bus)', 'Pass a pro mission (taxi, delivery, bus)'), 'pro_ok', 1),
  Challenge('stops3', L('Marque 3 arrêts parfaits au STOP', 'Make 3 perfect stops at STOP signs'), 'stop_ok', 3),
  Challenge('blink5', L('Mets le clignotant à 5 virages', 'Indicate at 5 turns'), 'indicator_ok', 5),
  Challenge('yard1', L('Réussis un exercice du plateau', 'Pass a yard exercise'), 'exercise_ok', 1, needs: Stage.plateau),
  Challenge('code20', L('Réponds juste à 20 questions du code', 'Answer 20 code questions correctly'), 'code_correct', 20),
  Challenge('answer30', L('Réponds à 30 questions du code', 'Answer 30 code questions'), 'code_answered', 30),
  Challenge('km1', L('Roule 1 km en ville', 'Drive 1 km in town'), 'meters', 1000),
  Challenge('km5', L('Roule 5 km en ville', 'Drive 5 km in town'), 'meters', 5000),
  Challenge('stops6', L('Marque 6 arrêts parfaits au STOP', 'Make 6 perfect stops at STOP signs'), 'stop_ok', 6),
  Challenge('blink10', L('Mets le clignotant à 10 virages', 'Indicate at 10 turns'), 'indicator_ok', 10),
  Challenge('night1', L('Conduis de nuit', 'Drive at night'), 'night_drive', 1),
  Challenge('lesson2', L('Termine 2 leçons du cours', 'Finish 2 course lessons'), 'lesson_done', 2),
  Challenge('park1', L('Réussis un créneau', 'Pass a parallel parking'), 'parallel_ok', 1, needs: Stage.plateau),
  Challenge('clean1', L('Un exercice du plateau sans faute', 'A fault-free yard exercise'), 'clean_exercise', 1, needs: Stage.plateau),
];

/// Endless bonus challenges: once the three daily ones are done, number [k]
/// (0, 1, 2…) appears, then [k] + 1, and so on. The stat rotates and the
/// target grows every four challenges, so there is always something next.
Challenge bonusChallenge(int k) {
  const steps = [('meters', 1000), ('code_correct', 5), ('stop_ok', 2), ('indicator_ok', 3)];
  final (stat, step) = steps[k % steps.length];
  final n = step * (1 + k ~/ steps.length ~/ 2);
  final text = switch (stat) {
    'meters' => L('Roule ${n / 1000} km de plus', 'Drive ${n / 1000} km more'),
    'code_correct' => L('Réponds juste à $n questions de plus', 'Answer $n more questions correctly'),
    'stop_ok' => L('Marque $n arrêts parfaits de plus au STOP', 'Make $n more perfect stops'),
    _ => L('Mets le clignotant à $n virages de plus', 'Indicate at $n more turns'),
  };
  return Challenge('bonus$k', text, stat, n);
}

String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Everything saved for one learner (guest or account).
class Profile {
  String name = '';
  int xp = 0;
  final Map<Stage, bool> passed = {for (final s in Stage.values) s: false};
  final Map<Stage, int> best = {for (final s in Stage.values) s: 0};
  int examAttempts = 0;
  final Set<String> badges = {};
  final Map<String, int> stats = {};
  int streak = 0, bestStreak = 0;
  String lastDay = '';
  String day = '';
  final Map<String, int> today = {};
  final Set<String> todayDone = {};

  int stat(String k) => stats[k] ?? 0;

  bool get isEmpty => xp == 0 && stats.isEmpty && !passed.values.any((v) => v);

  Map<String, dynamic> toJson() => {
    'name': name,
    'xp': xp,
    'passed': {for (final s in Stage.values) s.name: passed[s]},
    'best': {for (final s in Stage.values) s.name: best[s]},
    'attempts': examAttempts,
    'badges': badges.toList(),
    'stats': stats,
    'streak': streak,
    'bestStreak': bestStreak,
    'lastDay': lastDay,
    'day': day,
    'today': today,
    'todayDone': todayDone.toList(),
  };

  static Profile fromJson(Map<String, dynamic> j) {
    final p = Profile()
      ..name = j['name'] as String? ?? ''
      ..xp = (j['xp'] as num?)?.toInt() ?? 0
      ..examAttempts = (j['attempts'] as num?)?.toInt() ?? 0
      ..streak = (j['streak'] as num?)?.toInt() ?? 0
      ..bestStreak = (j['bestStreak'] as num?)?.toInt() ?? 0
      ..lastDay = j['lastDay'] as String? ?? ''
      ..day = j['day'] as String? ?? '';
    final passed = (j['passed'] as Map?) ?? const {};
    final best = (j['best'] as Map?) ?? const {};
    for (final s in Stage.values) {
      p.passed[s] = passed[s.name] == true;
      p.best[s] = (best[s.name] as num?)?.toInt() ?? 0;
    }
    p.badges.addAll(((j['badges'] as List?) ?? const []).cast<String>());
    ((j['stats'] as Map?) ?? const {}).forEach((k, v) => p.stats[k as String] = (v as num).toInt());
    ((j['today'] as Map?) ?? const {}).forEach((k, v) => p.today[k as String] = (v as num).toInt());
    p.todayDone.addAll(((j['todayDone'] as List?) ?? const []).cast<String>());
    return p;
  }

  /// Combines two copies of the same learner (device and cloud), keeping the
  /// best of each.
  static Profile merge(Profile a, Profile b) {
    final p = Profile.fromJson(a.toJson());
    if (p.name.isEmpty) p.name = b.name;
    p.xp = math.max(a.xp, b.xp);
    for (final s in Stage.values) {
      p.passed[s] = a.passed[s]! || b.passed[s]!;
      p.best[s] = math.max(a.best[s]!, b.best[s]!);
    }
    p.examAttempts = math.max(a.examAttempts, b.examAttempts);
    p.badges.addAll(b.badges);
    b.stats.forEach((k, v) => p.stats[k] = math.max(p.stat(k), v));
    if (b.lastDay.compareTo(a.lastDay) > 0) {
      p
        ..lastDay = b.lastDay
        ..streak = b.streak;
    }
    p.bestStreak = math.max(a.bestStreak, b.bestStreak);
    if (b.day.compareTo(a.day) > 0) {
      p
        ..day = b.day
        ..today.clear()
        ..today.addAll(b.today)
        ..todayDone.clear()
        ..todayDone.addAll(b.todayDone);
    }
    return p;
  }
}

/// Sound options chosen by the player.
class SoundSettings {
  /// Master switch.
  bool on = true;
  bool engine = true;

  /// Road events: speeding, collisions, faults, indicators, horn, success.
  bool effects = true;

  /// Spoken alerts (faults, speeding, arrival).
  bool voice = true;

  /// Spoken GPS directions ("turn right in 50 m").
  bool gps = true;

  /// Background music of the menus and the drives (the Mopila pack).
  bool music = true;
  double volume = 0.8;
}

/// App-wide state: language, the current learner's progress and rewards.
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState instance = AppState._();

  SharedPreferences? _prefs;
  Lang lang = Lang.fr;
  bool highQuality = true;

  /// Garage: the vehicle the player drives (PlayerVehicleKind name) and the
  /// paint of the driving-school car.
  String vehicleKind = 'car';
  int carColor = 0;

  void setVehicle({String? kind, int? color}) {
    if (kind != null) {
      vehicleKind = kind;
      _prefs?.setString('vehicle', kind);
    }
    if (color != null) {
      carColor = color;
      _prefs?.setInt('car_color', color);
    }
    notifyListeners();
  }

  // ------------------------------------------------------------ access

  /// Role of the account ('user' or 'admin') and its plan ('free' or
  /// 'pro'), from Firestore (see services/membership.dart).
  String role = 'user', plan = 'free';
  bool get isAdmin => role == 'admin';

  /// Pro advantages: +50 % XP, every code series open at once, exclusive
  /// paints in the garage, the PRO badge. Only from a paid pack (one month
  /// or one year): being admin no longer makes an account Pro.
  bool get isPro => plan == 'pro' || plan == 'ecole';

  /// Driving-school plan: Pro, plus the school space (its pupils' results).
  bool get isEcole => plan == 'ecole';

  /// "Gratuit", "Pro" or "Auto-école", for the profile.
  L get planLabel => plan == 'ecole' ? const L('Auto-école', 'Driving school') : plan == 'pro' ? const L('Pro', 'Pro') : const L('Gratuit', 'Free');

  void setAccess({required String role, required String plan}) {
    this.role = role;
    this.plan = plan;
    notifyListeners();
  }

  /// The terms of use were accepted on this device (needed before playing).
  bool get termsAccepted => flag('terms_v1');
  void acceptTerms() {
    setFlag('terms_v1', true);
    profile.stats['terms_v1'] = clock().millisecondsSinceEpoch ~/ 86400000;
    save();
    notifyListeners();
  }

  /// Sound options (engine, road events, voice), shared by every profile.
  final SoundSettings sound = SoundSettings();

  void setSound({bool? on, bool? engine, bool? effects, bool? voice, bool? gps, bool? music, double? volume}) {
    final s = sound;
    if (on != null) s.on = on;
    if (engine != null) s.engine = engine;
    if (effects != null) s.effects = effects;
    if (voice != null) s.voice = voice;
    if (gps != null) s.gps = gps;
    if (music != null) s.music = music;
    if (volume != null) s.volume = volume.clamp(0.0, 1.0);
    final p = _prefs;
    if (p != null) {
      p.setBool('snd_on', s.on);
      p.setBool('snd_engine', s.engine);
      p.setBool('snd_fx', s.effects);
      p.setBool('snd_voice', s.voice);
      p.setBool('snd_gps', s.gps);
      p.setBool('snd_music', s.music);
      p.setDouble('snd_vol', s.volume);
    }
    notifyListeners();
  }

  /// City where the learner drives (see world/regions.dart).
  String cityId = 'pointe_noire';
  CityInfo get city => cityById(cityId);
  Country get country => city.country;

  void setCity(String id) {
    cityId = id;
    _prefs?.setString('city', id);
    notifyListeners();
  }

  /// Company this account manages (its code), or null.
  String? get companyOwned => _prefs?.getString('company_owned_$profileId');
  void setCompanyOwned(String code) {
    _prefs?.setString('company_owned_$profileId', code);
    notifyListeners();
  }

  /// Company the driver belongs to (professional module), or null.
  String? get companyCode => _prefs?.getString('company_$profileId');
  void setCompany(String? code) {
    if (code == null) {
      _prefs?.remove('company_$profileId');
    } else {
      _prefs?.setString('company_$profileId', code);
    }
    notifyListeners();
  }

  /// Profile id: 'guest' or the account uid.
  String profileId = 'guest';
  Profile profile = Profile();

  /// Rewards to show (XP, badges, level ups, challenges).
  final rewards = StreamController<Reward>.broadcast();

  /// Overridable "now", for tests.
  DateTime Function() clock = DateTime.now;

  // ---- Used across the app.
  Map<Stage, bool> get passed => profile.passed;
  Map<Stage, int> get best => profile.best;
  int get examAttempts => profile.examAttempts;
  int get xp => profile.xp;
  int get level => levelOf(profile.xp);

  /// Progress inside the current level, 0..1.
  double get levelProgress {
    final a = xpForLevel(level), b = xpForLevel(level + 1);
    return (profile.xp - a) / (b - a);
  }

  String t(L s) => s.t(lang);
  String tr(String fr, String en) => lang == Lang.fr ? fr : en;

  bool get licensed => Stage.values.every((s) => passed[s]!);

  /// Set when the last result delivered the licence (the result screen
  /// then offers the certificate).
  bool justLicensed = false;

  /// Date the licence was delivered (older profiles: today).
  DateTime get licenceDate {
    final d = profile.stats['licence_day'];
    return d == null ? clock() : DateTime.fromMillisecondsSinceEpoch(d * 86400000);
  }

  /// Certificate number (stable for the profile).
  String get licenceNumber {
    final n = profile.stats['licence_no'] ?? (100000 + profileId.hashCode.abs() % 899999);
    return 'MOP-${country.code}-$n';
  }

  /// A stage is open once every stage before it is passed.
  /// Admins open every step (to test the whole game).
  bool unlocked(Stage s) => isAdmin || Stage.values.takeWhile((x) => x != s).every((x) => passed[x]!);

  Future<void> load({String profile = 'guest'}) async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final p = _prefs!;
      lang = p.getString('lang') == 'en' ? Lang.en : Lang.fr;
      cityId = p.getString('city') ?? 'pointe_noire';
      // A city set aside (DR Congo for now) falls back to Pointe-Noire.
      if (!cities.any((c) => c.id == cityId)) cityId = 'pointe_noire';
      sound
        ..on = p.getBool('snd_on') ?? true
        ..engine = p.getBool('snd_engine') ?? true
        ..effects = p.getBool('snd_fx') ?? true
        ..voice = p.getBool('snd_voice') ?? true
        ..gps = p.getBool('snd_gps') ?? true
        ..music = p.getBool('snd_music') ?? true
        ..volume = p.getDouble('snd_vol') ?? 0.8;
      // Phones default to fast graphics (no shadows / ambient occlusion).
      highQuality = p.getBool('hq') ??
          (!kIsWeb && defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS);
      tiltSteer = p.getBool('tilt') ?? false;
      vehicleKind = p.getString('vehicle') ?? 'car';
      carColor = p.getInt('car_color') ?? 0;
    } catch (_) {
      // Storage unavailable (private window): progress lives in memory.
    }
    switchProfile(profile);
  }

  /// Small settings shared by every profile.
  bool flag(String key) => _prefs?.getBool(key) ?? false;
  void setFlag(String key, bool v) => _prefs?.setBool(key, v);

  /// Loads the saved progress of [id] (creating it if new).
  void switchProfile(String id, {String? name}) {
    profileId = id;
    profile = _read(id) ?? _legacy(id) ?? Profile();
    if (name != null && name.isNotEmpty && profile.name.isEmpty) profile.name = name;
    _rollDay();
    notifyListeners();
  }

  Profile? _read(String id) {
    final raw = _prefs?.getString('profile_$id');
    if (raw == null) return null;
    try {
      return Profile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// Progress saved by versions before profiles existed.
  Profile? _legacy(String id) {
    final p = _prefs;
    if (id != 'guest' || p == null || !p.containsKey('passed_code')) return null;
    final pr = Profile();
    for (final s in Stage.values) {
      pr.passed[s] = p.getBool('passed_${s.name}') ?? false;
      pr.best[s] = p.getInt('best_${s.name}') ?? 0;
    }
    pr.examAttempts = p.getInt('attempts') ?? 0;
    return pr;
  }

  /// Progress of the guest profile on this device (carried to a new account).
  Profile? get guestProfile => _read('guest') ?? _legacy('guest');

  /// Replaces the current profile (after a cloud merge).
  void adopt(Profile p) {
    profile = p;
    _rollDay();
    _checkBadges(silent: true);
    save();
    notifyListeners();
  }

  void save() {
    _prefs?.setString('profile_$profileId', jsonEncode(profile.toJson()));
  }

  /// Tells the screens that the progress changed.
  void touch() => notifyListeners();

  void setName(String name) {
    profile.name = name.trim();
    save();
    notifyListeners();
  }

  void setLang(Lang l) {
    lang = l;
    _prefs?.setString('lang', l.name);
    notifyListeners();
  }

  /// Steer by tilting the phone like a steering wheel instead of the left
  /// and right buttons.
  bool tiltSteer = false;

  void toggleTilt() {
    tiltSteer = !tiltSteer;
    _prefs?.setBool('tilt', tiltSteer);
    notifyListeners();
  }

  void toggleQuality() {
    highQuality = !highQuality;
    _prefs?.setBool('hq', highQuality);
    notifyListeners();
  }

  // ------------------------------------------------------------ progress

  /// Records a result (score in 0..100 or questions right) for [s].
  void record(Stage s, {required bool success, required int score, bool perfect = false}) {
    _activity();
    if (s == Stage.city) profile.examAttempts++;
    if (score > best[s]!) best[s] = score;
    final first = success && !passed[s]!;
    final wasLicensed = licensed;
    if (success) {
      passed[s] = true;
      if (!wasLicensed && licensed) {
        // Licence delivered: date and certificate number, kept with the profile.
        final now = clock();
        profile.stats['licence_day'] = now.millisecondsSinceEpoch ~/ 86400000;
        profile.stats['licence_no'] = 100000 + math.Random(now.microsecondsSinceEpoch).nextInt(899999);
        justLicensed = true;
      }
      final xp = switch (s) { Stage.code => 100, Stage.plateau => 150, Stage.city => 300 };
      final n = _stageName(s);
      addXp(
        first ? xp : xp ~/ 3,
        first ? L('Étape réussie : ${n.fr}', 'Step passed: ${n.en}') : L('Encore réussi : ${n.fr}', 'Passed again: ${n.en}'),
      );
    }
    if (perfect) event(s == Stage.code ? 'code_perfect' : 'city_perfect');
    _checkBadges();
    save();
    notifyListeners();
  }

  /// A professional mission ended ([kind] = taxi, delivery, bus).
  void recordPro(String kind, {required bool success, required int score, required int done}) {
    profile.stats['pro_best_$kind'] = math.max(profile.stat('pro_best_$kind'), score);
    if (success) {
      addXp(60, L('Mission pro réussie', 'Pro mission passed'));
      event('pro_ok');
      event('pro_$kind');
    } else {
      event('pro_try');
    }
    lastPro = (kind: kind, success: success, score: score, done: done);
    save();
    notifyListeners();
  }

  /// Last professional result (reported to the company, if any).
  ({String kind, bool success, int score, int done})? lastPro;

  /// A national road leg was driven to the end.
  void recordTrip(String corridor, int leg, double km) {
    final key = 'trip_${corridor}_$leg';
    final first = profile.stat(key) == 0;
    event(key);
    event('trip_legs');
    event('trip_km', km.round());
    addXp(first ? 80 : 20, L('Étape de voyage terminée', 'Road trip leg done'));
    final c = allCorridors.firstWhere((c) => c.id == corridor);
    if (List.generate(c.stops.length - 1, (i) => profile.stat('trip_${corridor}_$i') > 0).every((d) => d) &&
        profile.stat('trip_${corridor}_all') == 0) {
      event('trip_${corridor}_all');
      rewards.add(Reward('🏁', L('Route terminée : ${c.name.fr}', 'Road completed: ${c.name.en}'), xp: 200, big: true));
      addXp(200);
    }
  }

  bool tripDone(String corridor, int leg) => profile.stat('trip_${corridor}_$leg') > 0;

  /// Course lessons.
  bool lessonDone(String id) => profile.stat('lesson_$id') > 0;
  void completeLesson(String id) {
    if (lessonDone(id)) return;
    event('lesson_$id');
    event('lesson_done');
    addXp(25, const L('Leçon terminée', 'Lesson finished'));
  }

  static L _stageName(Stage s) => switch (s) {
    Stage.code => const L('code de la route', 'highway code'),
    Stage.plateau => const L('plateau', 'yard test'),
    Stage.city => const L('conduite en ville', 'city driving'),
  };

  /// Adds XP, optionally announcing why, and announces level ups.
  void addXp(int amount, [L? why]) {
    if (amount <= 0) return;
    final before = level;
    // Pro: +50 % XP.
    if (isPro) amount = (amount * 1.5).round();
    profile.xp += amount;
    if (why != null) rewards.add(Reward('✨', why, xp: amount));
    if (level > before) {
      rewards.add(Reward('🏆', L('Niveau $level !', 'Level $level!'), subtitle: levelTitle(level), big: true));
    }
    save();
    notifyListeners();
  }

  /// Counts something the learner did ([n] times). Drives badges and the
  /// daily challenges.
  void event(String name, [int n = 1]) {
    _activity();
    profile.stats[name] = profile.stat(name) + n;
    profile.today[name] = (profile.today[name] ?? 0) + n;
    final daily = todayChallenges;
    for (final c in daily) {
      if (profile.todayDone.contains(c.id)) continue;
      if ((profile.today[c.stat] ?? 0) >= c.target) {
        profile.todayDone.add(c.id);
        rewards.add(Reward('🎯', const L('Défi du jour réussi', 'Daily challenge done'), subtitle: c.text, xp: 50));
        addXp(50);
        if (daily.every((x) => profile.todayDone.contains(x.id))) {
          rewards.add(Reward('🌟', const L('Tous les défis du jour !', 'All daily challenges!'), xp: 50, big: true));
          addXp(50);
        }
      }
    }
    _bonusStep(name, n);
    _checkBadges();
    save();
    notifyListeners();
  }

  /// Number of bonus challenges finished today.
  int get bonusDone => profile.todayDone.where((i) => i.startsWith('bonus')).length;

  bool get dailyAllDone => todayChallenges.every((c) => profile.todayDone.contains(c.id));

  /// The bonus challenge being played now (null while the daily ones are open).
  Challenge? get activeBonus => dailyAllDone ? bonusChallenge(bonusDone) : null;

  /// Progress of the active bonus challenge, counted from when it started.
  int bonusProgress(Challenge b) =>
      math.min(b.target, (profile.today[b.stat] ?? 0) - (profile.today['_${b.id}'] ?? (profile.today[b.stat] ?? 0)));

  void _bonusStep(String name, int n) {
    final b = activeBonus;
    if (b == null) return;
    final key = '_${b.id}';
    // First sight of this challenge: start counting before the current event.
    profile.today.putIfAbsent(key, () => math.max(0, (profile.today[b.stat] ?? 0) - (b.stat == name ? n : 0)));
    if (bonusProgress(b) < b.target) return;
    final k = bonusDone;
    profile.todayDone.add(b.id);
    final xp = 20 + 5 * math.min<int>(k, 20);
    rewards.add(Reward('🎯', L('Défi bonus n°${k + 1}', 'Bonus challenge #${k + 1}'), subtitle: b.text, xp: xp));
    addXp(xp);
    if ((k + 1) % 5 == 0) {
      rewards.add(Reward('🌟', L('${k + 1} défis bonus aujourd\'hui !', '${k + 1} bonus challenges today!'), xp: 100, big: true));
      addXp(100);
    }
    // The next one starts from now.
    final next = bonusChallenge(k + 1);
    profile.today['_${next.id}'] = profile.today[next.stat] ?? 0;
  }

  void _checkBadges({bool silent = false}) {
    for (final b in achievements) {
      if (profile.badges.contains(b.id) || !b.earned(profile)) continue;
      profile.badges.add(b.id);
      if (!silent) {
        rewards.add(Reward(b.icon, L('Badge : ${b.title.fr}', 'Badge: ${b.title.en}'), subtitle: b.desc, xp: 30, big: true));
        addXp(30);
      }
    }
  }

  // ------------------------------------------------------------ days

  String get _today => dayKey(clock());

  void _rollDay() {
    if (profile.day != _today) {
      profile
        ..day = _today
        ..today.clear()
        ..todayDone.clear();
    }
  }

  /// The first action of a day keeps the streak alive.
  void _activity() {
    _rollDay();
    final today = _today;
    if (profile.lastDay == today) return;
    final yesterday = dayKey(clock().subtract(const Duration(days: 1)));
    profile.streak = profile.lastDay == yesterday ? profile.streak + 1 : 1;
    profile.bestStreak = math.max(profile.bestStreak, profile.streak);
    profile.lastDay = today;
    final bonus = 10 * math.min<int>(profile.streak, 7);
    rewards.add(Reward('🔥', L('Série : ${profile.streak} jour(s)', 'Streak: ${profile.streak} day(s)'), xp: bonus));
    addXp(bonus);
  }

  /// Streak as shown: 0 once a day has been missed.
  int get streak {
    final y = dayKey(clock().subtract(const Duration(days: 1)));
    return profile.lastDay == _today || profile.lastDay == y ? profile.streak : 0;
  }

  /// Today's three challenges, the same for everyone on a given day.
  List<Challenge> get todayChallenges {
    final pool = challengePool.where((c) => c.needs == null || unlocked(c.needs!)).toList();
    final d = clock();
    pool.shuffle(math.Random(d.year * 10000 + d.month * 100 + d.day));
    return pool.take(3).toList();
  }

  int challengeProgress(Challenge c) => math.min(c.target, profile.today[c.stat] ?? 0);
  bool challengeDone(Challenge c) => profile.todayDone.contains(c.id);

  void resetProgress() {
    final name = profile.name;
    profile = Profile()..name = name;
    _rollDay();
    save();
    notifyListeners();
  }
}
