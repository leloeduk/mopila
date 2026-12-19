import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../app_state.dart';
import '../drive/city_map.dart';
import '../drive/city_world.dart';
import '../services/ads.dart';
import '../drive/gpu_queue.dart';

/// What a roadside billboard shows. Sponsors replace entries of [adSlots]
/// (later from the server); road-safety messages fill the rest.
class Billboard {
  const Billboard(
    this.title,
    this.line,
    this.bg,
    this.fg, {
    this.accent = const Color(0xFFFFD600),
    this.contact,
    this.picture,
  });
  final L title, line;
  final Color bg, fg, accent;

  /// Player ads: phone / WhatsApp shown in a band, and an optional picture
  /// (JPEG bytes) filling the board.
  final String? contact;
  final Uint8List? picture;

  /// The "your ad here" board: its button opens the ad form.
  bool get invite => identical(this, _yourAd);

  /// Whether passing it offers a button (a client's contact, or the invite).
  bool get actionable =>
      invite || (contact != null && contact!.trim().isNotEmpty);

  /// A player's ad as a board.
  factory Billboard.of(UserAd ad) => Billboard(
    L(ad.title, ad.title),
    L(ad.line, ad.line),
    Color(ad.bg),
    Color(ad.fg),
    accent: const Color(0xFFFFD600),
    contact: ad.contact,
    picture: ad.image,
  );
}

/// Draws [b] on a [size] canvas (512 x 256 in the game). Shared by the 3D
/// boards and the preview of the ad form, so a player sees exactly what the
/// city will show. [pic] is [b.picture] already decoded.
void paintBoard(Canvas c, Size size, Billboard b, ui.Image? pic, Lang lang) {
  final w = size.width, h = size.height, k = w / 512;
  void text(
    String s,
    double fs,
    double y,
    Color color,
    FontWeight wt, {
    double left = 20,
    bool center = true,
    int lines = 2,
  }) {
    if (s.isEmpty) return;
    // Shrink the font until the text fits on one line (titles never wrap
    // over the slogan).
    final room = w - 2 * left * k;
    for (var i = 0; i < 8; i++) {
      final probe = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(fontSize: fs * k, fontWeight: wt),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      if (probe.width <= room) break;
      fs *= math.max(0.6, room / probe.width * 0.98);
    }
    lines = 1;
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          color: color,
          fontSize: fs * k,
          fontWeight: wt,
          height: 1.05,
          shadows: pic != null
              ? const [Shadow(blurRadius: 6, color: Color(0xCC000000))]
              : null,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: center ? TextAlign.center : TextAlign.left,
      maxLines: lines,
      ellipsis: '…',
    )..layout(maxWidth: w - 2 * left * k);
    tp.paint(c, Offset(center ? (w - tp.width) / 2 : left * k, y * k));
  }

  final contact = b.contact;
  final band = contact == null || contact.isEmpty ? 26.0 : 52.0;
  if (pic != null) {
    paintImage(
      canvas: c,
      rect: Rect.fromLTWH(0, 0, w, h),
      image: pic,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
    );
    // Dark gradient under the text.
    c.drawRect(
      Rect.fromLTWH(0, h * 0.35, w, h * 0.65),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, h * 0.35), Offset(0, h), [
          const Color(0x00000000),
          const Color(0xC0000000),
        ]),
    );
    text(
      b.title.t(lang),
      46,
      256 - band - 98,
      const Color(0xFFFFFFFF),
      FontWeight.w900,
      center: false,
      lines: 1,
    );
    text(
      b.line.t(lang),
      24,
      256 - band - 44,
      const Color(0xFFFFFFFF),
      FontWeight.w600,
      center: false,
      lines: 1,
    );
  } else {
    // Soft diagonal gradient, a light sheen and an accent stripe on the
    // left: reads as a printed poster rather than a flat colour.
    final hsl = HSLColor.fromColor(b.bg);
    final darker = hsl
        .withLightness((hsl.lightness - 0.12).clamp(0.0, 1.0))
        .toColor();
    c.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(w, h), [
          b.bg,
          darker,
        ]),
    );
    c.drawPath(
      Path()
        ..moveTo(w * 0.62, 0)
        ..lineTo(w * 0.80, 0)
        ..lineTo(w * 0.55, h)
        ..lineTo(w * 0.37, h)
        ..close(),
      Paint()..color = const Color(0x12FFFFFF),
    );
    c.drawRect(Rect.fromLTWH(0, 0, 12 * k, h), Paint()..color = b.accent);
    text(
      b.title.t(lang),
      contact == null ? 64 : 54,
      contact == null ? 40 : 22,
      b.fg,
      FontWeight.w900,
    );
    text(
      b.line.t(lang),
      contact == null ? 34 : 28,
      contact == null ? 130 : 108,
      b.fg,
      FontWeight.w600,
    );
  }
  c.drawRect(
    Rect.fromLTWH(0, h - band * k, w, band * k),
    Paint()..color = b.accent,
  );
  if (contact != null && contact.isNotEmpty) {
    final dark = b.accent.computeLuminance() > 0.5;
    text(
      '☎  $contact',
      32,
      256 - band + 7,
      dark ? const Color(0xFF14120A) : const Color(0xFFFFFFFF),
      FontWeight.w900,
      lines: 1,
    );
  }
}

