import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../services/auth.dart';
import '../services/web_env/web_env.dart';
import 'city_art.dart';
import 'common.dart';
import '../services/sound/sound.dart';
import 'screen_music.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

/// Sign-in: a Google account only, after accepting the terms of use.
class _LoginPageState extends State<LoginPage> {
  bool _agree = AppState.instance.termsAccepted;
  String? _error;

  AuthService get auth => AuthService.instance;

  @override
  void initState() {
    super.initState();
    // Error from a Google redirect sign-in that just came back.
    _error = auth.pendingError;
    auth.pendingError = null;
  }

  Future<void> _google() async {
    if (!_agree) return;
    // The terms are accepted before leaving for Google's sign-in page (a
    // redirect may reload the app).
    auth.acceptTerms();
    if (auth.signedIn) return;
    final err = await auth.google();
    if (mounted) setState(() => _error = err);
  }

  Widget _spinner([Color color = Colors.white]) => SizedBox(
    width: 22,
    height: 22,
    child: CircularProgressIndicator(strokeWidth: 2.4, color: color),
  );

  @override
  Widget build(BuildContext context) => ScreenMusic(MusicTrack.mainMenu, child: ListenableBuilder(
    listenable: Listenable.merge([auth, app]),
    builder: (context, _) {
      final online = auth.available;
      final googleBusy = auth.busyWith == 'google';
      final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      );
      return Scaffold(
        backgroundColor: const Color(0xFF0B0F1A),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Hero.
                      ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: SizedBox(
                          height: 250,
                          child: Stack(
                            children: [
                              const Positioned.fill(child: CityArt()),
                              const Positioned.fill(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Color(0xAA000000),
                                        Color(0x00000000),
                                        Color(0x00000000),
                                        Color(0xCC0B0F1A),
                                      ],
                                      stops: [0, .4, .6, 1],
                                    ),
                                  ),
                                ),
                              ),
                              const Positioned(
                                top: 12,
                                left: 14,
                                child: CongoFlag(width: 40),
                              ),
                              const Positioned(
                                top: 6,
                                right: 8,
                                child: LangSwitch(),
                              ),
                              Positioned(
                                left: 16,
                                right: 16,
                                top: 52,
                                child: Column(
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          child: Image.asset(
                                            'assets/mopila.png',
                                            width: 54,
                                            height: 54,
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        const Text(
                                          'Mopila',
                                          style: TextStyle(
                                            fontSize: 44,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 1,
                                            shadows: [
                                              Shadow(
                                                color: Colors.black87,
                                                blurRadius: 12,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    Container(
                                      margin: const EdgeInsets.only(top: 4),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black54,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        app.tr(
                                          'Ton permis de conduire, au Congo.',
                                          'Your driving licence, in Congo.',
                                        ),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (!online)
                        _Notice(
                          app.tr(
                            'Connexion indisponible pour le moment (vérifie ta connexion Internet). Un compte Google est nécessaire pour jouer.',
                            'Sign-in is unavailable right now (check your Internet connection). A Google account is needed to play.',
                          ),
                          color: Colors.amber,
                          icon: Icons.cloud_off,
                        ),
                      // Facebook, TikTok… built-in browsers: Google refuses.
                      if (isInAppBrowser) ...[
                        _Notice(
                          app.tr(
                            'Tu es dans le navigateur d\'une application (Facebook, TikTok…) : Google y refuse la connexion. Ouvre Mopila dans Chrome ou Safari (menu ⋮ puis « Ouvrir dans le navigateur »).',
                            'You are in an app\'s built-in browser (Facebook, TikTok…): Google refuses to sign in there. Open Mopila in Chrome or Safari (⋮ menu, then "Open in browser").',
                          ),
                          color: Colors.amber,
                          icon: Icons.open_in_browser,
                        ),
                        if (isAndroidWeb)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: OutlinedButton.icon(
                              onPressed: openInChrome,
                              icon: const Icon(Icons.open_in_new),
                              label: Text(app.tr('Ouvrir dans Chrome', 'Open in Chrome')),
                            ),
                          ),
                      ],
                      if (_error != null)
                        _Notice(
                          _error!,
                          color: Colors.redAccent,
                          icon: Icons.error_outline,
                        ),
                      // Terms of use, to accept before playing.
                      Container(
                        padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF131A2B),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _agree ? Duo.green : Colors.white24,
                          ),
                        ),
                        child: Row(
                          children: [
                            Checkbox(
                              value: _agree,
                              activeColor: Duo.green,
                              onChanged: (v) =>
                                  setState(() => _agree = v ?? false),
                            ),
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() => _agree = !_agree),
                                child: Text(
                                  app.tr(
                                    "J'ai lu et j'accepte les conditions d'utilisation et la politique de confidentialité.",
                                    'I have read and accept the terms of use and the privacy policy.',
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => showTerms(context),
                              child: Text(app.tr('Lire', 'Read')),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      // Google, the only way in.
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF1F1F1F),
                          disabledBackgroundColor: Colors.white24,
                          disabledForegroundColor: Colors.white60,
                          minimumSize: const Size.fromHeight(56),
                          shape: shape,
                        ),
                        onPressed: online && !auth.busy && _agree
                            ? _google
                            : null,
                        child: googleBusy
                            ? _spinner(brandBlue)
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const _GoogleG(),
                                  const SizedBox(width: 12),
                                  Text(
                                    auth.signedIn
                                        ? app.tr('Commencer', 'Start')
                                        : app.tr(
                                            'Continuer avec Google',
                                            'Continue with Google',
                                          ),
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _agree
                            ? app.tr(
                                'Ton compte Google garde ta progression en ligne et ta place au classement.',
                                'Your Google account keeps your progress online and your place on the leaderboard.',
                              )
                            : app.tr(
                                'Accepte les conditions pour continuer.',
                                'Accept the terms to continue.',
                              ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _agree ? Colors.white70 : Colors.amber,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  ));
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {required this.color, required this.icon});
  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: color.withValues(alpha: .45)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: TextStyle(color: color, height: 1.3)),
        ),
      ],
    ),
  );
}

/// The four-colour Google "G", drawn in code.
class _GoogleG extends StatelessWidget {
  const _GoogleG();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 22,
    height: 22,
    child: CustomPaint(painter: _GPainter()),
  );
}

class _GPainter extends CustomPainter {
  const _GPainter();

