import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:audioplayers/audioplayers.dart';
import 'package:web/web.dart' as web;

import 'song.dart';

/// Songs kept in the browser (IndexedDB), so they are still there next time
/// the app is opened. Nothing is uploaded anywhere.
class SongStore {
  web.IDBDatabase? _db;
  final Map<String, web.Blob> _blobs = {};
  String? _url;

  Future<web.IDBDatabase> _open() async {
    final open = _db;
    if (open != null) return open;
    final c = Completer<web.IDBDatabase>();
    final req = web.window.indexedDB.open('mopila_music', 1);
    req.onupgradeneeded = ((web.Event _) {
      (req.result! as web.IDBDatabase).createObjectStore('songs', web.IDBObjectStoreParameters(keyPath: 'id'.toJS));
    }).toJS;
    req.onsuccess = ((web.Event _) => c.complete(req.result! as web.IDBDatabase)).toJS;
    req.onerror = ((web.Event _) => c.completeError(StateError('IndexedDB'))).toJS;
    try {
      // Ask the browser not to clear the songs when space runs low.
      web.window.navigator.storage.persist();
    } catch (_) {}
    return _db = await c.future;
  }

  Future<web.IDBObjectStore> _store(String mode) async =>
      (await _open()).transaction('songs'.toJS, mode).objectStore('songs');

  static Future<JSAny?> _done(web.IDBRequest r) {
    final c = Completer<JSAny?>();
    r.onsuccess = ((web.Event _) => c.complete(r.result)).toJS;
    r.onerror = ((web.Event _) => c.completeError(StateError('IndexedDB'))).toJS;
    return c.future;
  }

  static String _str(JSObject o, String k) => (o.getProperty<JSAny?>(k.toJS) as JSString?)?.toDart ?? '';

  Future<List<Song>> load() async {
    final all = await _done((await _store('readonly')).getAll());
    final out = <Song>[];
    for (final o in (all! as JSArray<JSObject>).toDart) {
      final id = _str(o, 'id');
      _blobs[id] = o.getProperty<web.Blob>('file'.toJS);
      out.add(Song(id, _str(o, 'title'), SongCategory.byName(_str(o, 'cat'))));
    }
    out.sort((a, b) => a.id.compareTo(b.id));
    return out;
  }

  Future<void> _put(Song s, web.Blob file) async {
    final o = JSObject()
      ..setProperty('id'.toJS, s.id.toJS)
      ..setProperty('title'.toJS, s.title.toJS)
      ..setProperty('cat'.toJS, s.category.name.toJS)
      ..setProperty('file'.toJS, file);
    await _done((await _store('readwrite')).put(o));
  }

  /// Opens the browser file chooser and stores the chosen audio files.
  Future<List<Song>> pick(SongCategory cat, List<Song> current) async {
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..accept = 'audio/*'
      ..multiple = true;
    final chosen = Completer<void>();
    input.onchange = ((web.Event _) {
      if (!chosen.isCompleted) chosen.complete();
    }).toJS;
    input.addEventListener(
      'cancel',
      ((web.Event _) {
        if (!chosen.isCompleted) chosen.complete();
      }).toJS,
    );
    input.click();
    await chosen.future;
    final files = input.files;
    if (files == null) return [];
    final added = <Song>[];
    for (var i = 0; i < files.length; i++) {
      final f = files.item(i)!;
      final s = Song('${DateTime.now().microsecondsSinceEpoch}_$i', songTitle(f.name), cat);
      await _put(s, f);
      _blobs[s.id] = f;
      added.add(s);
    }
    return added;
  }

  Future<void> update(List<Song> songs) async {
    for (final s in songs) {
      final b = _blobs[s.id];
      if (b != null) await _put(s, b);
    }
  }

  Future<void> remove(Song s, List<Song> rest) async {
    await _done((await _store('readwrite')).delete(s.id.toJS));
    _blobs.remove(s.id);
  }

  Future<Source> source(Song s) async {
    if (_url != null) web.URL.revokeObjectURL(_url!);
    _url = web.URL.createObjectURL(_blobs[s.id]!);
    return UrlSource(_url!);
  }
}
