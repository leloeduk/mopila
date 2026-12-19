import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/painting.dart';

import '../game/builders.dart' show GameAssets;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../ui/launch.dart' show poiStyle;
import 'mesh_acc.dart';
import 'gpu_queue.dart';

/// A drawn name: its plate geometry (UVs pointing into an atlas page) and
/// the page's material.
typedef Label = ({PhysicallyBasedMaterial mat, MeshGeometry geo});

/// Readable names in the 3D city: blue street plates at the junctions (as
/// on the corners of Pointe-Noire) and place signs in front of the schools,
/// hospitals, markets, churches... Names are drawn in batches into atlas
/// pages of [_page] px, so a whole tile costs one GPU readback (the slow
/// part on the web) instead of one per name. Each name is kept for the
/// whole drive.
class LabelTextures {
  final Map<String, Label> _done = {};

  /// The keys drawn on each atlas page, oldest first. A page is 1024² (about
  /// 5 MB of GPU memory with its mipmaps): past [_maxPages] the oldest one
  /// is forgotten, so a long drive across the city does not fill the GPU
  /// (the browser then drops the 3D: black screen; old phones close the
  /// app). Plates already in the city keep their page until their tile is
  /// unloaded; a name needed again is simply drawn again.
  final List<(PhysicallyBasedMaterial, List<String>)> _pages = [];
  static final int _maxPages = kIsWeb || GameAssets.mobile ? 6 : 14;

  static const _page = 1024, _cellW = 512.0, _gutter = 5.0;

  /// Plate sizes in metres (their ratio matches the drawings: 640x120 and
  /// 640x200).
  static const streetSize = (2.7, 0.5), placeSize = (3.4, 1.06);

  static String streetKey(String name) => 's|$name';
  static String placeKey(String name, String kind) => 'p|$kind|$name';

  /// The label of [key], once [prepare] has drawn it.
  Label? operator [](String key) => _done[key];

  /// Draws every key of [keys] not drawn yet.
  Future<void> prepare(Iterable<String> keys) async {
    final todo = [
      for (final k in keys.toSet())
        if (!_done.containsKey(k)) k,
    ];
    var i = 0;
    final fresh = <PhysicallyBasedMaterial>{};
    while (i < todo.length) {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      final cells = <(String, Rect, bool)>[];
      final y = [0.0, 0.0];
      while (i < todo.length) {
        final k = todo[i];
        final street = k.startsWith('s|');
        final (dw, dh) = street ? (640.0, 120.0) : (640.0, 200.0);
        final w = _cellW - 2 * _gutter;
        final h = w * dh / dw;
        final col = y[0] <= y[1] ? 0 : 1;
        if (y[col] + h + 2 * _gutter > _page) break;
        final r = Rect.fromLTWH(col * _cellW + _gutter, y[col] + _gutter, w, h);
        y[col] += h + 2 * _gutter;
        c
          ..save()
          ..translate(r.left, r.top)
          ..scale(w / dw);
        if (street) {
          _drawStreet(c, k.substring(2));
        } else {
          final rest = k.substring(2);
          final bar = rest.indexOf('|');
          _drawPlace(c, rest.substring(bar + 1), rest.substring(0, bar));
        }
        c.restore();
        cells.add((k, r, street));
        i++;
      }
      final pic = rec.endRecording();
      final tex = await GpuQueue.run(() async {
        final img = await pic.toImage(_page, _page);
        final t = await Texture2D.fromImage(img);
        img.dispose();
        return t;
      });
      pic.dispose();
      final mat = _material(tex);
      fresh.add(mat);
      _pages.add((mat, [for (final c in cells) c.$1]));
      while (_pages.length > _maxPages && !fresh.contains(_pages.first.$1)) {
        final (old, keys) = _pages.removeAt(0);
        for (final k in keys) {
          if (identical(_done[k]?.mat, old)) _done.remove(k);
        }
      }
      for (final (k, r, street) in cells) {
        final (w, h) = street ? streetSize : placeSize;
        _done[k] = (
          mat: mat,
          geo: plate(w, h, r.left / _page, r.top / _page, r.right / _page, r.bottom / _page),
        );
      }
    }
  }

