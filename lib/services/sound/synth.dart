import 'dart:math' as math;
import 'dart:typed_data';

/// Every sound effect of the game. They are synthesized in code (no audio
/// files to download), the same way on the web and on phones.
enum Sfx {
  tick, // indicator relay
  tock,
  horn,
  overLimit, // speed limit exceeded
  faultMinor,
  faultSerious,
  eliminated,
  crash,
  bump,
  info,
  success,
  pass,
  fail,
  click, // menu button tap
  select, // pick an item (city on the map, vehicle...)
  intro, // opening jingle: an engine revving, then a rising fanfare
  whoosh, // a page sliding in
}

const sampleRate = 22050;

enum _Wave { sine, triangle, square, saw }

class _Tone {
  const _Tone(this.at, this.dur, this.f0, {double? f1, this.wave = _Wave.sine, this.vol = 0.5, this.decay = false}) : f1 = f1 ?? f0;
  final double at, dur, f0, f1, vol;
  final _Wave wave;

  /// Exponential fade instead of a flat note (bells, thumps).
  final bool decay;
}

class _Noise {
  const _Noise(this.at, this.dur, {this.vol = 0.5, this.smooth = 0.5});
  final double at, dur, vol;

  /// 0 = white hiss, close to 1 = deep rumble.
  final double smooth;
}

List<Object> _recipe(Sfx s) => switch (s) {
  Sfx.tick => const [_Tone(0, 0.018, 1900, vol: 0.35, decay: true), _Noise(0, 0.01, vol: 0.25, smooth: 0.1)],
  Sfx.tock => const [_Tone(0, 0.018, 1300, vol: 0.3, decay: true), _Noise(0, 0.01, vol: 0.2, smooth: 0.1)],
  Sfx.horn => const [
    _Tone(0, 0.42, 415, wave: _Wave.square, vol: 0.18),
    _Tone(0, 0.42, 520, wave: _Wave.square, vol: 0.16),
    _Tone(0, 0.42, 830, wave: _Wave.triangle, vol: 0.08),
  ],
  Sfx.overLimit => const [
    _Tone(0, 0.09, 1046, wave: _Wave.triangle, vol: 0.45),
    _Tone(0.14, 0.09, 1046, wave: _Wave.triangle, vol: 0.45),
    _Tone(0.28, 0.16, 1318, wave: _Wave.triangle, vol: 0.45),
  ],
  Sfx.faultMinor => const [_Tone(0, 0.13, 740, wave: _Wave.triangle, vol: 0.45), _Tone(0.14, 0.2, 554, wave: _Wave.triangle, vol: 0.45)],
  Sfx.faultSerious => const [_Tone(0, 0.18, 233, wave: _Wave.square, vol: 0.22), _Tone(0.22, 0.3, 196, wave: _Wave.square, vol: 0.22)],
  Sfx.eliminated => const [_Tone(0, 0.9, 180, f1: 80, wave: _Wave.saw, vol: 0.28), _Tone(0, 0.9, 120, f1: 60, wave: _Wave.square, vol: 0.14)],
  Sfx.crash => const [_Noise(0, 0.7, vol: 0.9, smooth: 0.55), _Tone(0, 0.35, 90, f1: 38, vol: 0.8, decay: true), _Noise(0.05, 0.4, vol: 0.35, smooth: 0.05)],
  Sfx.bump => const [_Noise(0, 0.16, vol: 0.6, smooth: 0.6), _Tone(0, 0.14, 80, f1: 45, vol: 0.6, decay: true)],
  Sfx.info => const [_Tone(0, 0.35, 988, vol: 0.35, decay: true), _Tone(0, 0.35, 1976, vol: 0.08, decay: true)],
  Sfx.success => const [
    _Tone(0, 0.11, 523, wave: _Wave.triangle, vol: 0.4),
    _Tone(0.1, 0.11, 659, wave: _Wave.triangle, vol: 0.4),
    _Tone(0.2, 0.3, 784, wave: _Wave.triangle, vol: 0.4, decay: true),
  ],
  Sfx.pass => const [
    _Tone(0, 0.14, 523, wave: _Wave.triangle, vol: 0.4),
    _Tone(0.14, 0.14, 659, wave: _Wave.triangle, vol: 0.4),
    _Tone(0.28, 0.14, 784, wave: _Wave.triangle, vol: 0.4),
    _Tone(0.42, 0.6, 1046, wave: _Wave.triangle, vol: 0.45, decay: true),
    _Tone(0.42, 0.6, 784, wave: _Wave.sine, vol: 0.2, decay: true),
  ],
  Sfx.fail => const [
    _Tone(0, 0.22, 392, wave: _Wave.triangle, vol: 0.4),
    _Tone(0.22, 0.22, 330, wave: _Wave.triangle, vol: 0.4),
    _Tone(0.44, 0.55, 262, f1: 247, wave: _Wave.triangle, vol: 0.4, decay: true),
  ],
  Sfx.click => const [_Tone(0, 0.06, 880, f1: 1320, wave: _Wave.triangle, vol: 0.32, decay: true), _Tone(0, 0.05, 1760, vol: 0.08, decay: true)],
  Sfx.intro => const [
    _Tone(0, 0.55, 70, f1: 210, wave: _Wave.saw, vol: 0.22),
    _Tone(0, 0.55, 35, f1: 105, wave: _Wave.square, vol: 0.12),
    _Noise(0, 0.5, vol: 0.28, smooth: 0.6),
    _Tone(0.45, 0.1, 392, wave: _Wave.triangle, vol: 0.38),
    _Tone(0.55, 0.1, 523, wave: _Wave.triangle, vol: 0.38),
    _Tone(0.65, 0.1, 659, wave: _Wave.triangle, vol: 0.38),
    _Tone(0.75, 0.7, 784, wave: _Wave.triangle, vol: 0.42, decay: true),
    _Tone(0.75, 0.7, 1046, vol: 0.18, decay: true),
    _Tone(0.75, 0.7, 523, vol: 0.18, decay: true),
  ],
  Sfx.whoosh => const [_Noise(0, 0.2, vol: 0.5, smooth: 0.35), _Tone(0, 0.18, 260, f1: 760, vol: 0.14, decay: true)],
  Sfx.select => const [
    _Tone(0, 0.07, 660, wave: _Wave.triangle, vol: 0.32),
    _Tone(0.07, 0.16, 990, wave: _Wave.triangle, vol: 0.34, decay: true),
    _Tone(0.07, 0.16, 1980, vol: 0.06, decay: true),
  ],
};

