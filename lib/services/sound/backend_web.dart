import 'dart:js_interop';

import 'package:flutter/foundation.dart';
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

  /// The hum fades in slowly when the engine (re)starts.
  bool _engineIdle = true;

  /// Must run inside a tap (browsers keep audio locked until then).
  void unlock() {
    try {
      final ctx = _ctx ??= web.AudioContext();
      if (ctx.state != 'running') ctx.resume();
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

  void speak(String text, {required bool french, required double volume}) {
    try {
      final synth = web.window.speechSynthesis;
      synth.cancel();
      final u = web.SpeechSynthesisUtterance(text)
        ..lang = french ? 'fr-FR' : 'en-US'
        ..rate = 1.08
        ..volume = volume;
      final voices = synth.getVoices().toDart;
      final want = french ? 'fr' : 'en';
      for (final v in voices) {
        if (v.lang.toLowerCase().startsWith(want)) {
          u.voice = v;
          break;
        }
      }
      synth.speak(u);
    } catch (e) {
      debugPrint('Speech failed: $e');
    }
  }
}
