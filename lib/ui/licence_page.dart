import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../services/web_env/web_env.dart';
import 'common.dart';

/// The certificate delivered once the three steps are passed (code,
/// plateau, city exam): a licence-style card with the driver's name, the
/// date, a number and the scores, which can be saved as an image.
///
/// It is the Mopila driving school's certificate of success, a game
/// document: it says so on its face and is no official licence.
class LicencePage extends StatefulWidget {
  const LicencePage({super.key});

  @override
  State<LicencePage> createState() => _LicencePageState();
}

class _LicencePageState extends State<LicencePage> {
  final _key = GlobalKey();

  Future<void> _save() async {
    final b = _key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (b == null) return;
    final img = await b.toImage(pixelRatio: 3);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) return;
    final ok = await downloadFile(png.buffer.asUint8List(), 'certificat_permis_mopila.png', 'image/png');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? app.tr('Certificat enregistré dans tes téléchargements.', 'Certificate saved to your downloads.')
          : app.tr('Fais une capture d\'écran pour le garder.', 'Take a screenshot to keep it.')),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final a = app;
    return Scaffold(
      backgroundColor: Duo.bg,
      appBar: AppBar(title: Text(a.tr('Mon permis', 'My licence'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: RepaintBoundary(key: _key, child: const LicenceCard()),
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                children: [
                  WideButton(a.tr('Télécharger le certificat', 'Download the certificate'), Icons.download, _save),
                  const SizedBox(height: 8),
                  Text(
                    a.tr('Continue à conduire en ville, en moto, en bus ou en poids lourd pour gagner de l\'expérience.',
                        'Keep driving in the city, by motorbike, bus or lorry to gain experience.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Duo.sub),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The certificate card itself (also shown on the result screen).
class LicenceCard extends StatelessWidget {
  const LicenceCard({super.key});

  @override
  Widget build(BuildContext context) {
    final a = app;
    final d = a.licenceDate;
    String two(int n) => n.toString().padLeft(2, '0');
    final date = '${two(d.day)}/${two(d.month)}/${d.year}';
    final name = a.profile.name.isEmpty ? a.tr('Élève conducteur', 'Learner driver') : a.profile.name;
    const ink = Color(0xFF1C2B3A);
    const label = TextStyle(fontSize: 10, color: Color(0xFF5C6B7A), fontWeight: FontWeight.w700, letterSpacing: 0.6);
    const value = TextStyle(fontSize: 15, color: ink, fontWeight: FontWeight.w900);
    Widget field(String l, String v) => Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(l.toUpperCase(), style: label), Text(v, style: value)]),
    );
    Widget score(String l, String v) => Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .7), borderRadius: BorderRadius.circular(8)),
        child: Column(children: [
          Text(v, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Duo.green)),
          Text(l, style: label),
        ]),
      ),
    );
    return AspectRatio(
      aspectRatio: 0.72,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF3F7EC), Color(0xFFE3F1F7), Color(0xFFF7EFE0)],
          ),
          border: Border.all(color: const Color(0xFFB9C7A2), width: 2),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 18, offset: Offset(0, 8))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // Guilloche-like waves in the background.
            Positioned.fill(child: CustomPaint(painter: _Waves())),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  color: Duo.green,
                  child: Row(
                    children: [
                      CountryFlag(a.country, width: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(a.tr('CERTIFICAT DE RÉUSSITE', 'CERTIFICATE OF SUCCESS'),
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16, letterSpacing: 0.5)),
                            Text(a.tr('Permis de conduire · catégorie B', 'Driving licence · category B'),
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
                        child: const Text('B', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 22, color: Duo.green)),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Photo frame with the driver's initial.
                            Container(
                              width: 86,
                              height: 104,
                              decoration: BoxDecoration(
                                color: const Color(0xFFCFD8DC),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.white, width: 3),
                              ),
                              alignment: Alignment.center,
                              child: Text(name.characters.first.toUpperCase(),
                                  style: const TextStyle(fontSize: 46, fontWeight: FontWeight.w900, color: Color(0xFF546E7A))),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  field(a.tr('Titulaire', 'Holder'), name),
                                  field(a.tr('Délivré le', 'Issued on'), date),
                                  field(a.tr('N° de certificat', 'Certificate no.'), a.licenceNumber),
                                  field(a.tr('Pays', 'Country'), a.t(a.country.name)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(a.tr('ÉPREUVES VALIDÉES', 'TESTS PASSED'), style: label),
                        const SizedBox(height: 5),
                        Row(children: [
                          score(a.tr('Code', 'Theory'), '${a.best[Stage.code]}'),
                          score(a.tr('Plateau', 'Yard'), '${a.best[Stage.plateau]}'),
                          score(a.tr('Examen', 'Road test'), '${a.best[Stage.city]}/100'),
                        ]),
                        const Spacer(),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(a.tr('L\'inspecteur Mopila', 'The Mopila examiner'), style: label),
                                  const Text('Mopi', style: TextStyle(fontSize: 22, fontStyle: FontStyle.italic, color: Color(0xFF1E4F8C), fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                            // Round seal.
                            Container(
                              width: 74,
                              height: 74,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: Duo.green.withValues(alpha: .8), width: 3),
                              ),
                              alignment: Alignment.center,
                              child: const Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.verified, color: Duo.green, size: 26),
                                  Text('MOPILA', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Duo.green, letterSpacing: 1)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 10),
                  color: const Color(0x14000000),
                  child: Text(
                    a.tr('Auto-école Mopila — certificat du jeu, sans valeur officielle',
                        'Mopila driving school — game certificate, not an official document'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 9.5, color: Color(0xFF5C6B7A)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Waves extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = const Color(0x2200A651);
    for (var i = 0; i < 26; i++) {
      final path = Path();
      final y0 = size.height * i / 22;
      path.moveTo(0, y0);
      for (double x = 0; x <= size.width; x += 8) {
        path.lineTo(x, y0 + 7 * _sin(x / 23 + i * 0.7));
      }
      canvas.drawPath(path, p);
    }
  }

  static double _sin(double x) => (x % 6.283) < 3.1416 ? _s(x % 6.283) : -_s(x % 6.283 - 3.1416);
  static double _s(double x) => 4 * x * (3.1416 - x) / (3.1416 * 3.1416);

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
