import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'synth.dart';

/// Phone audio through SoLoud, a game audio engine: every effect is
/// synthesized once (in a background isolate) and kept in memory, then a
/// tap plays it with a single native call, without the delay of a media
/// player; any number of effects mix together and with the engine, which is
/// three looping hums cross-faded by speed. Speech uses the phone's
/// text-to-speech, with a voice installed on the phone (the "network"
/// voices wait for a server before speaking).
class SoundBackend {
  final SoLoud _so = SoLoud.instance;
  final Map<Sfx, AudioSource> _sfx = {};
  final List<SoundHandle> _engine = [];
  static const _engineFreqs = [40, 70, 110];
  bool _engineOn = false;
  double _fade = 0;
  FlutterTts? _tts;
  bool _starting = false;
  double _volume = 1;

  /// Effects asked for while the engine was still starting (the opening
  /// jingle, a first tap): played as soon as it is ready, if still fresh.
  final List<(Sfx, double, int)> _pending = [];

  bool _ready = false;
  bool get ready => _ready;

  /// Sounds may be asked for before [ready]: they wait a moment.
  bool get accepts => _starting;

  void unlock() {
    if (_starting) return;
    _starting = true;
    unawaited(_init());
  }

  /// True once the engine runs, false if it could not start.
  final Completer<bool> _up = Completer<bool>();

