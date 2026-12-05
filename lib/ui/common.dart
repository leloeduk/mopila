import 'package:material_ui/material_ui.dart';

import 'dart:math' as math;

import '../app_state.dart';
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
    builder: (context, _) => SegmentedButton<Lang>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: Lang.fr, label: Text('FR')),
        ButtonSegment(value: Lang.en, label: Text('EN')),
      ],
      selected: {app.lang},
      onSelectionChanged: (s) => app.setLang(s.first),
    ),
  );
}

/// A centred panel used for briefings and results.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.title, required this.children, this.accent = brandBlue, this.maxWidth = 460});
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
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xF5172036), Color(0xF50D1220)],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: accent.withValues(alpha: 0.55), width: 1.5),
          boxShadow: [
            BoxShadow(color: accent.withValues(alpha: .25), blurRadius: 30),
            const BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 12)),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 5,
              decoration: BoxDecoration(gradient: LinearGradient(colors: [accent, accent.withValues(alpha: .2)])),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  ...children,
                ],
              ),
            ),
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
  Widget build(BuildContext context) {
    final child = Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700));
    final style = FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(52),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: tonal
          ? FilledButton.tonalIcon(style: style, onPressed: onTap, icon: Icon(icon), label: child)
          : FilledButton.icon(style: style, onPressed: onTap, icon: Icon(icon), label: child),
    );
  }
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
