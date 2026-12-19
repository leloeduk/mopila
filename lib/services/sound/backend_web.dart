import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:web/web.dart' as web;

import 'synth.dart';

/// Browser audio: synthesized buffers played through Web Audio, a live
/// oscillator engine whose pitch follows the car, and the browser voice.
class SoundBackend {
  web.AudioContext? _ctx;
  web.GainNode? _master;
  final Map<Sfx, web.AudioBuffer> _buffers = {};

  web.OscillatorNode? _osc, _sub;
  web.GainNode? _engineGain;
  web.BiquadFilterNode? _filter;

  bool get ready => _ctx != null;
  bool get accepts => ready;

  /// The hum fades in slowly when the engine (re)starts.
  bool _engineIdle = true;

  /// Must run inside a tap (browsers keep audio locked until then).
  void unlock() {
    try {
      final ctx = _ctx ??= web.AudioContext();
      if (ctx.state != 'running') {
        ctx.resume().toDart.then((_) {
          // Music asked for before the first tap starts now.
          final m = _pendingMusic;
          _pendingMusic = null;
          m?.call();
        }, onError: (Object _) {});
      }
      _master ??= ctx.createGain()..connect(ctx.destination);
      // iOS also unlocks speech on the first utterance made inside a tap.
      if (!_spoke) {
        _spoke = true;
        final u = web.SpeechSynthesisUtterance('')..volume = 0;
        web.window.speechSynthesis.speak(u);
      }
    } catch (e) {
      debugPrint('Audio unavailable: $e');
    }
  }

  bool _spoke = false;

  // ------------------------------------------------------ the audio pack

  /// For decoding before the first tap: a context that is not running can
  /// still decode, it only cannot be heard.
  web.AudioContext _context() {
    final ctx = _ctx ??= web.AudioContext();
    _master ??= ctx.createGain()..connect(ctx.destination);
    return ctx;
  }

  final Map<String, Future<web.AudioBuffer?>> _files = {};

