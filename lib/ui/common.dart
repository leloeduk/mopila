import 'package:material_ui/material_ui.dart';

import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../app_state.dart';
import '../services/sound/sound.dart';
import '../world/regions.dart';

const brandBlue = Color(0xFF1155B5);
const brandGreen = Color(0xFF009543); // Congo flag green
const brandYellow = Color(0xFFFBDE4A);
const brandRed = Color(0xFFDC241F);

AppState get app => AppState.instance;

/// Tiny Congo flag (diagonal green / yellow / red).
class CongoFlag extends StatelessWidget {
  const CongoFlag({super.key, this.width = 36});
  final double width;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(3),
    child: SizedBox(
      width: width,
      height: width * 2 / 3,
      child: CustomPaint(painter: _FlagPainter()),
    ),
  );
}

class _FlagPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    c.drawRect(Offset.zero & s, Paint()..color = brandYellow);
    c.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(w * 0.62, 0)
        ..lineTo(0, h)
        ..close(),
      Paint()..color = brandGreen,
    );
    c.drawPath(
      Path()
        ..moveTo(w, 0)
        ..lineTo(w, h)
        ..lineTo(w * 0.38, h)
        ..close(),
      Paint()..color = brandRed,
    );
  }

  @override
  bool shouldRepaint(_FlagPainter old) => false;
}

/// Flag of [country] (Congo or DR Congo).
class CountryFlag extends StatelessWidget {
  const CountryFlag(this.country, {super.key, this.width = 36});
  final Country country;
  final double width;

  @override
  Widget build(BuildContext context) => country == Country.congo
      ? CongoFlag(width: width)
      : ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(width: width, height: width * 3 / 4, child: CustomPaint(painter: _RdcFlagPainter())),
        );
}

/// DR Congo: sky blue, red diagonal edged in yellow, yellow star.
class _RdcFlagPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF007FFF));
    final yellow = Paint()
      ..color = const Color(0xFFF7D618)
      ..strokeWidth = h * 0.36
      ..strokeCap = StrokeCap.square;
    final red = Paint()
      ..color = const Color(0xFFCE1021)
      ..strokeWidth = h * 0.24
      ..strokeCap = StrokeCap.square;
    c.drawLine(Offset(0, h), Offset(w, 0), yellow);
    c.drawLine(Offset(0, h), Offset(w, 0), red);
    // Star in the top-left corner.
    final star = Path();
    final cx = w * 0.17, cy = h * 0.24, r = h * 0.17;
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final rr = i.isEven ? r : r * 0.4;
      final p = Offset(cx + rr * math.cos(a), cy + rr * math.sin(a));
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    c.drawPath(star..close(), Paint()..color = const Color(0xFFF7D618));
  }

  @override
  bool shouldRepaint(_RdcFlagPainter old) => false;
}

/// FR / EN switch.
class LangSwitch extends StatelessWidget {
  const LangSwitch({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => app.setLang(app.lang == Lang.fr ? Lang.en : Lang.fr),
      child: Container(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 40),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: Duo.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Duo.line, width: 2),
        ),
        child: Text(app.lang == Lang.fr ? 'FR' : 'EN', style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
    ),
  );
}

/// Mopila palette: night-blue surfaces and the colours of the Congo flag.
abstract final class Duo {
  static const bg = Color(0xFF0A1424);
  static const card = Color(0xFF14233B);
  static const line = Color(0xFF2A3F5F);
  static const green = Color(0xFF00A651);
  static const blue = Color(0xFF2F7DE1);
  static const yellow = Color(0xFFFBDE4A);
  static const red = Color(0xFFE5362F);
  static const purple = Color(0xFF9B7BF2);
  static const orange = Color(0xFFF08A24);
  static const sub = Color(0xFFA9B7CC);