  @override
  void paint(Canvas c, Size s) {
    final sw = s.width * 0.22;
    final r = Rect.fromLTWH(sw / 2, sw / 2, s.width - sw, s.height - sw);
    Paint arc(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw;
    const d = 3.14159265 / 180;
    c.drawArc(
      r,
      -40 * d,
      -100 * d,
      false,
      arc(const Color(0xFFEA4335)),
    ); // red, top
    c.drawArc(
      r,
      -140 * d,
      -90 * d,
      false,
      arc(const Color(0xFFFBBC05)),
    ); // yellow, left
    c.drawArc(
      r,
      130 * d,
      -100 * d,
      false,
      arc(const Color(0xFF34A853)),
    ); // green, bottom
    c.drawArc(
      r,
      30 * d,
      -30 * d,
      false,
      arc(const Color(0xFF4285F4)),
    ); // blue, right
    c.drawRect(
      Rect.fromLTWH(
        s.width / 2,
        s.height / 2 - sw / 2,
        s.width / 2 - sw * 0.1,
        sw,
      ),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(_GPainter old) => false;
}

/// The terms of use and privacy policy, in a sheet.
Future<void> showTerms(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: const Color(0xFF131A2B),
  builder: (context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.8,
    builder: (context, scroll) => ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Text(
          app.tr("Conditions d'utilisation", 'Terms of use'),
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 12),
        for (final (t, b) in _terms)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  app.t(t),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  app.t(b),
                  style: const TextStyle(color: Colors.white70, height: 1.4),
                ),
              ],
            ),
          ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(app.tr('Fermer', 'Close')),
        ),
      ],
    ),
  ),
);

const _terms = <(L, L)>[
  (
    L('1. Le jeu', '1. The game'),
    L(
      "Mopila aide à apprendre le code de la route et la conduite au Congo. C'est un entraînement : il ne remplace pas les cours d'une auto-école agréée ni l'examen officiel du permis.",
      'Mopila helps you learn the highway code and driving in Congo. It is practice: it does not replace lessons at an approved driving school or the official licence test.',
    ),
  ),
  (
    L('2. Ton compte', '2. Your account'),
    L(
      'Tu te connectes avec ton compte Google. Tu es responsable de son usage. Ton pseudo est visible au classement ; choisis un pseudo correct.',
      'You sign in with your Google account and are responsible for its use. Your nickname is shown on the leaderboard; pick a decent one.',
    ),
  ),
  (
    L('3. Tes données', '3. Your data'),
    L(
      'Nous gardons ta progression (XP, badges, résultats) et ton pseudo pour sauvegarder ta partie et établir les classements. Ton adresse e-mail n\'est jamais affichée aux autres joueurs. Tu peux demander la suppression de ton compte à tout moment.',
      'We keep your progress (XP, badges, results) and nickname to save your game and build the leaderboards. Your email is never shown to other players. You can ask for your account to be deleted at any time.',
    ),
  ),
  (
    L('4. Publicités des joueurs', '4. Player ads'),
    L(
      "Les annonces publiées sur les panneaux sont vérifiées par un modérateur. Toute annonce trompeuse, illégale ou offensante est refusée et peut entraîner la suspension du compte.",
      'Ads put on the billboards are checked by a moderator. Misleading, illegal or offensive ads are refused and may get the account suspended.',
    ),
  ),
  (
    L('5. Formules Gratuit et Pro', '5. Free and Pro plans'),
    L(
      'La formule Gratuit donne accès à tout le jeu. La formule Pro ajoute des avantages (XP bonus, séries ouvertes, peintures exclusives). Les avantages peuvent évoluer.',
      'The Free plan gives access to the whole game. The Pro plan adds advantages (bonus XP, open series, exclusive paints). Advantages may change.',
    ),
  ),
  (
    L('6. Bonne conduite', '6. Fair play'),
    L(
      'Pas de triche, pas de comportement abusif envers les autres joueurs. Sur la vraie route, respecte toujours le code et les autres usagers.',
      'No cheating and no abuse of other players. On the real road, always follow the code and respect other road users.',
    ),
  ),
];
