import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';

import 'synth.dart';

/// Phone audio: the synthesized sounds are written once (in a background
/// isolate) as small WAV files, each preloaded in two low-latency players so
/// a tap sounds at once; the engine is three looping hums cross-faded by
/// speed; speech uses the phone's text-to-speech. Every player mixes with
/// the others: by default Android gives the audio focus to the last player
/// started, which silenced the engine as soon as an effect played.
class SoundBackend {
  final Map<Sfx, List<AudioPlayer>> _sfx = {};
  final Map<Sfx, int> _turn = {};
  final List<AudioPlayer> _engine = [];
  static const _engineFreqs = [40, 70, 110];
  bool _engineOn = false;
  double _fade = 0;
  FlutterTts? _tts;
  bool _starting = false;
  double _volume = 1;

  /// Bump when a sound recipe changes, so phones re-render their cache.
  static const _cacheVersion = 2;

  bool get ready => _sfx.isNotEmpty;

  void unlock() {
    if (_starting) return;
    _starting = true;
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      await AudioPlayer.global.setAudioContext(
        AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build(),
      );
    } catch (e) {
      debugPrint('Audio context: $e');
    }
    try {
      final dir = Directory('${(await getTemporaryDirectory()).path}/mopila_sfx_v$_cacheVersion');
      await dir.create(recursive: true);
      final path = dir.path;
      // Rendering is pure maths: keep it off the UI thread.
      await Isolate.run(() {
        for (final s in Sfx.values) {
          final f = File('$path/${s.name}.wav');
          if (!f.existsSync()) f.writeAsBytesSync(wav(render(s)));
        }
        for (final hz in _engineFreqs) {
          final f = File('$path/engine_$hz.wav');
          if (!f.existsSync()) f.writeAsBytesSync(wav(renderEngine(hz)));
        }
      });
      final ready = <Sfx, List<AudioPlayer>>{};
      for (final s in Sfx.values) {
        final players = <AudioPlayer>[];
        for (var i = 0; i < 2; i++) {
          final p = AudioPlayer();
          await p.setPlayerMode(PlayerMode.lowLatency);
          await p.setReleaseMode(ReleaseMode.stop);
          await p.setSource(DeviceFileSource('$path/${s.name}.wav'));
          players.add(p);
        }
        ready[s] = players;
      }
      _sfx.addAll(ready);
      for (final hz in _engineFreqs) {
        final p = AudioPlayer();
        await p.setReleaseMode(ReleaseMode.loop);
        await p.setVolume(0);
        await p.setSource(DeviceFileSource('$path/engine_$hz.wav'));
        _engine.add(p);
      }
    } catch (e) {
      debugPrint('Audio unavailable: $e');
    }
    try {
      _tts = FlutterTts();
      await _tts!.setSpeechRate(0.5);
      // Speech must not stop the engine and effects either.
      await _tts!.setSharedInstance(true);
    } catch (e) {
      debugPrint('Speech unavailable: $e');
    }
  }

  void setVolume(double v) => _volume = v;

  void play(Sfx s, double volume) {
    final players = _sfx[s];
    if (players == null) return;
    final i = _turn[s] = ((_turn[s] ?? 0) + 1) % players.length;
    final p = players[i];
    unawaited(() async {
      try {
        await p.stop();
        await p.setVolume((volume * _volume).clamp(0.0, 1.0));
        await p.resume();
      } catch (e) {
        debugPrint('Sound failed: $e');
      }
    }());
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
      unawaited(_engine[i].setVolume((w * level * 12 * _volume * _fade).clamp(0.0, 1.0)));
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

  /// Male voices of the Android / iOS engines, best first (Google's
  /// fr-fr-x-frb / frd and en-us-x-iom / iol are men; "-network" ones are
  /// the natural neural voices).
  static const _maleFr = ['fr-fr-x-frd-network', 'fr-fr-x-frb-network', 'fr-fr-x-frd', 'fr-fr-x-frb', 'thomas', 'nicolas', 'henri', 'male'];
  static const _maleEn = ['en-us-x-iom-network', 'en-us-x-iol-network', 'en-us-x-iom', 'en-us-x-iol', 'en-gb-x-rjs', 'daniel', 'aaron', 'male'];

  Future<void> _voice(FlutterTts tts, String lang) async {
    try {
      final all = ((await tts.getVoices) as List?) ?? const [];
      final names = lang.startsWith('fr') ? _maleFr : _maleEn;
      for (final want in names) {
        for (final v in all) {
          final m = (v as Map).cast<Object?, Object?>();
          final name = '${m['name']}'.toLowerCase();
          final locale = '${m['locale']}'.toLowerCase();
          if (!locale.startsWith(lang.substring(0, 2))) continue;
          if (name.contains(want) || (m['gender'] == 'male' && want == 'male')) {
            await tts.setVoice({'name': '${m['name']}', 'locale': '${m['locale']}'});
            await tts.setPitch(0.95);
            return;
          }
        }
      }
      // No male voice on this phone: lower the default one.
      await tts.setPitch(0.75);
    } catch (e) {
      debugPrint('Voice choice failed: $e');
    }
  }

  void speak(String text, {required bool french, required double volume}) {
    final tts = _tts;
    if (tts == null) return;
    unawaited(() async {
      try {
        final lang = french ? 'fr-FR' : 'en-US';
        if (_lang != lang) {
          _lang = lang;
          await tts.setLanguage(lang);
          await _voice(tts, lang);
        }
        await tts.setVolume(volume);
        await tts.speak(text);
      } catch (e) {
        debugPrint('Speech failed: $e');
      }
    }());
  }
}