  /// Darker edge colour for the 3D "chunky" look.
  static Color edge(Color c) {
    final h = HSLColor.fromColor(c);
    return h.withLightness((h.lightness - .14).clamp(0, 1)).toColor();
  }
}

/// Big rounded button with a solid bottom edge that sinks when pressed.
class ChunkyButton extends StatefulWidget {
  const ChunkyButton({
    super.key,
    required this.child,
    required this.onTap,
    this.color = Duo.green,
    this.foreground = Colors.white,
    this.height = 54,
    this.radius = 16,
    this.outlined = false,
  });
  final Widget child;
  final VoidCallback? onTap;
  final Color color, foreground;
  final double height, radius;

  /// Dark surface with a grey edge (secondary action).
  final bool outlined;

  @override
  State<ChunkyButton> createState() => _ChunkyButtonState();
}

class _ChunkyButtonState extends State<ChunkyButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    final face = !on ? Duo.line : (widget.outlined ? Duo.card : widget.color);
    final edge = !on ? Duo.edge(Duo.line) : (widget.outlined ? Duo.line : Duo.edge(widget.color));
    final fg = !on ? Duo.sub : (widget.outlined ? widget.color : widget.foreground);
    return Semantics(
      button: true,
      enabled: on,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: on ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: on
            ? (_) {
                setState(() => _down = false);
                HapticFeedback.selectionClick();
                Sound.instance.ui();
                widget.onTap!();
              }
            : null,
        child: SizedBox(
          height: widget.height + 4,
          child: AnimatedPadding(
            duration: const Duration(milliseconds: 60),
            padding: EdgeInsets.only(top: _down ? 4 : 0),
            child: Container(
              height: widget.height,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: face,
                borderRadius: BorderRadius.circular(widget.radius),
                border: widget.outlined ? Border.all(color: edge, width: 2) : null,
                boxShadow: _down ? null : [BoxShadow(color: edge, offset: const Offset(0, 4))],
              ),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: fg, fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: .8),
                child: IconTheme(data: IconThemeData(color: fg), child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rounded card with a thick border and a solid bottom edge.
class ChunkyCard extends StatelessWidget {
  const ChunkyCard({super.key, required this.child, this.onTap, this.color = Duo.card, this.border = Duo.line, this.padding = const EdgeInsets.all(14)});
  final Widget child;
  final VoidCallback? onTap;
  final Color color, border;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(18),
      border: Border(
        top: BorderSide(color: border, width: 2),
        left: BorderSide(color: border, width: 2),
        right: BorderSide(color: border, width: 2),
        bottom: BorderSide(color: border, width: 5),
      ),
    ),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                Sound.instance.ui();
                onTap!();
              },
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

/// Mopi, the mascot: a cheerful little car. Bobs gently.
class Mascot extends StatefulWidget {
  const Mascot({super.key, this.size = 96, this.cheer = false});
  final double size;

  /// Raised eyebrows / bigger smile (success).
  final bool cheer;

  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Transform.translate(
        offset: Offset(0, -4 * Curves.easeInOut.transform(_c.value)),
        child: SizedBox(
          width: widget.size,
          height: widget.size * .8,
          child: CustomPaint(painter: _MopiPainter(widget.cheer)),
        ),
      ),
    ),
  );
}