double _osc(_Wave w, double phase) {
  final p = phase - phase.floorToDouble();
  return switch (w) {
    _Wave.sine => math.sin(2 * math.pi * p),
    _Wave.triangle => 4 * (p < 0.5 ? p : 1 - p) - 1,
    _Wave.square => p < 0.5 ? 1 : -1,
    _Wave.saw => 2 * p - 1,
  };
}

/// Renders [s] as mono samples in -1..1.
Float32List render(Sfx s) {
  final parts = _recipe(s);
  var len = 0.0;
  for (final p in parts) {
    final end = p is _Tone ? p.at + p.dur : (p as _Noise).at + p.dur;
    len = math.max(len, end);
  }
  final out = Float32List((len * sampleRate).ceil() + 64);
  final rng = math.Random(s.index + 7);
  for (final p in parts) {
    if (p is _Tone) {
      final start = (p.at * sampleRate).round();
      final n = (p.dur * sampleRate).round();
      var phase = 0.0;
      for (var i = 0; i < n; i++) {
        final t = i / n;
        final f = p.f0 + (p.f1 - p.f0) * t;
        phase += f / sampleRate;
        // Short attack/release so notes never click.
        final edge = math.min(1.0, math.min(i / 60, (n - i) / 120));
        final env = p.decay ? math.exp(-4.5 * t) * math.min(1.0, i / 30) : edge;
        out[start + i] += _osc(p.wave, phase) * p.vol * env;
      }
    } else if (p is _Noise) {
      final start = (p.at * sampleRate).round();
      final n = (p.dur * sampleRate).round();
      var y = 0.0;
      for (var i = 0; i < n; i++) {
        final t = i / n;
        y = y * p.smooth + (rng.nextDouble() * 2 - 1) * (1 - p.smooth);
        out[start + i] += y * p.vol * math.exp(-5 * t) * math.min(1.0, i / 20) * (p.smooth > 0.3 ? 2.2 : 1);
      }
    }
  }
  // Louder on phones: bring every effect up to the same strong peak.
  var peak = 0.0;
  for (final v in out) {
    peak = math.max(peak, v.abs());
  }
  final gain = peak > 0 ? 0.92 / peak : 1.0;
  for (var i = 0; i < out.length; i++) {
    out[i] = (out[i] * gain).clamp(-1.0, 1.0);
  }
  return out;
}

/// One second of engine hum at [freq] Hz (an integer, so the loop is seamless).
Float32List renderEngine(int freq) {
  final out = Float32List(sampleRate);
  for (var i = 0; i < sampleRate; i++) {
    final p = freq * i / sampleRate;
    final v = _osc(_Wave.triangle, p) * 0.3 + _osc(_Wave.sine, p / 2) * 0.3 + _osc(_Wave.sine, p * 2) * 0.05;
    out[i] = v * 0.8;
  }
  // Soften the saw edges (one-pole low-pass, applied twice around the loop).
  var y = out[sampleRate - 1];
  for (var pass = 0; pass < 2; pass++) {
    for (var i = 0; i < sampleRate; i++) {
      y = y * 0.55 + out[i] * 0.45;
      out[i] = y;
    }
  }
  return out;
}

/// 16-bit PCM WAV file holding [samples].
Uint8List wav(Float32List samples) {
  final n = samples.length;
  final b = ByteData(44 + n * 2);
  void str(int o, String s) {
    for (var i = 0; i < s.length; i++) {
      b.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  b.setUint32(4, 36 + n * 2, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, sampleRate, Endian.little);
  b.setUint32(28, sampleRate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  str(36, 'data');
  b.setUint32(40, n * 2, Endian.little);
  for (var i = 0; i < n; i++) {
    b.setInt16(44 + i * 2, (samples[i] * 32000).round(), Endian.little);
  }
  return b.buffer.asUint8List();
}

/// Engine pitch for a speed: an automatic gearbox climbing through 5 gears.
/// Returns a frequency in Hz.
double engineFreq(double kmh, bool gas) {
  const gears = [0.0, 18, 36, 56, 80, 200];
  var g = 0;
  while (g < gears.length - 2 && kmh > gears[g + 1]) {
    g++;
  }
  final frac = ((kmh - gears[g]) / (gears[g + 1] - gears[g])).clamp(0.0, 1.0);
  final rpm = (g == 0 ? 0.1 : 0.3) + frac * 0.6 + (gas ? 0.08 : 0);
  return 34 + rpm * 80;
}