/// Sponsor slots. Empty slots show the "your ad here" board.
const adSlots = <Billboard>[];

const _safety = <Billboard>[
  Billboard(
    L('LA CEINTURE', 'BUCKLE UP'),
    L(
      'sauve des vies, devant comme derrière',
      'it saves lives, front and back',
    ),
    Color(0xFF1155B5),
    Color(0xFFFFFFFF),
  ),
  Billboard(
    L('AU VOLANT', 'AT THE WHEEL'),
    L('pas de téléphone', 'no phone'),
    Color(0xFFD32F2F),
    Color(0xFFFFFFFF),
  ),
  Billboard(
    L('MOTO-TAXI', 'MOTO-TAXI'),
    L('deux casques attachés', 'two fastened helmets'),
    Color(0xFF212121),
    Color(0xFFFFD600),
  ),
  Billboard(
    L('50 KM/H', '50 KM/H'),
    L('en ville, pour nos enfants', 'in town, for our children'),
    Color(0xFFFFFFFF),
    Color(0xFFD32F2F),
    accent: Color(0xFFD32F2F),
  ),
  Billboard(
    L('ALCOOL', 'DRINK'),
    L('ou volant, il faut choisir', 'or drive: choose one'),
    Color(0xFF004D40),
    Color(0xFFFFFFFF),
  ),
  Billboard(
    L('PIÉTONS', 'PEDESTRIANS'),
    L('cédez-leur le passage', 'give them way'),
    Color(0xFF00897B),
    Color(0xFFFFFFFF),
  ),
];

const _yourAd = Billboard(
  L('VOTRE PUB ICI', 'YOUR AD HERE'),
  L('Créez-la dans Mopila › Ma publicité', 'Make it in Mopila › My ad'),
  Color(0xFFFFD600),
  Color(0xFF14120A),
  accent: Color(0xFF1155B5),
);

