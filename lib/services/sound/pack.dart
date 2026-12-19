/// The Mopila audio pack (assets/audio, described by
/// assets/audio/audio_manifest_mopila.json): recorded effects and the
/// background music, with the volumes the manifest recommends.
library;

const _root = 'assets/audio/';

/// Short recorded effects (category SFX), preloaded so a tap or an alert
/// sounds at once.
enum SoundClip {
  buttonClick('ui/button_click.wav', 0.80),
  countdown('ui/countdown.wav', 0.90),
  levelUp('ui/level_up.wav', 0.90),
  missionComplete('ui/mission_complete.wav', 1.00),
  correctAnswer('ui/correct_answer.wav', 0.95),
  wrongAnswer('ui/wrong_answer.wav', 0.85),
  refusal('ui/refusal.wav', 0.80),
  engineStart('driving/engine_start.wav', 0.75),
  checkpoint('driving/checkpoint.wav', 0.90),
  collision('driving/collision.wav', 0.90),
  trafficRed('road_safety/traffic_red.wav', 0.90),
  trafficGreen('road_safety/traffic_green.wav', 0.85),
  speedWarning('road_safety/speed_warning.wav', 0.85),
  seatbeltAlert('road_safety/seatbelt_alert.wav', 0.85),
  pedestrianWarning('road_safety/pedestrian_warning.wav', 0.90),
  trafficSign('road_safety/traffic_sign.wav', 0.80),
  policeSiren('road_safety/police_siren.wav', 0.65),
  policePursuit('road_safety/police_pursuit.wav', 0.70),
  rewardPoints('road_safety/reward_points.wav', 0.90);

  const SoundClip(this.file, this.volume);
  final String file;
  final double volume;
  String get asset => '$_root$file';

  /// Loaded at start-up: everything but the 31-second countdown and the
  /// pursuit loop, loaded on first use.
  static const preload = [
    buttonClick,
    refusal,
    correctAnswer,
    wrongAnswer,
    levelUp,
    rewardPoints,
    missionComplete,
    engineStart,
    checkpoint,
    collision,
    trafficRed,
    trafficGreen,
    speedWarning,
    seatbeltAlert,
    pedestrianWarning,
    trafficSign,
    policeSiren,
  ];
}

/// Background music (category Music): only one at a time, cross-faded.
enum MusicTrack {
  mainMenu('music/main_menu.mp3', 0.55, true),
  navigation('music/navigation.mp3', 0.45, true),
  missionSelection('music/mission_selection.mp3', 0.50, true),
  driving('music/driving_gameplay.mp3', 0.52, true),
  // The Mopila song (2 minutes): played once, never looped.
  mopila('music/mopila.mp3', 0.60, false),
  victory('music/victory.mp3', 0.70, false);

  const MusicTrack(this.file, this.volume, this.loop);
  final String file;
  final double volume;
  final bool loop;
  String get asset => '$_root$file';
}
