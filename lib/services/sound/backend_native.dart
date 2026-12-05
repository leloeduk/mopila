import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';

import 'synth.dart';

/// Phone audio: the synthesized sounds are written once as small WAV files
/// and played by a pool of players; the engine is three looping hums
/// cross-faded by speed; speech uses the phone's text-to-speech.
class SoundBackend {
  final Map<Sfx, String> _files = {};
  final List<AudioPlayer> _pool = [];
  int _next = 0;
  final List<AudioPlayer> _engine = [];
  static const _engineFreqs = [40, 70, 110];
  bool _engineOn = false;
  double _fade = 0;
  FlutterTts? _tts;
  bool _starting = false;
  double _volume = 1;

  bool get ready => _files.isNotEmpty;

  void unlock() {
    if (_starting) return;
    _starting = true;
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      final dir = Directory('${(await getTemporaryDirectory()).path}/mopila_sfx');
      await dir.create(recursive: true);
      for (final s in Sfx.values) {
        final f = File('${dir.path}/${s.name}.wav');
        if (!f.existsSync()) await f.writeAsBytes(wav(render(s)));
        _files[s] = f.path;
      }
      for (var i = 0; i < 5; i++) {
        _pool.add(AudioPlayer()..setReleaseMode(ReleaseMode.stop));
      }
      for (final hz in _engineFreqs) {
        final f = File('${dir.path}/engine_$hz.wav');
        if (!f.existsSync()) await f.writeAsBytes(wav(renderEngine(hz)));
        final p = AudioPlayer();
        await p.setReleaseMode(ReleaseMode.loop);
        await p.setVolume(0);
        await p.setSource(DeviceFileSource(f.path));
        _engine.add(p);
      }
    } catch (e) {
      debugPrint('Audio unavailable: $e');
    }
    try {
      _tts = FlutterTts();
      await _tts!.setSpeechRate(0.55);
    } catch (e) {
      debugPrint('Speech unavailable: $e');
    }
  }

  void setVolume(double v) => _volume = v;

  void play(Sfx s, double volume) {
    final path = _files[s];
    if (path == null || _pool.isEmpty) return;
    final p = _pool[_next++ % _pool.length];
    unawaited(p.play(DeviceFileSource(path), volume: volume * _volume).catchError((Object e) {
      debugPrint('Sound failed: $e');
    }));
  }

  void engine({required double freq, required double level}) {
    if (_engine.length != _engineFreqs.length) return;
    // Fade in over about a second after a (re)start.
    _fade = (_fade + 0.02).clamp(0.0, 1.0);
    if (!_engineOn) {
      _engineOn = true;
      _fade = 0;
      for (final p in _engine) {
        unawaited(p.resume());
      }
    }
    // Cross-fade between the two hums around [freq].
    for (var i = 0; i < _engine.length; i++) {
      final f = _engineFreqs[i].toDouble();
      final lo = i == 0 ? 0.0 : _engineFreqs[i - 1].toDouble();
      final hi = i == _engine.length - 1 ? 1e9 : _engineFreqs[i + 1].toDouble();
      double w;
      if (freq <= f) {
        w = i == 0 ? 1 : ((freq - lo) / (f - lo)).clamp(0.0, 1.0);
      } else {
        w = i == _engine.length - 1 ? 1 : (1 - (freq - f) / (hi - f)).clamp(0.0, 1.0);
      }
      unawaited(_engine[i].setVolume(w * level * 4 * _volume * _fade));
    }
  }

  void stopEngine() {
    if (!_engineOn) return;
    _engineOn = false;
    for (final p in _engine) {
      unawaited(p.pause());
    }
  }

  String? _lang;

  void speak(String text, {required bool french, required double volume}) {
    final tts = _tts;
    if (tts == null) return;
    unawaited(() async {
      try {
        final lang = french ? 'fr-FR' : 'en-US';
        if (_lang != lang) {
          _lang = lang;
          await tts.setLanguage(lang);
        }
        await tts.setVolume(volume);
        await tts.speak(text);
      } catch (e) {
        debugPrint('Speech failed: $e');
      }
    }());
  }
}