/// Fictional brands filling the city (no real company is shown).
const _brands = <Billboard>[
  Billboard(
    L('KONGO COLA', 'KONGO COLA'),
    L('la fraîcheur du pays', 'the taste of home'),
    Color(0xFFC62828),
    Color(0xFFFFFFFF),
  ),
  Billboard(
    L('MBONGUI TÉLÉCOM', 'MBONGUI TELECOM'),
    L('4G partout, appels illimités', '4G everywhere, unlimited calls'),
    Color(0xFF0D47A1),
    Color(0xFFFFFFFF),
  ),
  Billboard(
    L('MOBILE CASH', 'MOBILE CASH'),
    L('envoie de l\'argent en 10 secondes', 'send money in 10 seconds'),
    Color(0xFFFFB300),
    Color(0xFF1A1200),
  ),
  Billboard(
    L('CIMENT BÂTIR', 'BATIR CEMENT'),
    L('solide comme le Mayombe', 'solid as the Mayombe'),
    Color(0xFF455A64),
    Color(0xFFFFFFFF),
  ),
  Billboard(
    L('BRASSERIE DU CONGO', 'CONGO BREWERY'),
    L('à consommer avec modération', 'drink responsibly'),
    Color(0xFF1B5E20),
    Color(0xFFFFEB3B),
  ),
  Billboard(
    L('EAU SOURCE PURE', 'PURE SPRING WATER'),
    L('bois sain, vis bien', 'drink well, live well'),
    Color(0xFF0288D1),
    Color(0xFFFFFFFF),
  ),
  Billboard(
    L('SUPER MARCHÉ ESPOIR', 'ESPOIR SUPERMARKET'),
    L('les petits prix tous les jours', 'low prices every day'),
    Color(0xFFE65100),
    Color(0xFFFFFFFF),
  ),
  Billboard(
    L('BANQUE DU FLEUVE', 'RIVER BANK'),
    L('ouvrez un compte en 5 minutes', 'open an account in 5 minutes'),
    Color(0xFF004D40),
    Color(0xFFFFD600),
  ),
  Billboard(
    L('AUTO-ÉCOLE MOPILA', 'MOPILA DRIVING SCHOOL'),
    L('ton permis, pas à pas', 'your licence, step by step'),
    Color(0xFF00A651),
    Color(0xFFFFFFFF),
    accent: Color(0xFFE5362F),
  ),
  Billboard(
    L('PHARMACIE DU CENTRE', 'CENTRAL PHARMACY'),
    L('ouvert 24h/24', 'open 24/7'),
    Color(0xFF2E7D32),
    Color(0xFFFFFFFF),
  ),
  Billboard(
    L('RADIO TAMTAM', 'TAMTAM RADIO'),
    L('la musique d\'ici, 24h/24', 'local music, 24/7'),
    Color(0xFF6A1B9A),
    Color(0xFFFFFFFF),
  ),
  Billboard(
    L('MOTO PLUS', 'MOTO PLUS'),
    L('casque offert à l\'achat', 'free helmet with purchase'),
    Color(0xFF212121),
    Color(0xFFFFC107),
  ),
  Billboard(
    L('HÔTEL OCÉAN', 'OCEAN HOTEL'),
    L('face à la mer', 'on the seafront'),
    Color(0xFF01579B),
    Color(0xFFFFFFFF),
  ),
  Billboard(
    L('RIZ DOUCEUR', 'RIZ DOUCEUR'),
    L('le goût de la maison', 'the taste of home'),
    Color(0xFFF9A825),
    Color(0xFF3E2723),
  ),
  Billboard(
    L('ÉNERGIE SOLAIRE', 'SOLAR ENERGY'),
    L('de la lumière sans coupure', 'light without outages'),
    Color(0xFFFFD600),
    Color(0xFF1A1200),
    accent: Color(0xFF00A651),
  ),
  Billboard(
    L('FOOTBALL', 'FOOTBALL'),
    L('les Diables Rouges, tous derrière !', 'back the Red Devils!'),
    Color(0xFFD32F2F),
    Color(0xFFFFEB3B),
  ),
];

/// Where a board stands: the shape decides size, height and how many there are.
enum _Kind { board, giant, pole }

