import 'dart:async';

import 'package:flutter_scene/scene.dart';

import '../app_state.dart';
import '../drive/city_exam.dart';

/// Background loading: while the learner is on the menus, the 3D engine's
/// shaders and the chosen city's map are prepared so a drive starts fast.
class Preloader {
  Preloader._();
  static String? _city;

  /// Starts (once per city) after the first screen has settled.
  static void warmUp({Duration delay = const Duration(seconds: 2)}) {
    final app = AppState.instance;
    if (_city == app.cityId) return;
    _city = app.cityId;
    Timer(delay, () async {
      try {
        await Scene.initializeStaticResources();
      } catch (_) {}
      final c = app.city;
      if (c.hasMap) unawaited(loadCityMap(c).then<void>((_) {}, onError: (Object _) {}));
    });
  }
}
