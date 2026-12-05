import 'package:flutter_test/flutter_test.dart';
import 'package:mopila/app_state.dart';

void main() {
  final s = AppState.instance;
  var now = DateTime(2026, 12, 1, 10);

  setUp(() {
    s.clock = () => now;
    s.switchProfile('test_${DateTime.now().microsecondsSinceEpoch}');
    s.resetProgress();
  });

  test('les niveaux suivent l\'XP', () {
    expect(levelOf(0), 1);
    expect(levelOf(99), 1);
    expect(levelOf(100), 2);
    expect(levelOf(xpForLevel(5)), 5);
    expect(levelTitle(1).fr, 'Piéton');
    expect(levelTitle(99).fr, contains('Légende'));
  });

  test('la série augmente chaque jour et repart à 1 après un trou', () {
    now = DateTime(2026, 12, 1, 10);
    s.event('code_answered');
    expect(s.profile.streak, 1);
    s.event('code_answered');
    expect(s.profile.streak, 1, reason: 'même jour');
    now = DateTime(2026, 12, 2, 9);
    s.event('code_answered');
    expect(s.profile.streak, 2);
    now = DateTime(2026, 12, 5, 9);
    expect(s.streak, 0, reason: 'jours manqués');
    s.event('code_answered');
    expect(s.profile.streak, 1);
    expect(s.profile.bestStreak, 2);
  });

  test('un défi du jour terminé rapporte de l\'XP une seule fois', () {
    now = DateTime(2026, 12, 3, 10);
    final c = s.todayChallenges.first;
    expect(s.todayChallenges.length, 3);
    final before = s.xp;
    s.event(c.stat, c.target);
    expect(s.challengeDone(c), isTrue);
    final after = s.xp;
    expect(after - before, greaterThanOrEqualTo(50));
    s.event(c.stat, c.target);
    expect(s.challengeDone(c), isTrue);
  });

  test('les badges se débloquent', () {
    s.event('code_answered');
    expect(s.profile.badges, contains('first'));
    s.record(Stage.code, success: true, score: 40, perfect: true);
    expect(s.profile.badges, containsAll(['code_ok', 'code_40']));
    expect(s.passed[Stage.code], isTrue);
  });

  test('la fusion appareil / cloud garde le meilleur', () {
    final a = Profile()
      ..xp = 300
      ..stats['meters'] = 100;
    a.passed[Stage.code] = true;
    final b = Profile()
      ..name = 'Lelo'
      ..xp = 500
      ..stats['meters'] = 50
      ..badges.add('first');
    final m = Profile.merge(a, b);
    expect(m.xp, 500);
    expect(m.name, 'Lelo');
    expect(m.stat('meters'), 100);
    expect(m.passed[Stage.code], isTrue);
    expect(m.badges, contains('first'));
    expect(Profile.fromJson(m.toJson()).xp, 500);
  });
}
