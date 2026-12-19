import 'dart:async';

import '../../app_state.dart';
import 'backend.dart';
import 'pack.dart';
import 'synth.dart';

export 'pack.dart' show SoundClip, MusicTrack;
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
    if (!_preloaded) {
      _preloaded = true;
      _out.preload([for (final c in SoundClip.preload) c.asset]);
    }
  }

  bool _preloaded = false;

  /// Advances the clock used to space repeated sounds.
  void tick(double dt) => _clock += dt;

  /// The recorded sound of the audio pack that stands for a synthesized
  /// one (the others keep their synthesized sound).
  static SoundClip? _recorded(Sfx s) => switch (s) {
    Sfx.click => SoundClip.buttonClick,
    Sfx.crash => SoundClip.collision,
    Sfx.overLimit => SoundClip.speedWarning,
    Sfx.info => SoundClip.trafficSign,
    Sfx.success => SoundClip.checkpoint,
    Sfx.pass => SoundClip.missionComplete,
    _ => null,
  };

  /// Plays a road event, at most once every [gap] seconds.
  void play(Sfx s, {double volume = 1, double gap = 0.15}) {
    if (!_s.on || !_s.effects || !_out.ready) return;
    if (_clock - (_last[s] ?? -99) < gap) return;
    _last[s] = _clock;
    _out.setVolume(_s.volume);
    final r = _recorded(s);
    if (r != null) {
      clip(r, gain: volume);
    } else {
      _out.play(s, volume);
    }
  }

  // ------------------------------------------------------ the audio pack

  final Map<SoundClip, int> _clipAt = {};

  /// A recorded effect at the manifest's volume (times [gain]), over the
  /// music. The same warning is not repeated within 500 ms (except the
  /// countdown).
  void clip(SoundClip c, {double gain = 1}) {
    if (!_s.on || !_s.effects) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (c != SoundClip.countdown && now - (_clipAt[c] ?? 0) < 500) return;
    _clipAt[c] = now;
    _out.setVolume(_s.volume);
    _out.playClip(c.asset, c.volume * gain);
  }

  /// "Action impossible": a locked mission, a refused choice.
  void refuse() => clip(SoundClip.refusal);

  bool _countdown = false;

  /// The recorded countdown (30 → 0 over 31 s), started when 30 seconds
  /// are left on a timed drive and cut if the drive ends or pauses first.
  void countdown(bool on) {
    if (on == _countdown) return;
    _countdown = on;
    if (on && _s.on && _s.effects) {
      _out.startLoop(SoundClip.countdown.asset, SoundClip.countdown.volume);
    } else {
      _out.stopLoop(SoundClip.countdown.asset);
    }
  }

  bool _pursuit = false;

  /// The pursuit siren loops between the start and the end of a chase.
  void pursuit(bool on) {
    if (on == _pursuit) return;
    _pursuit = on;
    if (on && _s.on && _s.effects) {
      _out.startLoop(SoundClip.policePursuit.asset, SoundClip.policePursuit.volume);
    } else {
      _out.stopLoop(SoundClip.policePursuit.asset);
    }
  }

  /// The looping music of the screen on view (what follows a song that
  /// plays once).
  MusicTrack? _screen;
  MusicTrack? _playing;
  bool _themePlayed = false;

  /// Background music: one track at a time, cross-faded over 800 ms. A
  /// song that plays once (the Mopila song, victory) finishes before the
  /// menus' music comes back; a drive starts its own music at once.
  void music(MusicTrack t) {
    if (t != MusicTrack.driving) _inDrive = false;
    if (t.loop) _screen = t;
    if (_playing == t) return;
    final p = _playing;
    if (t.loop && t != MusicTrack.driving && p != null && !p.loop) return;
    _startMusic(t);
  }

  /// The Mopila song, once per launch (after signing in, on the home page).
  void theme({bool once = true}) {
    if (once && _themePlayed) return;
    _themePlayed = true;
    _startMusic(MusicTrack.mopila);
  }

  bool _inDrive = false;

  /// A drive starts: its music at once (the Mopila song for the special
  /// drives, then the driving music).
  void drive({bool theme = false}) {
    _inDrive = true;
    _screen = MusicTrack.driving;
    if (theme) {
      _themePlayed = true;
      _startMusic(MusicTrack.mopila);
    } else if (_playing != MusicTrack.driving) {
      _startMusic(MusicTrack.driving);
    }
  }

  /// A mission passed: the driving music stops, the completion jingle, then
  /// the victory music once.
  void victory() {
    _screen = null;
    stopMusic();
    clip(SoundClip.missionComplete);
    Timer(const Duration(milliseconds: 1400), () {
      if (_playing == null && _screen == null) _startMusic(MusicTrack.victory);
    });
  }

  /// Leaving the drive for a page without music of its own: silence rather
  /// than the driving music.
  void leaveDrive() {
    if (!_inDrive) return;
    _inDrive = false;
    if (_screen == MusicTrack.driving || _screen == null) {
      _screen = null;
      if (_playing == MusicTrack.driving || _playing == MusicTrack.mopila) stopMusic();
    }
  }

  void _startMusic(MusicTrack t) {
    if (!_s.on || !_s.music || _radio) {
      stopMusic();
      return;
    }
    _playing = t;
    _out.setVolume(_s.volume);
    _out.playMusic(
      t.asset,
      t.volume,
      loop: t.loop,
      onEnd: () {
        if (_playing != t) return;
        _playing = null;
        final s = _screen;
        if (s != null) _startMusic(s);
      },
    );
  }

  void stopMusic() {
    _playing = null;
    _out.stopMusic();
  }

  /// The player's own songs (the car radio) play instead of the game's.
  bool _radio = false;
  set radio(bool on) {
    if (on == _radio) return;
    _radio = on;
    on ? stopMusic() : refreshMusic();
  }

  /// After a settings change: the screen's music stops or comes back.
  void refreshMusic() {
    if (!_s.on || !_s.music || _radio) {
      stopMusic();
    } else if (_playing == null && _screen != null) {
      _startMusic(_screen!);
    } else {
      _out.setVolume(_s.volume);
    }
  }

  /// Menu sound ([Sfx.click] on buttons, [Sfx.select] on a choice). Runs
  /// from a tap, so it also unlocks audio; uses the wall clock because the
  /// game clock only advances while driving.
  void ui([Sfx s = Sfx.click, double volume = 0.75]) {
    unlock();
    if (!_s.on || !_s.effects || !_out.accepts) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastUi < 60) return;
    _lastUi = now;
    _out.setVolume(_s.volume);
    if (s == Sfx.click) {
      _out.playClip(SoundClip.buttonClick.asset, SoundClip.buttonClick.volume * volume / 0.75);
    } else {
      _out.play(s, volume);
    }
  }

  /// The opening jingle, once per launch (on phones; a browser keeps audio
  /// locked until the first tap).
  void intro() {
    if (_introDone) return;
    _introDone = true;
    ui(Sfx.intro, 0.9);
  }

  bool _introDone = false;

  /// A page sliding in or out.
  void whoosh() => ui(Sfx.whoosh, 0.35);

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
    _out.speak(
      app.tr('Attention : vitesse limitée à 50 kilomètres heure.', 'Caution: speed limit 50 kilometres per hour.'),
      french: app.lang == Lang.fr,
      volume: _s.volume,
    );
  }
}
