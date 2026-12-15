import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mopila/app_state.dart';
import 'package:mopila/drive/city_map.dart';
import 'package:mopila/exam/question_bank.dart';
import 'package:vector_math/vector_math.dart' as vm;

void main() {
  late CityMap map;

  setUpAll(() {
    final j = jsonDecode(File('assets/city/pointe_noire.json').readAsStringSync());
    map = CityMap.fromJson(j as Map<String, dynamic>);
  });

  test('la carte de Pointe-Noire contient routes, bâtiments et feux', () {
    expect(map.edges.length, greaterThan(500));
    // Buildings are streamed from per-tile files around the car.
    expect(map.tiled, isTrue);
    var buildings = 0;
    for (final f in Directory('assets/city/pointe_noire').listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
      buildings += ((jsonDecode(f.readAsStringSync()) as Map)['b'] as List).length;
    }
    expect(buildings, greaterThan(1000));
    expect(map.lightNodes, isNotEmpty);
    expect(map.attribution, contains('OpenStreetMap'));
  });

  test('un itinéraire relie deux points et respecte les sens uniques', () {
    final a = map.nearestNode(vm.Vector2(-400, -300));
    final b = map.nearestNode(vm.Vector2(500, 300));
    final r = map.route(a, b);
    expect(r, isNotNull);
    expect(r!.first.from, a);
    expect(r.last.to, b);
    for (var i = 0; i < r.length; i++) {
      final s = r[i];
      expect(map.canDrive(s.edge, s.from), isTrue, reason: 'step $i goes the wrong way');
      if (i > 0) expect(s.from, r[i - 1].to);
    }
  });

  test('le côté droit de la route est positif', () {
    final e = map.edges.firstWhere((e) => e.length > 50);
    final mid = e.at(e.length / 2);
    final d = e.dirAt(e.length / 2);
    final right = mid + vm.Vector2(d.y, -d.x) * 2;
    expect(e.project(right).lateral, closeTo(2, 0.3));
    expect(turnAngle(vm.Vector2(0, 1), vm.Vector2(1, 0)), closeTo(1.5708, 1e-3));
  });

  test('banque de questions valide et bilingue', () {
    expect(questionBank.length, greaterThanOrEqualTo(40));
    for (final q in questionBank) {
      expect(q.correct, inInclusiveRange(0, q.answers.length - 1));
      expect(q.q.fr, isNotEmpty);
      expect(q.q.en, isNotEmpty);
      expect(q.why.en, isNotEmpty);
    }
    for (final t in Topic.values) {
      expect(questionBank.where((q) => q.topic == t), isNotEmpty);
    }
  });

  test('les étapes se débloquent dans l\'ordre', () {
    final s = AppState.instance;
    s.resetProgress();
    expect(s.unlocked(Stage.code), isTrue);
    expect(s.unlocked(Stage.plateau), isFalse);
    s.record(Stage.code, success: true, score: 36);
    expect(s.unlocked(Stage.plateau), isTrue);
    expect(s.unlocked(Stage.city), isFalse);
    expect(s.licensed, isFalse);
  });
}
