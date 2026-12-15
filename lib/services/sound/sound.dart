import '../../app_state.dart';
import 'backend.dart';
import 'synth.dart';

export 'synth.dart' show Sfx;

/// Game audio: engine, road events and the voice, each one switchable in the
/// sound settings (see [AppState.sound]).
class Sound {
  Sound._();
  static final Sound instance = Sound._();

  final _out = SoundBackend();
  final Map<Sfx, double> _last = {};
  double _clock = 0;
  String _lastSpoken = '';
  double _spokenAt = -99;

  SoundSettings get _s => AppState.instance.sound;

  /// Call from a tap: browsers keep audio locked until the first one.
  void unlock() {
    _out.unlock();
    _out.setVolume(_s.volume);
  }

  /// Advances the clock used to space repeated sounds.
  void tick(double dt) => _clock += dt;

  /// Plays a road event, at most once every [gap] seconds.
  void play(Sfx s, {double volume = 1, double gap = 0.15}) {
    if (!_s.on || !_s.effects || !_out.ready) return;
    if (_clock - (_last[s] ?? -99) < gap) return;
    _last[s] = _clock;
    _out.setVolume(_s.volume);
    _out.play(s, volume);
  }

  /// Menu sound ([Sfx.click] on buttons, [Sfx.select] on a choice). Runs
  /// from a tap, so it also unlocks audio; uses the wall clock because the
  /// game clock only advances while driving.
  void ui([Sfx s = Sfx.click]) {
    unlock();
    if (!_s.on || !_s.effects || !_out.ready) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastUi < 60) return;
    _lastUi = now;
    _out.setVolume(_s.volume);
    _out.play(s, 0.7);
  }

  int _lastUi = 0;

  /// Engine hum for the car going [kmh] with the pedal [gas] pressed.
  void engine(double kmh, {required bool gas}) {
    if (!_s.on || !_s.engine || !_out.ready) {
      _out.stopEngine();
      return;
    }
    // Soft hum: quiet at idle, a little louder when accelerating.
    final level = 0.018 + (gas ? 0.014 : 0) + (kmh / 120).clamp(0.0, 0.014);
    _out.engine(freq: engineFreq(kmh, gas), level: level);
  }

  void stopEngine() => _out.stopEngine();

  /// Speaks [text] (voice option, or the GPS option for directions). The
  /// same sentence is not repeated within 4 seconds.
  void speak(String text, {bool gps = false}) {
    if (!_s.on || !(gps ? _s.gps : _s.voice) || text.trim().isEmpty) return;
    if (text == _lastSpoken && _clock - _spokenAt < 4) return;
    _lastSpoken = text;
    _spokenAt = _clock;
    final app = AppState.instance;
    _out.speak(text, french: app.lang == Lang.fr, volume: _s.volume);
  }

  /// Short preview used by the settings sheet.
  void preview(Sfx s) {
    unlock();
    _out.setVolume(_s.volume);
    if (_out.ready) _out.play(s, 1);
  }

  void previewVoice() {
    unlock();
    final app = AppState.instance;
    _out.speak(app.tr('Attention : vitesse limitée à 50 kilomètres heure.', 'Caution: speed limit 50 kilometres per hour.'),
        french: app.lang == Lang.fr, volume: _s.volume);
  }
}
