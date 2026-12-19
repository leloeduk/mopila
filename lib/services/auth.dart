import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../app_state.dart';
import '../firebase_options.dart';
import 'agences.dart';
import 'cloud.dart';
import 'membership.dart';
import 'web_env/web_env.dart';

/// Sign-in with a Google account (Firebase). Playing needs an account and
/// the terms of use accepted: there is no guest mode any more.
class AuthService extends ChangeNotifier {
  AuthService._();
  static final AuthService instance = AuthService._();

  /// Firebase initialised: online accounts are available.
  bool available = false;
  User? user;
  bool busy = false;
  StreamSubscription<User?>? _sub;

  bool get signedIn => user != null;
  bool get _supportsNativeGoogleSignIn =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// The player may enter the game: signed in with Google and the terms of
  /// use accepted.
  bool get decided => signedIn && AppState.instance.termsAccepted;

  /// Error from a redirect sign-in that came back to the app, to show once.
  String? pendingError;

  /// What is running: 'google' or 'email' (spinner on the right button).
  String? busyWith;

  /// Domains served by the app's Firebase Hosting (each one answers
  /// `/__/auth/handler`).
  static const _customDomains = ['mopila.leloeduk.com'];

  /// Phones (and installed PWAs) sign in with a redirect in the same tab: a
  /// popup opens another tab, and the phone often frees the game's tab (3D,
  /// heavy) meanwhile, so the sign-in never comes back. A redirect only
  /// works same-origin, since Chrome and Safari partition third-party
  /// storage: auth then runs on the site's own domain. Computers keep the
  /// popup on the default `*.firebaseapp.com` domain.
  bool get _redirectFlow => kIsWeb && (isMobileWeb || isIosWeb || isStandalonePwa);

  FirebaseOptions get _options {
    final o = DefaultFirebaseOptions.currentPlatform;
    if (!_redirectFlow) return o;
    final host = Uri.base.host;
    final hosted =
        host == '${o.projectId}.web.app' ||
        host == '${o.projectId}.firebaseapp.com' ||
        _customDomains.contains(host);
    return hosted ? o.copyWith(authDomain: host) : o;
  }

  Future<void> init() async {
    try {
      await Firebase.initializeApp(options: _options);
      if (_supportsNativeGoogleSignIn) {
        await GoogleSignIn.instance.initialize();
      }
      available = true;
    } catch (e) {
      debugPrint('Firebase disabled: $e');
      available = false;
      return;
    }
    final auth = FirebaseAuth.instance;
    if (kIsWeb) {
      // Coming back from a redirect sign-in: surface its error, if any.
      try {
        await auth.getRedirectResult();
      } on FirebaseAuthException catch (e) {
        pendingError = _message(e.code);
      } catch (_) {}
    }
    user = auth.currentUser;
    // Already signed in (reopening the app): show home at once and pull the
    // progress from the cloud in the background.
    if (user != null) unawaited(_onSignedIn(user!).whenComplete(notifyListeners));
    _sub = auth.authStateChanges().listen((u) async {
      if (u?.uid == user?.uid) return;
      user = u;
      if (u != null) {
        await _onSignedIn(u);
      } else {
        CloudSync.instance.stop();
        Membership.instance.clear();
        AppState.instance.switchProfile('guest');
      }
      notifyListeners();
    });
  }

  Future<void> _onSignedIn(User u) async {
    final app = AppState.instance;
    final guest = app.guestProfile;
    app.switchProfile(u.uid, name: u.displayName ?? u.email?.split('@').first);
    await CloudSync.instance.start(u.uid, carryOver: guest);
    await Membership.instance.load(u.uid);
    // Stations placed by the admins: never hold up the start for them.
    unawaited(AgenceService.instance.load());
  }