class _MopiPainter extends CustomPainter {
  _MopiPainter(this.cheer);
  final bool cheer;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    Paint p(Color col) => Paint()..color = col;
    // Wheels.
    for (final x in [.24, .76]) {
      c.drawCircle(Offset(w * x, h * .88), h * .13, p(const Color(0xFF1F2B30)));
      c.drawCircle(Offset(w * x, h * .88), h * .06, p(Duo.sub));
    }
    // Body.
    final body = RRect.fromLTRBR(w * .04, h * .38, w * .96, h * .9, Radius.circular(h * .2));
    c.drawRRect(body.shift(Offset(0, h * .04)), p(Duo.edge(Duo.green)));
    c.drawRRect(body, p(Duo.green));
    // Flag stripes along the flank.
    c.save();
    c.clipRRect(body);
    c.drawRect(Rect.fromLTRB(0, h * .72, w, h * .8), p(Duo.yellow));
    c.drawRect(Rect.fromLTRB(0, h * .8, w, h), p(Duo.red));
    c.restore();
    // Cabin.
    final cab = RRect.fromLTRBAndCorners(w * .2, h * .04, w * .8, h * .5,
        topLeft: Radius.circular(h * .24), topRight: Radius.circular(h * .24));
    c.drawRRect(cab, p(Duo.green));
    final glass = RRect.fromLTRBAndCorners(w * .26, h * .1, w * .74, h * .5,
        topLeft: Radius.circular(h * .18), topRight: Radius.circular(h * .18));
    c.drawRRect(glass, p(Colors.white));
    // Eyes.
    for (final x in [.4, .6]) {
      c.drawCircle(Offset(w * x, h * .27), h * .09, p(const Color(0xFF1F2B30)));
      c.drawCircle(Offset(w * x + h * .025, h * .245), h * .03, p(Colors.white));
    }
    // Smile.
    final smile = Path()
      ..moveTo(w * .42, h * .6)
      ..quadraticBezierTo(w * .5, h * (cheer ? .78 : .7), w * .58, h * .6);
    c.drawPath(
      smile,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * .05
        ..strokeCap = StrokeCap.round,
    );
    // Headlights.
    c.drawCircle(Offset(w * .16, h * .6), h * .06, p(Duo.yellow));
    c.drawCircle(Offset(w * .84, h * .6), h * .06, p(Duo.yellow));
  }

  @override
  bool shouldRepaint(_MopiPainter old) => old.cheer != cheer;
}

/// Mascot with a speech bubble.
class MascotSays extends StatelessWidget {
  const MascotSays(this.text, {super.key, this.cheer = false});
  final String text;
  final bool cheer;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Mascot(size: 92, cheer: cheer),
      const SizedBox(width: 6),
      Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Duo.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Duo.line, width: 2),
          ),
          child: Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.3)),
        ),
      ),
    ],
  );
}

/// A centred panel used for briefings and results.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.title, required this.children, this.accent = Duo.blue, this.maxWidth = 460});
  final String title;
  final List<Widget> children;
  final Color accent;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Container(
    color: Colors.black54,
    alignment: Alignment.center,
    padding: const EdgeInsets.all(16),
    child: SingleChildScrollView(
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
        decoration: BoxDecoration(
          color: Duo.card,
          borderRadius: BorderRadius.circular(24),
          border: Border(
            top: BorderSide(color: accent, width: 2),
            left: BorderSide(color: accent, width: 2),
            right: BorderSide(color: accent, width: 2),
            bottom: BorderSide(color: accent, width: 6),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: accent),
            ),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    ),
  );
}

class WideButton extends StatelessWidget {
  const WideButton(this.label, this.icon, this.onTap, {super.key, this.tonal = false});
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool tonal;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: ChunkyButton(
      onTap: onTap,
      outlined: tonal,
      color: tonal ? Duo.blue : Duo.green,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Icon(icon, size: 22), const SizedBox(width: 8), Flexible(child: Text(label.toUpperCase(), overflow: TextOverflow.ellipsis))],
      ),
    ),
  );
}

class Bullet extends StatelessWidget {
  const Bullet(this.text, {super.key, this.icon = Icons.chevron_right, this.color});
  final String text;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color ?? Colors.white60),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text, style: TextStyle(color: color ?? Colors.white, height: 1.3)),
        ),
      ],
    ),
  );
}

/// The Mopila logo (the taxi), rounded like the app icon.
class MopilaLogo extends StatelessWidget {
  const MopilaLogo({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.24),
    child: Image.asset('assets/mopila.png', width: size, height: size, filterQuality: FilterQuality.medium),
  );
}