  Future<void> _init() async {
    // Speech in parallel: the voice engine takes a while to bind.
    unawaited(_initSpeech());
    try {
      // Small mixing buffer: a sound starts within a few milliseconds.
      // Stereo for the music of the audio pack.
      await _so.init(bufferSize: 512, channels: Channels.stereo, sampleRate: sampleRate);
      _up.complete(true);
      // Rendering is pure maths: keep it off the UI thread.
      final rendered = await Isolate.run(
        () => {for (final s in Sfx.values) s.name: wav(render(s)), for (final hz in _engineFreqs) 'engine_$hz': wav(renderEngine(hz))},
      );
      // Menu sounds first, so the first taps already sound.
      final order = [Sfx.click, Sfx.select, Sfx.intro, Sfx.whoosh, ...Sfx.values];
      for (final s in order) {
        if (_sfx.containsKey(s)) continue;
        _sfx[s] = await _so.loadMem('${s.name}.wav', rendered[s.name]!);
      }
      _ready = true;
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final (s, v, at) in _pending) {
        if (now - at < 2500) play(s, v);
      }
      _pending.clear();
      for (final hz in _engineFreqs) {
        final src = await _so.loadMem('engine_$hz.wav', rendered['engine_$hz']!);
        _engine.add(_so.play(src, volume: 0, looping: true, paused: true));
      }
    } catch (e) {
      debugPrint('Audio unavailable: $e');
      if (!_up.isCompleted) _up.complete(false);
    }
  }

  // ------------------------------------------------------ the audio pack

  final Map<String, Future<AudioSource?>> _files = {};

  /// An asset of the pack, loaded once. The music streams from the file
  /// rather than being decoded whole into memory.
  Future<AudioSource?> _file(String asset, {bool stream = false}) => _files[asset] ??= () async {
    if (!await _up.future) return null;
    try {
      return await _so.loadAsset(asset, mode: stream ? LoadMode.disk : LoadMode.memory);
    } catch (e) {
      debugPrint('Audio $asset not loaded: $e');
      return null;
    }
  }();

  void preload(List<String> assets) => unawaited(() async {
    for (final a in assets) {
      await _file(a);
    }
  }());

  /// A recorded effect, over whatever plays (never interrupts the music).
  void playClip(String asset, double volume) {
    final asked = DateTime.now();
    unawaited(() async {
      final src = await _file(asset);
      // Still loading after a second and a half: too late to make sense.
      if (src == null || DateTime.now().difference(asked).inMilliseconds > 1500) return;
      try {
        _so.play(src, volume: (volume * _volume).clamp(0.0, 1.0));
      } catch (e) {
        debugPrint('Sound failed: $e');
      }
    }());
  }

  final Map<String, SoundHandle> _loops = {};
  final Set<String> _wantLoop = {};

  /// An effect repeated until [stopLoop] (the police pursuit).
  void startLoop(String asset, double volume) {
    if (!_wantLoop.add(asset)) return;
    unawaited(() async {
      final src = await _file(asset);
      if (src == null || !_wantLoop.contains(asset)) return;
      try {
        _loops[asset] = _so.play(src, volume: (volume * _volume).clamp(0.0, 1.0), looping: true);
      } catch (e) {
        debugPrint('Sound failed: $e');
      }
    }());
  }

  void stopLoop(String asset) {
    _wantLoop.remove(asset);
    final h = _loops.remove(asset);
    if (h == null) return;
    try {
      unawaited(_so.stop(h, fadeOut: const Duration(milliseconds: 120)));
    } catch (_) {}
  }

  static const _crossfade = Duration(milliseconds: 800);
  SoundHandle? _music;
  double _musicLevel = 0;
  int _musicGen = 0;

  /// Background music: the previous one fades out while this one fades in.
  /// [onEnd] runs when a track that does not loop has played to the end.
  void playMusic(String asset, double level, {required bool loop, void Function()? onEnd}) {
    final gen = ++_musicGen;
    _fadeOutMusic();
    unawaited(() async {
      final src = await _file(asset, stream: true);
      if (src == null || gen != _musicGen) return;
      try {
        final h = _so.play(src, volume: 0, looping: loop);
        _so.fadeVolume(h, (level * _volume).clamp(0.0, 1.0), _crossfade);
        _music = h;
        _musicLevel = level;
        if (!loop) {
          late final StreamSubscription<StreamSoundEvent> sub;
          sub = src.soundEvents.listen((e) {
            if (e.handle != h || e.event != SoundEventType.handleIsNoMoreValid) return;
            unawaited(sub.cancel());
            if (gen != _musicGen) return;
            _music = null;
            onEnd?.call();
          });
        }
      } catch (e) {
        debugPrint('Music failed: $e');
      }
    }());
  }

  void stopMusic() {
    _musicGen++;
    _fadeOutMusic();
  }

  void _fadeOutMusic() {
    final h = _music;
    _music = null;
    if (h == null) return;
    try {
      unawaited(_so.stop(h, fadeOut: _crossfade));
    } catch (_) {}
  }

  Future<void> _initSpeech() async {
    try {
      final tts = FlutterTts();
      await tts.setSharedInstance(true);
      await tts.setSpeechRate(0.52);
      // A new sentence replaces the one being said: advice comes on time.
      await tts.setQueueMode(0);
      await tts.awaitSpeakCompletion(false);
      // Bind the voice now rather than on the first sentence.
      await _language(tts, 'fr-FR');
      _tts = tts;
    } catch (e) {
      debugPrint('Speech unavailable: $e');
    }
  }

  /// The player's overall volume (the music follows it at once).
  void setVolume(double v) {
    if (v == _volume) return;
    _volume = v;
    final h = _music;
    if (h == null) return;
    try {
      _so.setVolume(h, (_musicLevel * v).clamp(0.0, 1.0));
    } catch (_) {}
  }

  void play(Sfx s, double volume) {
    final src = _sfx[s];
    if (src == null) {
      if (_starting && !_ready && _pending.length < 4) {
        _pending.add((s, volume, DateTime.now().millisecondsSinceEpoch));
      }
      return;
    }
    try {
      _so.play(src, volume: (volume * _volume).clamp(0.0, 1.0));
    } catch (e) {
      debugPrint('Sound failed: $e');
    }
  }

  void engine({required double freq, required double level}) {
    if (_engine.length != _engineFreqs.length) return;
    // Fade in over about a second after a (re)start.
    _fade = (_fade + 0.02).clamp(0.0, 1.0);
    try {
      if (!_engineOn) {
        _engineOn = true;
        _fade = 0;
        for (final h in _engine) {
          _so.setPause(h, false);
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
        _so.setVolume(_engine[i], (w * level * 12 * _volume * _fade).clamp(0.0, 1.0));
      }
    } catch (e) {
      debugPrint('Engine sound failed: $e');
    }
  }

  void stopEngine() {
    if (!_engineOn) return;
    _engineOn = false;
    try {
      for (final h in _engine) {
        _so.setPause(h, true);
      }
    } catch (_) {}
  }

  String? _lang;

  /// Male voices installed on Android / iOS phones, best first (Google's
  /// fr-fr-x-frb / frd and en-us-x-iom / iol are men). The "-network"
  /// variants are skipped: they wait for a server before each sentence.
  static const _maleFr = ['fr-fr-x-frd-local', 'fr-fr-x-frb-local', 'fr-fr-x-frd', 'fr-fr-x-frb', 'thomas', 'nicolas', 'henri', 'male'];
  static const _maleEn = ['en-us-x-iom-local', 'en-us-x-iol-local', 'en-us-x-iom', 'en-us-x-iol', 'en-gb-x-rjs', 'daniel', 'aaron', 'male'];

  Future<void> _language(FlutterTts tts, String lang) async {
    if (_lang == lang) return;
    _lang = lang;
    await tts.setLanguage(lang);
    try {
      final all = ((await tts.getVoices) as List?) ?? const [];
      final names = lang.startsWith('fr') ? _maleFr : _maleEn;
      for (final want in names) {
        for (final v in all) {
          final m = (v as Map).cast<Object?, Object?>();
          final name = '${m['name']}'.toLowerCase();
          final locale = '${m['locale']}'.toLowerCase();
          if (!locale.startsWith(lang.substring(0, 2))) continue;
          if (name.contains('network')) continue;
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

  double _spokenVolume = -1;

  void speak(String text, {required bool french, required double volume}) {
    final tts = _tts;
    if (tts == null) return;
    unawaited(() async {
      try {
        final lang = french ? 'fr-FR' : 'en-US';
        if (_lang != lang) await _language(tts, lang);
        if (volume != _spokenVolume) {
          _spokenVolume = volume;
          await tts.setVolume(volume);
        }
        await tts.speak(text);
      } catch (e) {
        debugPrint('Speech failed: $e');
      }
    }());
  }
}
