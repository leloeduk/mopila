import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';

import '../app_state.dart';
import 'auth.dart';
import 'membership.dart';

/// An offer the player can buy. The price shown here is only a label: the
/// server (functions/src/openpay.js) decides the amount charged.
class ProOffer {
  const ProOffer(this.id, this.title, this.price, this.period, this.perks, {this.school = false});
  final String id;
  final L title, period;
  final int price;
  final List<L> perks;
  final bool school;
}

const proOffers = [
  ProOffer(
    'pro_month',
    L('Mopila Pro', 'Mopila Pro'),
    1000,
    L('par mois', 'per month'),
    [
      L('+50 % d\'XP sur tout', '+50% XP on everything'),
      L('Toutes les séries du code ouvertes', 'Every code series open'),
      L('Peintures exclusives au garage', 'Exclusive paints in the garage'),
      L('Badge PRO dans le classement', 'PRO badge on the leaderboard'),
    ],
  ),
  ProOffer(
    'pro_year',
    L('Mopila Pro · 1 an', 'Mopila Pro · 1 year'),
    8000,
    L('par an (4 mois offerts)', 'per year (4 months free)'),
    [
      L('Tous les avantages Pro', 'All the Pro advantages'),
      L('Le prix de 8 mois pour 12', '8 months\' price for 12'),
    ],
  ),
  ProOffer(
    'ecole_month',
    L('Auto-école', 'Driving school'),
    10000,
    L('par mois', 'per month'),
    [
      L('Tous les avantages Pro', 'All the Pro advantages'),
      L('Espace auto-école : suivi des élèves', 'School space: follow your pupils'),
      L('Résultats de chaque élève (missions, notes)', 'Each pupil\'s results (missions, marks)'),
      L('Badge AUTO-ÉCOLE', 'DRIVING SCHOOL badge'),
    ],
    school: true,
  ),
  ProOffer(
    'ecole_year',
    L('Auto-école · 1 an', 'Driving school · 1 year'),
    90000,
    L('par an (3 mois offerts)', 'per year (3 months free)'),
    [
      L('Tout l\'Auto-école pendant 12 mois', 'The whole driving-school plan for 12 months'),
      L('Le prix de 9 mois pour 12', '9 months\' price for 12'),
    ],
    school: true,
  ),
];

/// Mobile money payments (OpenPay: MTN, Airtel) through the Cloud
/// Functions. The player approves on their phone; the app follows the order
/// until it is paid or failed, then reloads the plan.
class PaymentService {
  PaymentService._();
  static final PaymentService instance = PaymentService._();

  FirebaseFunctions get _fn => FirebaseFunctions.instanceFor(region: 'europe-west1');

  /// Starts the payment of [offer] from [phone]. Returns the order id.
  Future<String> start(ProOffer offer, String phone, String provider) async {
    final r = await _fn.httpsCallable('startProPayment').call<Map<String, dynamic>>({
      'planId': offer.id,
      'phone': phone,
      'provider': provider,
    });
    return r.data['orderId'] as String;
  }

  /// Pays [days] days of the ad [adId] on the road billboards (500 FCFA a
  /// day). Once paid, the server puts it on the road. Returns the order id.
  Future<String> startAd(String adId, int days, String phone, String provider) async {
    final r = await _fn.httpsCallable('startProPayment').call<Map<String, dynamic>>({
      'planId': 'ad_day',
      'adId': adId,
      'days': days,
      'phone': phone,
      'provider': provider,
    });
    return r.data['orderId'] as String;
  }

  /// 'pending', 'paid' or 'failed'.
  Future<String> check(String orderId) async {
    final r = await _fn.httpsCallable('checkProPayment').call<Map<String, dynamic>>({'orderId': orderId});
    return (r.data['status'] as String?) ?? 'pending';
  }

  /// Follows [orderId] for up to 5 minutes (the time the operator gives the
  /// player to approve). Reloads the plan once paid.
  Stream<String> follow(String orderId) async* {
    final end = DateTime.now().add(const Duration(minutes: 5, seconds: 30));
    while (DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(seconds: 5));
      String s;
      try {
        s = await check(orderId);
      } catch (_) {
        s = 'pending';
      }
      yield s;
      if (s != 'pending') {
        if (s == 'paid') {
          final uid = AuthService.instance.user?.uid;
          if (uid != null) await Membership.instance.load(uid);
        }
        return;
      }
    }
    yield 'timeout';
  }

  /// Error text for the player from a failed call.
  static String message(Object e) {
    final a = AppState.instance;
    if (e is FirebaseFunctionsException) {
      // The server's own messages (invalid number, unknown offer…) are
      // already written for the player.
      final own = e.message;
      if (own != null && own.isNotEmpty && own.toLowerCase() != e.code.toLowerCase() && e.code != 'internal') return own;
      return switch (e.code) {
        'unauthenticated' => a.tr('Connecte-toi pour payer.', 'Sign in to pay.'),
        'unavailable' || 'deadline-exceeded' => a.tr(
          'Le serveur de paiement ne répond pas. Vérifie ta connexion et réessaie.',
          'The payment server does not answer. Check your connection and try again.',
        ),
        'not-found' || 'internal' => a.tr(
          'Le paiement est momentanément indisponible. Réessaie plus tard.',
          'Payment is unavailable for now. Try again later.',
        ),
        _ => a.tr('Paiement impossible (${e.code}).', 'Payment failed (${e.code}).'),
      };
    }
    return a.tr('Paiement impossible. Vérifie ta connexion.', 'Payment failed. Check your connection.');
  }
}