  Future<web.AudioBuffer?> _file(String asset) => _files[asset] ??= () async {
    try {
      final data = await rootBundle.load(asset);
      final bytes = Uint8List.fromList(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      return await _context().decodeAudioData(bytes.buffer.toJS).toDart;
    } catch (e) {
      debugPrint('Audio $asset not loaded: $e');
      return null;
    }
  }();

  void preload(List<String> assets) {
    for (final a in assets) {
      _file(a);
    }
  }

  web.AudioBufferSourceNode? _start(web.AudioBuffer buf, double volume, {bool loop = false}) {
    final ctx = _ctx, m = _master;
    if (ctx == null || m == null || ctx.state != 'running') return null;
    final g = ctx.createGain()..connect(m);
    g.gain.value = volume;
    return ctx.createBufferSource()
      ..buffer = buf
      ..loop = loop
      ..connect(g)
      ..start();
  }

  /// A recorded effect, over whatever plays (never interrupts the music).
  void playClip(String asset, double volume) {
    final asked = DateTime.now();
    _file(asset).then((buf) {
      if (buf == null || DateTime.now().difference(asked).inMilliseconds > 1500) return;
      try {
        _start(buf, volume);
      } catch (e) {
        debugPrint('Sound failed: $e');
      }
    });
  }

  final Map<String, web.AudioBufferSourceNode> _loops = {};
  final Set<String> _wantLoop = {};

  /// An effect repeated until [stopLoop] (the police pursuit).
  void startLoop(String asset, double volume) {
    if (!_wantLoop.add(asset)) return;
    _file(asset).then((buf) {
      if (buf == null || !_wantLoop.contains(asset)) return;
      final n = _start(buf, volume, loop: true);
      if (n != null) _loops[asset] = n;
    });
  }

  void stopLoop(String asset) {
    _wantLoop.remove(asset);
    try {
      _loops.remove(asset)?.stop();
    } catch (_) {}
  }

  /// Seconds of the 800 ms cross-fade, as a time constant (~ 4 of them).
  static const _fadeTau = 0.2;
  web.HTMLAudioElement? _musicEl;
  web.GainNode? _musicGain;
  int _musicGen = 0;
  void Function()? _pendingMusic;

  /// Background music, streamed (not decoded whole: a 2-minute song would
  /// take 40 MB): the previous one fades out while this one fades in.
  void playMusic(String asset, double level, {required bool loop, void Function()? onEnd}) {
    final gen = ++_musicGen;
    _fadeOutMusic();
    void go() {
      if (gen != _musicGen) return;
      final ctx = _ctx, m = _master;
      if (ctx == null || m == null) return;
      try {
        final el = web.HTMLAudioElement()
          ..src = ui_web.assetManager.getAssetUrl(asset)
          ..loop = loop
          ..preload = 'auto';
        final g = ctx.createGain()..connect(m);
        g.gain.value = 0;
        ctx.createMediaElementSource(el).connect(g);
        g.gain.setTargetAtTime(level, ctx.currentTime, _fadeTau);
        if (!loop) {
          el.addEventListener(
            'ended',
            ((web.Event _) {
              if (gen != _musicGen) return;
              _musicEl = null;
              _musicGain = null;
              onEnd?.call();
            }).toJS,
          );
        }
        el.play().toDart.then((_) {}, onError: (Object _) {});
        _musicEl = el;
        _musicGain = g;
      } catch (e) {
        debugPrint('Music failed: $e');
      }
    }

    final ctx = _ctx;
    if (ctx != null && ctx.state == 'running') {
      go();
    } else {
      // Locked until the first tap (see [unlock]).
      _pendingMusic = go;
    }
  }

  void stopMusic() {
    _musicGen++;
    _pendingMusic = null;
    _fadeOutMusic();
  }

  void _fadeOutMusic() {
    final el = _musicEl, g = _musicGain, ctx = _ctx;
    _musicEl = null;
    _musicGain = null;
    if (el == null || g == null || ctx == null) return;
    g.gain.setTargetAtTime(0, ctx.currentTime, _fadeTau);
    Timer(const Duration(milliseconds: 900), () {
      el.pause();
      g.disconnect();
    });
  }

  void setVolume(double v) {
    final ctx = _ctx, m = _master;
    if (ctx == null || m == null) return;
    m.gain.setTargetAtTime(v, ctx.currentTime, 0.05);
  }

  void play(Sfx s, double volume) {
    final ctx = _ctx, m = _master;
    if (ctx == null || m == null) return;
    try {
      final buf = _buffers[s] ??= () {
        final data = render(s);
        final b = ctx.createBuffer(1, data.length, sampleRate);
        b.copyToChannel(data.toJS, 0);
        return b;
      }();
      final g = ctx.createGain()..connect(m);
      g.gain.value = volume;
      ctx.createBufferSource()
        ..buffer = buf
        ..connect(g)
        ..start();
    } catch (e) {
      debugPrint('Sound failed: $e');
    }
  }

  void engine({required double freq, required double level}) {
    final ctx = _ctx, m = _master;
    if (ctx == null || m == null) return;
    if (_osc == null) {
      _filter = ctx.createBiquadFilter()
        ..type = 'lowpass'
        ..connect(_engineGain = ctx.createGain()..connect(m));
      _engineGain!.gain.value = 0;
      _filter!.frequency.value = 600;
      _osc = ctx.createOscillator()
        ..type = 'triangle'
        ..connect(_filter!);
      _sub = ctx.createOscillator()
        ..type = 'sine'
        ..connect(_filter!);
      _osc!.start();
      _sub!.start();
    }
    final t = ctx.currentTime;
    _osc!.frequency.setTargetAtTime(freq, t, 0.08);
    _sub!.frequency.setTargetAtTime(freq / 2, t, 0.08);
    _filter!.frequency.setTargetAtTime(180 + freq * 3, t, 0.1);
    _engineGain!.gain.setTargetAtTime(level, t, _engineIdle ? 0.8 : 0.2);
    _engineIdle = false;
  }

  void stopEngine() {
    final ctx = _ctx;
    if (ctx == null || _osc == null) return;
    _engineGain!.gain.setTargetAtTime(0, ctx.currentTime, 0.1);
    _engineIdle = true;
  }

  /// Male voices, best first: natural (neural / "online") voices of
  /// Edge, Chrome and Safari, then the classic ones. The assistant is a man
  /// with a calm, natural voice.
  static const _maleFr = [
    'henri',
    'remy',
    'rémy',
    'antoine',
    'jerome',
    'jérôme',
    'paul',
    'thomas',
    'nicolas',
    'claude',
    'guillaume',
    'daniel',
    'male',
    'homme',
  ];
  static const _maleEn = ['guy', 'ryan', 'christopher', 'eric', 'andrew', 'brian', 'david', 'mark', 'daniel', 'george', 'male'];
  static const _female = [
    'female',
    'femme',
    'denise',
    'eloise',
    'vivienne',
    'amelie',
    'amélie',
    'julie',
    'hortense',
    'aria',
    'jenny',
    'zira',
    'samantha',
    'google français',
    'audrey',
    'marie',
    'virginie',
  ];

  web.SpeechSynthesisVoice? _pick(List<web.SpeechSynthesisVoice> voices, bool french) {
    final want = french ? 'fr' : 'en';
    final names = french ? _maleFr : _maleEn;
    web.SpeechSynthesisVoice? best;
    var bestScore = -1;
    for (final v in voices) {
      if (!v.lang.toLowerCase().startsWith(want)) continue;
      final n = v.name.toLowerCase();
      var score = 0;
      if (_female.any(n.contains)) score -= 50;
      final i = names.indexWhere(n.contains);
      if (i >= 0) score += 40 - i;
      if (n.contains('natural') || n.contains('online') || n.contains('neural') || n.contains('premium') || n.contains('enhanced')) score += 30;
      if (french && v.lang.toLowerCase() == 'fr-fr') score += 2;
      if (score > bestScore) {
        bestScore = score;
        best = v;
      }
    }
    return best;
  }

  void speak(String text, {required bool french, required double volume}) {
    try {
      final synth = web.window.speechSynthesis;
      synth.cancel();
      final voice = _pick(synth.getVoices().toDart, french);
      final male = voice != null && !_female.any(voice.name.toLowerCase().contains);
      final u = web.SpeechSynthesisUtterance(text)
        ..lang = french ? 'fr-FR' : 'en-US'
        ..rate = 1.0
        // A female voice only (no male one installed): pitch it down a bit.
        ..pitch = male ? 0.95 : 0.7
        ..volume = volume;
      if (voice != null) u.voice = voice;
      synth.speak(u);
    } catch (e) {
      debugPrint('Speech failed: $e');
    }
  }
}
