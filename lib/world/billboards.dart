import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../app_state.dart';
import '../drive/city_map.dart';
import '../drive/city_world.dart';

/// What a roadside billboard shows. Sponsors replace entries of [adSlots]
/// (later from the server); road-safety messages fill the rest.
class Billboard {
  const Billboard(this.title, this.line, this.bg, this.fg, {this.accent = const Color(0xFFFFD600)});
  final L title, line;
  final Color bg, fg, accent;
}

/// Sponsor slots. Empty slots show the "your ad here" board.
const adSlots = <Billboard>[];

const _safety = <Billboard>[
  Billboard(L('LA CEINTURE', 'BUCKLE UP'), L('sauve des vies, devant comme derrière', 'it saves lives, front and back'),
      Color(0xFF1155B5), Color(0xFFFFFFFF)),
  Billboard(L('AU VOLANT', 'AT THE WHEEL'), L('pas de téléphone', 'no phone'), Color(0xFFD32F2F), Color(0xFFFFFFFF)),
  Billboard(L('MOTO-TAXI', 'MOTO-TAXI'), L('deux casques attachés', 'two fastened helmets'), Color(0xFF212121), Color(0xFFFFD600)),
  Billboard(L('50 KM/H', '50 KM/H'), L('en ville, pour nos enfants', 'in town, for our children'), Color(0xFFFFFFFF), Color(0xFFD32F2F),
      accent: Color(0xFFD32F2F)),
  Billboard(L('ALCOOL', 'DRINK'), L('ou volant, il faut choisir', 'or drive: choose one'), Color(0xFF004D40), Color(0xFFFFFFFF)),
  Billboard(L('PIÉTONS', 'PEDESTRIANS'), L('cédez-leur le passage', 'give them way'), Color(0xFF00897B), Color(0xFFFFFFFF)),
];

const _yourAd = Billboard(L('VOTRE PUB ICI', 'YOUR AD HERE'), L('Mopila · partenaires sécurité routière', 'Mopila · road safety partners'),
    Color(0xFFFFD600), Color(0xFF14120A), accent: Color(0xFF1155B5));

/// Puts billboards along the big roads of [map].
Future<Node> buildBillboards(CityMap map, DriveMaterials m, {int count = 8}) async {
  final root = Node(name: 'billboards');
  final roads = map.edges.where((e) => e.rank >= 3 && e.length > 90 && !e.roundabout).toList();
  if (roads.isEmpty) return root;
  final rng = math.Random(17);
  roads.shuffle(rng);
  final boards = <Billboard>[...adSlots, ..._safety];
  final mats = <PhysicallyBasedMaterial>[];
  for (var i = 0; i < math.min(count, boards.length + 2); i++) {
    final b = i < boards.length ? boards[i] : _yourAd;
    mats.add(await _material(i == 2 || i == 6 ? _yourAd : b));
  }
  final placed = <vm.Vector2>[];
  final face = signQuad(1);
  final post = CylinderGeometry(bottomRadius: 0.12, topRadius: 0.12, height: 1, radialSegments: 8);
  final frame = CuboidGeometry(vm.Vector3(6.4, 3.4, 0.25));
  var k = 0;
  for (final e in roads) {
    if (k >= mats.length) break;
    final s = e.length * (0.3 + rng.nextDouble() * 0.4);
    final c = e.at(s);
    if (placed.any((p) => (p - c).length < 220)) continue;
    final d = e.dirAt(s);
    final side = rng.nextBool() ? 1.0 : -1.0;
    final right = vm.Vector2(d.y, -d.x) * side;
    final at = c + right * (e.width / 2 + 5);
    // Keep clear of buildings.
    if (map.buildingsNear(at).any((b) => at.x > b.min.x - 3 && at.x < b.max.x + 3 && at.y > b.min.y - 3 && at.y < b.max.y + 3)) {
      continue;
    }
    placed.add(c);
    // Face the oncoming traffic on this side, slightly angled to the road.
    final look = (-d * side + (-right) * 0.6).normalized();
    final node = Node()
      ..position = vm.Vector3(at.x, 0, at.y)
      ..rotation = facing(look);
    for (final x in [-2.2, 2.2]) {
      node.add(Node(mesh: Mesh(post, m.pole))
        ..position = vm.Vector3(x, 2.5, -0.2)
        ..scale = vm.Vector3(1, 5, 1));
    }
    node
      ..add(Node(mesh: Mesh(frame, m.darkBox))..position = vm.Vector3(0, 5.6, -0.15))
      ..add(Node(mesh: Mesh(face, mats[k]))
        ..position = vm.Vector3(0, 5.6, 0)
        ..scale = vm.Vector3(6, 3, 1));
    root.add(node);
    k++;
  }
  return root;
}

Future<PhysicallyBasedMaterial> _material(Billboard b) async {
  const w = 512, h = 256;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(const Rect.fromLTWH(0, 0, w + 0.0, h + 0.0), Paint()..color = b.bg);
  c.drawRect(const Rect.fromLTWH(0, h - 26.0, w + 0.0, 26), Paint()..color = b.accent);
  final lang = AppState.instance.lang;
  void text(String s, double size, double y, Color color, FontWeight wt) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(color: color, fontSize: size, fontWeight: wt)),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: 2,
    )..layout(maxWidth: w - 40);
    tp.paint(c, Offset((w - tp.width) / 2, y));
  }

  text(b.title.t(lang), 64, 40, b.fg, FontWeight.w900);
  text(b.line.t(lang), 34, 130, b.fg, FontWeight.w600);
  final img = await rec.endRecording().toImage(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  img.dispose();
  final tex = Texture2D.fromPixels(Uint8List.view(data!.buffer), w, h);
  return PhysicallyBasedMaterial()
    ..baseColorTexture = tex
    ..emissiveTexture = tex
    ..emissiveFactor = vm.Vector4(0.35, 0.35, 0.35, 1)
    ..roughnessFactor = 0.6;
}
