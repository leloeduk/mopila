import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_scene/scene.dart';

import '../app_state.dart';
import '../drive/city_exam.dart';
import '../drive/glb_models.dart';
import 'sound/sound.dart';
import '../drive/gpu_queue.dart';

/// Background loading: while the learner is on the menus, the sounds, the
/// 3D engine's shaders, the 3D models and the chosen city's map are
/// prepared so a drive starts fast.
class Preloader {
  Preloader._();
  static String? _city;

  /// Starts (once per city) after the first screen has settled.
  static void warmUp({Duration delay = const Duration(milliseconds: 600)}) {
    final app = AppState.instance;
    if (_city == app.cityId) return;
    _city = app.cityId;
    Timer(delay, () async {
      // Sounds first (on phones there is no browser lock): written and
      // loaded off the UI thread, so the first tap already sounds.
      if (!kIsWeb) Sound.instance.unlock();
      try {
        await GpuQueue.run(Scene.initializeStaticResources);
      } catch (_) {}
      final c = app.city;
      if (c.hasMap) unawaited(loadCityMap(c).then<void>((_) {}, onError: (Object _) {}));
      // The 3D models (coaches, stations, tolls, landmarks): loaded once.
      unawaited(GlbModels.load().then<void>((_) {}, onError: (Object _) {}));
    });
  }
}