/// Puts ads and road-safety messages along the roads of [map] (within
/// [radius] m of [near] when given: on a whole city, around where the drive
/// starts): classic billboards, giant LED screens and small pole panels.
/// Players' [ads] take one board in three.
Future<Node> buildBillboards(
  CityMap map,
  DriveMaterials m, {
  int count = 0,
  vm.Vector2? near,
  double radius = 1500,
  List<UserAd> ads = const [],
  void Function(vm.Vector2 at, double radius)? onProp,

  /// Called for every board placed, with what it shows: the game offers a
  /// "contact" button when the car passes a client's board.
  void Function(vm.Vector2 at, Billboard b)? onBoard,
}) async {
  final root = Node(name: 'billboards');
  final all = map.edges
      .where((e) => e.rank >= 2 && e.length > 40 && !e.roundabout && e.drivable)
      .where((e) => near == null || (e.at(e.length / 2) - near).length < radius)
      .toList();
  if (all.isEmpty) return root;
  final rng = math.Random(17);
  final big = all.where((e) => e.rank >= 3 && e.length > 90).toList()
    ..shuffle(rng);
  final wide = all.where((e) => e.rank >= 2 && e.length > 80).toList()
    ..shuffle(rng);
  final mid = List.of(all)..shuffle(rng);
  final lite = !AppState.instance.highQuality;
  final boards = <Billboard>[...adSlots, ..._safety, ..._brands, _yourAd];
  final players = [for (final a in ads) Billboard.of(a)];
  // One texture per message, shared by every panel showing it.
  final mats = <int, PhysicallyBasedMaterial>{};
  final playerMats = <int, PhysicallyBasedMaterial>{};
  Billboard? shown;
  Future<PhysicallyBasedMaterial> matFor(int i) async {
    if (players.isNotEmpty && i % 3 == 0) {
      final j = (i ~/ 3) % players.length;
      shown = players[j];
      return playerMats[j] ??= await _material(players[j]);
    }
    final j = i - (players.isEmpty ? 0 : i ~/ 3 + 1);
    shown = boards[j % boards.length];
    return mats[j % boards.length] ??= await _material(
      boards[j % boards.length],
    );
  }

  final face = signQuad(1);
  final post = CylinderGeometry(
    bottomRadius: 0.12,
    topRadius: 0.12,
    height: 1,
    radialSegments: 8,
  );
  final frame = CuboidGeometry(vm.Vector3(12.6, 6.6, 0.3));
  final giantFrame = CuboidGeometry(vm.Vector3(30.8, 15.6, 0.7));
  final smallFrame = CuboidGeometry(vm.Vector3(6.4, 3.4, 0.18));
  final placed = <vm.Vector2>[];
  var msg = 0;

  Future<void> place(List<Edge> roads, _Kind kind, int want, double gap) async {
    var n = 0;
    for (final e in roads) {
      if (n >= want) break;
      // Away from the junctions, where they would hide the signs.
      if (e.length < 70) continue;
      // One on each side of the street (staggered), so drivers see ads
      // on their left and on their right.
      final first = rng.nextBool() ? 1.0 : -1.0;
      final s0 = 30 + (e.length - 60) * rng.nextDouble();
      final mine = <vm.Vector2>[];
      for (final side in [first, -first]) {
        if (n >= want) break;
        final s = side == first
            ? s0
            : (s0 + e.length / 2) % (e.length - 30) + 15;
        final c = e.at(s);
        if (placed.any((p) => !mine.contains(p) && (p - c).length < gap))
          continue;
        final d = e.dirAt(s);
        final right = vm.Vector2(d.y, -d.x) * side;
        // Behind the pavement, never over it.
        final off = switch (kind) {
          _Kind.giant => 19.0,
          _Kind.board => 10.0,
          _Kind.pole => 5.5,
        };
        final at = c + right * (e.width / 2 + off);
        final clear = switch (kind) {
          _Kind.giant => 7.0,
          _Kind.board => 4.0,
          _Kind.pole => 2.0,
        };
        final half = switch (kind) {
          _Kind.giant => 15.5,
          _Kind.board => 6.5,
          _Kind.pole => 3.3,
        };
        // Not on another street (a cross street, the other carriageway).
        final road = map.nearestEdge(at, radius: 30);
        if (road != null && road.dist < road.edge.width / 2 + half + 1.5)
          continue;
        if (map
            .buildingsNear(at)
            .any(
              (b) =>
                  at.x > b.min.x - clear &&
                  at.x < b.max.x + clear &&
                  at.y > b.min.y - clear &&
                  at.y < b.max.y + clear,
            )) {
          continue;
        }
        placed.add(c);
        mine.add(c);
        final mat = await matFor(msg++);
        if (shown != null) onBoard?.call(at, shown!);
        final look = (-d * side + (-right) * 0.6).normalized();
        final node = Node()
          ..position = vm.Vector3(at.x, 0, at.y)
          ..rotation = facing(look);
        switch (kind) {
          case _Kind.board:
            // 12 × 6 m poster on two 6 m legs.
            for (final x in [-4.4, 4.4]) {
              onProp?.call(at + vm.Vector2(look.y, -look.x) * x, 0.25);
              node.add(
                Node(mesh: Mesh(post, m.pole))
                  ..position = vm.Vector3(x, 3.2, -0.25)
                  ..scale = vm.Vector3(1.6, 6.4, 1.6),
              );
            }
            node
              ..add(
                Node(mesh: Mesh(frame, m.darkBox))
                  ..position = vm.Vector3(0, 9.2, -0.18),
              )
              ..add(
                Node(mesh: Mesh(face, mat))
                  ..position = vm.Vector3(0, 9.2, 0)
                  ..scale = vm.Vector3(12, 6, 1),
              );
          case _Kind.giant:
            // Giant LED screen (30 × 15 m) on two tall legs, lit up (the
            // texture is emissive), seen from far down the avenue.
            for (final x in [-10.5, 10.5]) {
              onProp?.call(at + vm.Vector2(look.y, -look.x) * x, 0.4);
              node.add(
                Node(mesh: Mesh(post, m.pole))
                  ..position = vm.Vector3(x, 6, -0.45)
                  ..scale = vm.Vector3(4, 12, 4),
              );
            }
            node
              ..add(
                Node(mesh: Mesh(giantFrame, m.darkBox))
                  ..position = vm.Vector3(0, 19.5, -0.4),
              )
              ..add(
                Node(mesh: Mesh(face, mat))
                  ..position = vm.Vector3(0, 19.5, 0)
                  ..scale = vm.Vector3(30, 15, 1),
              );
          case _Kind.pole:
            onProp?.call(at, 0.12);
            node
              ..add(
                Node(mesh: Mesh(post, m.pole))
                  ..position = vm.Vector3(0, 2.2, -0.2)
                  ..scale = vm.Vector3(1.2, 4.4, 1.2),
              )
              ..add(
                Node(mesh: Mesh(smallFrame, m.darkBox))
                  ..position = vm.Vector3(0, 6.1, -0.14),
              )
              ..add(
                Node(mesh: Mesh(face, mat))
                  ..position = vm.Vector3(0, 6.1, 0)
                  ..scale = vm.Vector3(6.2, 3.1, 1),
              );
        }
        root.add(node);
        n++;
      }
    }
  }

  // Boards everywhere along the avenues, poles on the smaller streets.
  // Giant screens on every big avenue, boards on the main streets, panels
  // on the poles all over town.
  final k = count > 0 ? count : (lite ? 32 : 80);
  await place(big, _Kind.giant, lite ? 8 : 24, 160);
  await place(wide, _Kind.board, k, 80);
  await place(mid, _Kind.pole, lite ? 30 : 80, 45);
  return root;
}

/// Decodes a board picture (null when there is none or it is broken).
Future<ui.Image?> decodePicture(Uint8List? bytes) async {
  if (bytes == null) return null;
  try {
    return await GpuQueue.run(() async {
      final codec = await ui.instantiateImageCodec(bytes);
      return (await codec.getNextFrame()).image;
    });
  } catch (_) {
    return null;
  }
}

Future<PhysicallyBasedMaterial> _material(Billboard b) async {
  const w = 512, h = 256;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final pic = await decodePicture(b.picture);
  paintBoard(c, const Size(w + 0.0, h + 0.0), b, pic, AppState.instance.lang);
  pic?.dispose();
  final picture = rec.endRecording();
  final data = await GpuQueue.run(() async {
    final img = await picture.toImage(w, h);
    final d = await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    img.dispose();
    return d;
  });
  picture.dispose();
  final tex = Texture2D.fromPixels(Uint8List.view(data!.buffer), w, h);
  return PhysicallyBasedMaterial()
    ..baseColorTexture = tex
    ..emissiveTexture = tex
    ..emissiveFactor = vm.Vector4(0.35, 0.35, 0.35, 1)
    ..roughnessFactor = 0.6;
}
