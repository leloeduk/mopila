import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'song.dart';
import 'store.dart';

export 'song.dart';

/// The car radio: songs the player added themselves (religious songs,
/// classic rumba...), played while driving. They stay on the device.
class MusicPlayer extends ChangeNotifier {
  MusicPlayer._();
  static final MusicPlayer instance = MusicPlayer._();

  final _store = SongStore();
  AudioPlayer? _player;
  final List<Song> songs = [];
  bool loaded = false;
  bool playing = false;
  bool shuffle = false;
  Song? current;
  double volume = 0.7;

  /// null = every category.
  SongCategory? filter;

  List<Song> get queue => filter == null ? songs : songs.where((s) => s.category == filter).toList();

  AudioPlayer get _p {
    final existing = _player;
    if (existing != null) return existing;
    final p = AudioPlayer();
    p.onPlayerComplete.listen((_) => next());
    return _player = p;
  }

  Future<void> load() async {
    if (loaded) return;
    try {
      songs
        ..clear()
        ..addAll(await _store.load());
    } catch (e) {
      debugPrint('Music load failed: $e');
    }
    loaded = true;
    notifyListeners();
  }

  /// Adds songs from the device into [cat]. Returns how many were added.
  Future<int> add(SongCategory cat) async {
    await load();
    final added = await _store.pick(cat, songs);
    songs.addAll(added);
    notifyListeners();
    return added.length;
  }

  Future<void> remove(Song s) async {
    if (identical(s, current)) await stop();
    songs.remove(s);
    await _store.remove(s, songs);
    notifyListeners();
  }

  Future<void> recategorize(Song s, SongCategory cat) async {
    s.category = cat;
    await _store.update([s]);
    notifyListeners();
  }

  Future<void> play([Song? s]) async {
    await load();
    final q = queue;
    s ??= current ?? (q.isEmpty ? null : q.first);
    if (s == null) return;
    try {
      if (!identical(s, current) || _p.state == PlayerState.stopped || _p.state == PlayerState.completed) {
        current = s;
        await _p.stop();
        await _p.setVolume(volume);
        await _p.play(await _store.source(s));
      } else {
        await _p.resume();
      }
      playing = true;
    } catch (e) {
      debugPrint('Music play failed: $e');
      playing = false;
    }
    notifyListeners();
  }

  Future<void> pause() async {
    playing = false;
    notifyListeners();
    await _player?.pause();
  }

  Future<void> toggle() => playing ? pause() : play();

  Future<void> stop() async {
    playing = false;
    notifyListeners();
    await _player?.stop();
  }

  Future<void> next() => _step(1);
  Future<void> previous() => _step(-1);

  Future<void> _step(int d) async {
    final q = queue;
    if (q.isEmpty) return;
    final i = current == null ? -1 : q.indexOf(current!);
    final n = shuffle && q.length > 1
        ? (i + 1 + math.Random().nextInt(q.length - 1)) % q.length
        : (i + d) % q.length;
    await play(q[n < 0 ? n + q.length : n]);
  }

  void setVolume(double v) {
    volume = v;
    unawaited(_player?.setVolume(v));
    notifyListeners();
  }

  void setFilter(SongCategory? c) {
    filter = c;
    notifyListeners();
  }

  void toggleShuffle() {
    shuffle = !shuffle;
    notifyListeners();
  }
}
