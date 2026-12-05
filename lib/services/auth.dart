import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../app_state.dart';
import '../firebase_options.dart';
import 'cloud.dart';
import 'web_env/web_env.dart';

/// Sign-in with Firebase (email/password and Google). When Firebase is not
/// configured the app keeps working with a local guest profile.
class AuthService extends ChangeNotifier {
  AuthService._();
  static final AuthService instance = AuthService._();

  /// Firebase initialised: online accounts are available.
  bool available = false;
  User? user;
  bool busy = false;
  StreamSubscription<User?>? _sub;

  bool get signedIn => user != null;

  /// The login screen was answered (signed in, or "continue as guest").
  bool get decided => signedIn || AppState.instance.flag('guest_chosen');

  /// Error from a redirect sign-in that came back to the app, to show once.
  String? pendingError;

  /// What is running: 'google' or 'email' (spinner on the right button).
  String? busyWith;

  /// On iOS (Safari / installed PWA) sign-in uses a redirect, which only
  /// works same-origin because WebKit blocks third-party storage: auth then
  /// runs on the app's own Firebase Hosting domain. Elsewhere the default
  /// `*.firebaseapp.com` domain is kept (popup sign-in, no extra setup).
  FirebaseOptions get _options {
    final o = DefaultFirebaseOptions.currentPlatform;
    if (!kIsWeb || !isIosWeb) return o;
    final host = Uri.base.host;
    final hosted = host == '${o.projectId}.web.app' || host == '${o.projectId}.firebaseapp.com';
    return hosted ? o.copyWith(authDomain: host) : o;
  }

  Future<void> init() async {
    try {
      await Firebase.initializeApp(options: _options);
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
    if (user != null) await _onSignedIn(user!);
    _sub = auth.authStateChanges().listen((u) async {
      if (u?.uid == user?.uid) return;
      user = u;
      if (u != null) {
        await _onSignedIn(u);
      } else {
        CloudSync.instance.stop();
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
  }

  /// Runs [action]; returns an error message to show, or null on success.
  Future<String?> _run(Future<void> Function() action, [String tag = 'email']) async {
    if (busy) return null;
    busy = true;
    busyWith = tag;
    notifyListeners();
    try {
      await action();
      return null;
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
    await FirebaseAuth.instance.signInWithEmailAndPassword(email: email.trim(), password: password);
  });

  Future<String?> register(String name, String email, String password) => _run(() async {
    final c = await FirebaseAuth.instance.createUserWithEmailAndPassword(email: email.trim(), password: password);
    await c.user?.updateDisplayName(name.trim());
    AppState.instance.setName(name);
  });

  Future<String?> google() => _run(() async {
    final p = GoogleAuthProvider()
      ..addScope('email')
      ..setCustomParameters({'prompt': 'select_account'});
    final auth = FirebaseAuth.instance;
    if (!kIsWeb) {
      // Android (and iOS if built natively): Google account picker in a
      // secure browser tab, handled by the Firebase SDK.
      await auth.signInWithProvider(p);
      return;
    }
    // iOS: popups are unreliable (and never return in an installed PWA).
    if (isIosWeb) {
      await auth.signInWithRedirect(p);
      return;
    }
    try {
      await auth.signInWithPopup(p);
    } on FirebaseAuthException catch (e) {
      // Popup blocked or unsupported (in-app browsers, some PWAs): redirect.
      if (e.code == 'popup-blocked' || e.code == 'operation-not-supported-in-this-environment') {
        await auth.signInWithRedirect(p);
      } else {
        rethrow;
      }
    }
  }, 'google');

  Future<String?> resetPassword(String email) => _run(() async {
    await FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());
  });

  void continueAsGuest() {
    AppState.instance.setFlag('guest_chosen', true);
    notifyListeners();
  }

  Future<void> signOut() async {
    AppState.instance.setFlag('guest_chosen', false);
    if (available) await FirebaseAuth.instance.signOut();
    notifyListeners();
  }

  /// Shows the login screen again (from a guest session).
  void showLogin() {
    AppState.instance.setFlag('guest_chosen', false);
    notifyListeners();
  }

  String _message(String code) {
    final a = AppState.instance;
    return switch (code) {
      'invalid-email' => a.tr('Adresse e-mail invalide.', 'Invalid email address.'),
      'user-not-found' || 'wrong-password' || 'invalid-credential' =>
        a.tr('E-mail ou mot de passe incorrect.', 'Wrong email or password.'),
      'email-already-in-use' => a.tr('Un compte existe déjà avec cet e-mail.', 'An account already uses this email.'),
      'weak-password' => a.tr('Mot de passe trop faible (6 caractères minimum).', 'Password too weak (6 characters minimum).'),
      'network-request-failed' => a.tr('Pas de connexion Internet.', 'No Internet connection.'),
      'popup-closed-by-user' || 'cancelled-popup-request' => a.tr('Connexion annulée.', 'Sign-in cancelled.'),
      'operation-not-allowed' || 'configuration-not-found' || 'admin-restricted-operation' => a.tr(
        "La connexion en ligne n'est pas encore activée sur le serveur. Joue sans compte en attendant : ta progression sera reprise.",
        'Online sign-in is not enabled on the server yet. Play without an account for now: your progress will carry over.'),
      'internal-error' => a.tr('Le serveur de connexion ne répond pas correctement. Réessaie.', 'The sign-in server failed. Try again.'),
      'unauthorized-domain' => a.tr('Ce site n\'est pas autorisé pour la connexion.', 'This site is not authorised for sign-in.'),
      'web-context-canceled' || 'canceled' => a.tr('Connexion annulée.', 'Sign-in cancelled.'),
      'too-many-requests' => a.tr('Trop d\'essais, réessaie plus tard.', 'Too many attempts, try later.'),
      _ => a.tr('Connexion impossible ($code).', 'Could not sign in ($code).'),
    };
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
