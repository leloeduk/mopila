import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'song.dart';

/// Songs copied into the app's own folder; the list is kept in preferences.
class SongStore {
  static const _key = 'music_songs';

  Future<Directory> _dir() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/music');
    await d.create(recursive: true);
    return d;
  }

  Future<List<Song>> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null) return [];
    final list = [for (final j in jsonDecode(raw) as List) Song.fromJson((j as Map).cast<String, Object?>())];
    return list.where((s) => s.path != null && File(s.path!).existsSync()).toList();
  }

  Future<void> _save(List<Song> songs) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode([for (final s in songs) s.toJson()]));
  }

  /// Lets the player pick audio files; copies them and returns the new songs.
  Future<List<Song>> pick(SongCategory cat, List<Song> current) async {
    final files = await FilePicker.pickFiles(type: FileType.audio);
    if (files.isEmpty) return [];
    final dir = await _dir();
    final added = <Song>[];
    for (final f in files) {
      final id = '${DateTime.now().microsecondsSinceEpoch}_${added.length}';
      final ext = f.extension ?? 'mp3';
      final dest = '${dir.path}/$id.$ext';
      await f.xFile.saveTo(dest);
      added.add(Song(id, songTitle(f.name), cat, path: dest));
    }
    await _save([...current, ...added]);
    return added;
  }

  Future<void> update(List<Song> songs) => _save(songs);

  Future<void> remove(Song s, List<Song> rest) async {
    try {
      if (s.path != null) await File(s.path!).delete();
    } catch (_) {}
    await _save(rest);
  }

  Future<Source> source(Song s) async => DeviceFileSource(s.path!);
}
