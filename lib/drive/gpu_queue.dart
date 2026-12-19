import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;

/// One GPU texture job at a time (a 3D model's textures, a picture read
/// back to pixels...). Old phone GPUs (Mali-T820 on the itel A662L) abort
/// the app when many of them are encoded at once on the IO thread
/// ("blit_pass_gles: Must be able to encode GL commands without error"):
/// on phones they run one after the other, with a short pause between them
/// so the frames in progress finish first.
///
/// Two safeguards keep the 3D from never loading:
/// - a job that takes longer than [_patience] no longer holds the others
///   back (it keeps running, the queue moves on);
/// - [urgent] jobs (what the drive on screen needs now) pass ahead of the
///   background preloading (the 40-odd 3D models loaded from the menus).
class GpuQueue {
  GpuQueue._();
  static final Queue<Future<void> Function()> _jobs = Queue();
  static bool _running = false;
  static const _patience = Duration(seconds: 20);

  static Future<T> run<T>(Future<T> Function() job, {bool urgent = false}) {
    if (kIsWeb) return job();
    final done = Completer<T>();
    Future<void> task() async {
      try {
        done.complete(await job());
      } catch (e, s) {
        done.completeError(e, s);
      }
    }

    urgent ? _jobs.addFirst(task) : _jobs.addLast(task);
    unawaited(_pump());
    return done.future;
  }

  static Future<void> _pump() async {
    if (_running) return;
    _running = true;
    try {
      while (_jobs.isNotEmpty) {
        final task = _jobs.removeFirst();
        await Future<void>.delayed(const Duration(milliseconds: 12));
        await task().timeout(
          _patience,
          onTimeout: () {
            debugPrint('GpuQueue: a job took over ${_patience.inSeconds} s, the queue goes on');
          },
        );
      }
    } finally {
      _running = false;
    }
  }
}