  /// Runs [action]; returns an error message to show, or null on success.
  Future<String?> _run(
    Future<void> Function() action, [
    String tag = 'email',
  ]) async {
    if (busy) return null;
    busy = true;
    busyWith = tag;
    notifyListeners();
    try {
      await action();
      return null;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return AppState.instance.tr('Connexion annulée.', 'Sign-in cancelled.');
      }
      return AppState.instance.tr(
        'La connexion Google n’a pas pu démarrer. Vérifie la configuration de l’application.',
        'Google sign-in could not start. Check the app configuration.',
      );
    } on FirebaseAuthException catch (e) {
      return _message(e.code);
    } catch (e) {
      return AppState.instance.tr('Erreur : $e', 'Error: $e');
    } finally {
      busy = false;
      busyWith = null;
      notifyListeners();
    }
  }

  Future<String?> signIn(String email, String password) => _run(() async {
    await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  });

  Future<String?> register(String name, String email, String password) =>
      _run(() async {
        final c = await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: email.trim(),
          password: password,
        );
        await c.user?.updateDisplayName(name.trim());
        AppState.instance.setName(name);
      });

  Future<String?> google() => _run(() async {
    final auth = FirebaseAuth.instance;
    final p = GoogleAuthProvider()
      ..addScope('email')
      ..setCustomParameters({'prompt': 'select_account'});
    if (_supportsNativeGoogleSignIn) {
      final googleUser = await GoogleSignIn.instance.authenticate();
      final idToken = googleUser.authentication.idToken;
      if (idToken == null) {
        throw FirebaseAuthException(code: 'internal-error');
      }
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      await auth.signInWithCredential(credential);
      return;
    }
    if (!kIsWeb) {
      await auth.signInWithProvider(p);
      return;
    }
    // Phones: redirect in the same tab (see [_redirectFlow]).
    if (_redirectFlow) {
      await auth.signInWithRedirect(p);
      return;
    }
    try {
      await auth.signInWithPopup(p);
    } on FirebaseAuthException catch (e) {
      // Popup blocked or unsupported (in-app browsers, some PWAs): redirect.
      if (e.code == 'popup-blocked' ||
          e.code == 'operation-not-supported-in-this-environment') {
        await auth.signInWithRedirect(p);
      } else {
        rethrow;
      }
    }
  }, 'google');

  Future<String?> resetPassword(String email) => _run(() async {
    await FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());
  });

  /// Accepts the terms of use (the login screen asks first).
  void acceptTerms() {
    AppState.instance.acceptTerms();
    notifyListeners();
  }

  Future<void> signOut() async {
    if (available) await FirebaseAuth.instance.signOut();
    notifyListeners();
  }

  /// Shows the login screen (signs out if needed).
  void showLogin() {
    if (signedIn) {
      signOut();
    } else {
      notifyListeners();
    }
  }

  String _message(String code) {
    final a = AppState.instance;
    return switch (code) {
      'invalid-email' => a.tr(
        'Adresse e-mail invalide.',
        'Invalid email address.',
      ),
      'user-not-found' || 'wrong-password' || 'invalid-credential' => a.tr(
        'E-mail ou mot de passe incorrect.',
        'Wrong email or password.',
      ),
      'email-already-in-use' => a.tr(
        'Un compte existe déjà avec cet e-mail.',
        'An account already uses this email.',
      ),
      'weak-password' => a.tr(
        'Mot de passe trop faible (6 caractères minimum).',
        'Password too weak (6 characters minimum).',
      ),
      'network-request-failed' => a.tr(
        'Pas de connexion Internet.',
        'No Internet connection.',
      ),
      'popup-closed-by-user' || 'cancelled-popup-request' => a.tr(
        'Connexion annulée.',
        'Sign-in cancelled.',
      ),
      'operation-not-allowed' ||
      'configuration-not-found' ||
      'admin-restricted-operation' => a.tr(
        "La connexion Google n'est pas encore activée sur le serveur. Réessaie plus tard.",
        'Google sign-in is not enabled on the server yet. Try again later.',
      ),
      'internal-error' => a.tr(
        'Le serveur de connexion ne répond pas correctement. Réessaie.',
        'The sign-in server failed. Try again.',
      ),
      'unauthorized-domain' => a.tr(
        'Ce site n\'est pas autorisé pour la connexion.',
        'This site is not authorised for sign-in.',
      ),
      'web-context-canceled' ||
      'canceled' => a.tr('Connexion annulée.', 'Sign-in cancelled.'),
      'too-many-requests' => a.tr(
        'Trop d\'essais, réessaie plus tard.',
        'Too many attempts, try later.',
      ),
      _ => a.tr('Connexion impossible ($code).', 'Could not sign in ($code).'),
    };
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