  /// Plate of [width] x [height] m, readable from both sides, centred on the
  /// origin, its text along local X, showing the atlas rectangle
  /// [u0],[v0] - [u1],[v1].
  static MeshGeometry plate(double width, double height, double u0, double v0, double u1, double v1) {
    final w = width / 2, h = height / 2;
    final acc = MeshAcc();
    // Front (+Z): same UV convention as the road signs.
    final a = acc.vert(-w, -h, 0.012, 0, 0, 1, u1, v1);
    final b = acc.vert(w, -h, 0.012, 0, 0, 1, u0, v1);
    final c = acc.vert(w, h, 0.012, 0, 0, 1, u0, v0);
    final d = acc.vert(-w, h, 0.012, 0, 0, 1, u1, v0);
    acc
      ..tri(a, b, c)
      ..tri(a, c, d);
    // Back (-Z): the same text, readable from that side.
    final e = acc.vert(-w, -h, -0.012, 0, 0, -1, u0, v1);
    final f = acc.vert(w, -h, -0.012, 0, 0, -1, u1, v1);
    final g = acc.vert(w, h, -0.012, 0, 0, -1, u1, v0);
    final i = acc.vert(-w, h, -0.012, 0, 0, -1, u0, v0);
    acc
      ..tri(e, g, f)
      ..tri(e, i, g);
    return acc.build()!;
  }

  /// Blue enamel street plate with a white border and the name in white
  /// (640 x 120).
  static void _drawStreet(Canvas c, String name) {
    const w = 640.0, h = 120.0;
    c.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, w, h), const Radius.circular(14)),
      Paint()..color = const Color(0xFF0D3F8F),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(7, 7, w - 14, h - 14), const Radius.circular(10)),
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
    _text(c, name.toUpperCase(), const Rect.fromLTWH(22, 14, w - 44, h - 28), 62, const Color(0xFFFFFFFF));
  }

  /// White place sign with a coloured band and the place's icon (640 x 200).
  static void _drawPlace(Canvas c, String name, String kind) {
    const w = 640.0, h = 200.0;
    final (icon, color) = poiStyle(kind);
    final band = Color.lerp(color, const Color(0xFF000000), 0.25)!;
    c.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, w, h), const Radius.circular(18)),
      Paint()..color = const Color(0xFFF7F7F2),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 170, h), const Radius.circular(18)),
      Paint()..color = band,
    );
    c.drawRect(const Rect.fromLTWH(150, 0, 20, h), Paint()..color = band);
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(fontSize: 120, fontFamily: icon.fontFamily, package: icon.fontPackage, color: const Color(0xFFFFFFFF)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset(85 - tp.width / 2, h / 2 - tp.height / 2));
    _text(c, name, const Rect.fromLTWH(190, 16, w - 210, h - 32), 66, const Color(0xFF1A1F27), lines: 2);
  }

  static PhysicallyBasedMaterial _material(Texture2D tex) => PhysicallyBasedMaterial()
    ..baseColorTexture = tex
    ..emissiveTexture = tex
    ..emissiveFactor = vm.Vector4(0.35, 0.35, 0.35, 1)
    ..roughnessFactor = 0.5;

  /// Text centred in [box], shrunk until it fits.
  static void _text(Canvas c, String s, Rect box, double size, Color color, {int lines = 1}) {
    late TextPainter tp;
    for (var fs = size; fs >= 14; fs -= 3) {
      tp = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(fontSize: fs, fontWeight: FontWeight.w800, color: color, height: 1.05, letterSpacing: lines == 1 ? 1.5 : 0),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: lines,
        ellipsis: '…',
      )..layout(maxWidth: box.width);
      if (!tp.didExceedMaxLines && tp.height <= box.height && tp.width <= box.width) break;
    }
    tp.paint(c, Offset(box.left + (box.width - tp.width) / 2, box.top + (box.height - tp.height) / 2));
  }
}
