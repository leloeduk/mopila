import 'package:material_ui/material_ui.dart';

import '../services/auth.dart';
import 'city_art.dart';
import 'common.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _register = false, _hide = true, _withEmail = false;
  String? _error, _info;

  AuthService get auth => AuthService.instance;

  @override
  void initState() {
    super.initState();
    // Error from a Google redirect sign-in that just came back.
    _error = auth.pendingError;
    auth.pendingError = null;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final err = _register
        ? await auth.register(_name.text, _email.text, _password.text)
        : await auth.signIn(_email.text, _password.text);
    if (mounted) setState(() => _error = err);
  }

  Future<void> _google() async {
    final err = await auth.google();
    if (mounted) setState(() => _error = err);
  }

  Future<void> _reset() async {
    if (_email.text.trim().isEmpty) {
      setState(() => _error = app.tr('Écris ton e-mail d\'abord.', 'Type your email first.'));
      return;
    }
    final err = await auth.resetPassword(_email.text);
    if (mounted) {
      setState(() {
        _error = err;
        _info = err == null ? app.tr('E-mail de réinitialisation envoyé.', 'Reset email sent.') : null;
      });
    }
  }

  InputDecoration _field(String label, IconData icon, {Widget? suffix}) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon),
    suffixIcon: suffix,
    filled: true,
    fillColor: const Color(0xFF131A2B),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: Colors.white.withValues(alpha: .08)),
    ),
  );

  Widget _spinner([Color color = Colors.white]) =>
      SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: color));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([auth, app]),
    builder: (context, _) {
      final online = auth.available;
      final googleBusy = auth.busyWith == 'google', emailBusy = auth.busyWith == 'email';
      final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
      return Scaffold(
        backgroundColor: const Color(0xFF0B0F1A),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Form(
                  key: _form,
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
                              const Positioned(top: 12, left: 14, child: CongoFlag(width: 40)),
                              const Positioned(top: 6, right: 8, child: LangSwitch()),
                              Positioned(
                                left: 16,
                                right: 16,
                                top: 52,
                                child: Column(
                                  children: [
                                    const Text(
                                      'Mopila',
                                      style: TextStyle(
                                        fontSize: 44,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 1,
                                        shadows: [Shadow(color: Colors.black87, blurRadius: 12)],
                                      ),
                                    ),
                                    Container(
                                      margin: const EdgeInsets.only(top: 4),
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                                      child: Text(
                                        app.tr(
                                          'Ton permis, au Congo et en RDC.',
                                          'Your licence, in Congo and the DRC.',
                                        ),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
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
                            'Connexion en ligne indisponible pour le moment. Joue sans compte : ta progression reste sur cet appareil.',
                            'Online sign-in is unavailable right now. Play without an account: progress stays on this device.',
                          ),
                          color: Colors.amber,
                          icon: Icons.cloud_off,
                        ),
                      if (_error != null) _Notice(_error!, color: Colors.redAccent, icon: Icons.error_outline),
                      if (_info != null) _Notice(_info!, color: Colors.greenAccent, icon: Icons.check_circle_outline),
                      // Google.
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF1F1F1F),
                          disabledBackgroundColor: Colors.white24,
                          minimumSize: const Size.fromHeight(56),
                          shape: shape,
                        ),
                        onPressed: online && !auth.busy ? _google : null,
                        child: googleBusy
                            ? _spinner(brandBlue)
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const _GoogleG(),
                                  const SizedBox(width: 12),
                                  Text(
                                    app.tr('Continuer avec Google', 'Continue with Google'),
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                      ),
                      const SizedBox(height: 10),
                      // Guest.
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(56),
                          shape: shape,
                          backgroundColor: Duo.green,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: auth.busy ? null : auth.continueAsGuest,
                        icon: const Icon(Icons.sports_esports),
                        label: Text(
                          app.tr('Jouer sans compte', 'Play without an account'),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        app.tr(
                          'Avec un compte : progression sauvegardée en ligne et place au classement.',
                          'With an account: progress saved online and a place on the leaderboard.',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white54, fontSize: 12.5),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Expanded(child: Divider()),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              app.tr('ou avec ton e-mail', 'or with your email'),
                              style: const TextStyle(color: Colors.white38, fontSize: 12.5),
                            ),
                          ),
                          const Expanded(child: Divider()),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (!_withEmail)
                        TextButton.icon(
                          onPressed: online ? () => setState(() => _withEmail = true) : null,
                          icon: const Icon(Icons.mail_outline),
                          label: Text(app.tr('Se connecter avec un e-mail', 'Sign in with email')),
                        )
                      else ...[
                        const SizedBox(height: 8),
                        if (_register) ...[
                          TextFormField(
                            controller: _name,
                            enabled: online,
                            textInputAction: TextInputAction.next,
                            decoration: _field(
                              app.tr('Pseudo (affiché au classement)', 'Nickname (shown on the leaderboard)'),
                              Icons.person,
                            ),
                            maxLength: 24,
                            validator: (v) => (v ?? '').trim().length < 2
                                ? app.tr('2 caractères minimum', '2 characters minimum')
                                : null,
                          ),
                          const SizedBox(height: 4),
                        ],
                        TextFormField(
                          controller: _email,
                          enabled: online,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.email],
                          decoration: _field(app.tr('E-mail', 'Email'), Icons.alternate_email),
                          validator: (v) => (v ?? '').contains('@') ? null : app.tr('E-mail invalide', 'Invalid email'),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _password,
                          enabled: online,
                          obscureText: _hide,
                          autofillHints: const [AutofillHints.password],
                          onFieldSubmitted: (_) => _submit(),
                          decoration: _field(
                            app.tr('Mot de passe', 'Password'),
                            Icons.lock_outline,
                            suffix: IconButton(
                              icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                              onPressed: () => setState(() => _hide = !_hide),
                            ),
                          ),
                          validator: (v) =>
                              (v ?? '').length < 6 ? app.tr('6 caractères minimum', '6 characters minimum') : null,
                        ),
                        const SizedBox(height: 14),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: brandBlue,
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(54),
                            shape: shape,
                          ),
                          onPressed: online && !auth.busy ? _submit : null,
                          child: emailBusy
                              ? _spinner()
                              : Text(
                                  _register
                                      ? app.tr('Créer mon compte', 'Create my account')
                                      : app.tr('Se connecter', 'Sign in'),
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                ),
                        ),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            TextButton(
                              onPressed: online
                                  ? () => setState(() {
                                      _register = !_register;
                                      _error = null;
                                    })
                                  : null,
                              child: Text(
                                _register
                                    ? app.tr('J\'ai déjà un compte', 'I already have an account')
                                    : app.tr('Créer un compte', 'Create an account'),
                              ),
                            ),
                            if (!_register)
                              TextButton(
                                onPressed: online ? _reset : null,
                                child: Text(app.tr('Mot de passe oublié ?', 'Forgot password?')),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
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
  Widget build(BuildContext context) => const SizedBox(width: 22, height: 22, child: CustomPaint(painter: _GPainter()));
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
    c.drawArc(r, -40 * d, -100 * d, false, arc(const Color(0xFFEA4335))); // red, top
    c.drawArc(r, -140 * d, -90 * d, false, arc(const Color(0xFFFBBC05))); // yellow, left
    c.drawArc(r, 130 * d, -100 * d, false, arc(const Color(0xFF34A853))); // green, bottom
    c.drawArc(r, 30 * d, -30 * d, false, arc(const Color(0xFF4285F4))); // blue, right
    c.drawRect(
      Rect.fromLTWH(s.width / 2, s.height / 2 - sw / 2, s.width / 2 - sw * 0.1, sw),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(_GPainter old) => false;
}
