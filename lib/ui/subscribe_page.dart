import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/auth.dart';
import '../services/membership.dart';
import '../services/payments.dart';
import 'common.dart';

/// "Passer Pro": the game stays free; Pro and Auto-école give advantages.
/// Paid by mobile money (MTN / Airtel) through OpenPay.
class SubscribePage extends StatefulWidget {
  const SubscribePage({super.key});

  @override
  State<SubscribePage> createState() => _SubscribePageState();
}

class _SubscribePageState extends State<SubscribePage> {
  ProOffer _offer = proOffers.first;
  String _provider = 'MTN';
  final _phone = TextEditingController();
  String? _error;

  /// null: choosing; 'starting', 'pending', 'paid', 'failed', 'timeout'.
  String? _state;
  StreamSubscription<String>? _sub;

  @override
  void dispose() {
    _sub?.cancel();
    _phone.dispose();
    super.dispose();
  }

  void _onPhone(String v) {
    final d = v.replaceAll(RegExp(r'\D'), '');
    final local = d.startsWith('242') ? d.substring(3) : d;
    // 06… is MTN, 05… and 04… are Airtel: pick the operator for the player.
    if (local.startsWith('06')) setState(() => _provider = 'MTN');
    if (local.startsWith('05') || local.startsWith('04')) setState(() => _provider = 'AIRTEL');
  }

  Future<void> _pay() async {
    final d = _phone.text.replaceAll(RegExp(r'\D'), '');
    final local = d.startsWith('242') ? d.substring(3) : d;
    if (!RegExp(r'^0[4-6]\d{7}$').hasMatch(local)) {
      setState(() => _error = app.tr('Numéro à 9 chiffres : 06 XXX XX XX ou 05 XXX XX XX.', '9-digit number: 06 XXX XX XX or 05 XXX XX XX.'));
      return;
    }
    setState(() {
      _error = null;
      _state = 'starting';
    });
    try {
      final id = await PaymentService.instance.start(_offer, local, _provider);
      if (!mounted) return;
      setState(() => _state = 'pending');
      _sub = PaymentService.instance.follow(id).listen((s) {
        if (mounted && s != 'pending') setState(() => _state = s);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _state = null;
        _error = PaymentService.message(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = AuthService.instance.signedIn;
    return Scaffold(
      appBar: AppBar(title: Text(app.tr('Mopila Pro', 'Mopila Pro'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                app.tr(
                  'Le jeu reste gratuit. Pro et Auto-école ajoutent des avantages et font vivre Mopila.',
                  'The game stays free. Pro and Driving school add advantages and keep Mopila alive.',
                ),
                style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 1.35),
              ),
              const SizedBox(height: 10),
              ListenableBuilder(
                listenable: app,
                builder: (context, _) => app.isPro
                    ? _note(
                        Icons.verified_rounded,
                        Duo.green,
                        app.tr(
                          'Ton offre : ${app.t(app.planLabel)}'
                              '${Membership.instance.proUntil != null ? ' jusqu\'au ${_date(Membership.instance.proUntil!)}' : ''}. '
                              'Payer à nouveau prolonge la période.',
                          'Your plan: ${app.t(app.planLabel)}'
                              '${Membership.instance.proUntil != null ? ' until ${_date(Membership.instance.proUntil!)}' : ''}. '
                              'Paying again extends it.',
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(height: 6),
              for (final o in proOffers) _offerCard(o),
              const SizedBox(height: 8),
              if (_state == null || _state == 'failed' || _state == 'timeout') ...[
                if (!signedIn)
                  _note(Icons.login_rounded, Duo.yellow, app.tr('Connecte-toi avec Google pour payer.', 'Sign in with Google to pay.'))
                else
                  _payForm(),
              ] else
                _progress(),
            ],
          ),
        ),
      ),
    );
  }

  static String _date(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Widget _offerCard(ProOffer o) {
    final selected = o.id == _offer.id;
    final c = o.school ? Duo.purple : Duo.yellow;
    return GestureDetector(
      onTap: _state == 'pending' || _state == 'starting' ? null : () => setState(() => _offer = o),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF1B2D48) : Duo.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? c : Duo.line, width: selected ? 2.5 : 2),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(o.school ? Icons.school_rounded : Icons.workspace_premium_rounded, color: c, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(app.t(o.title), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16.5)),
                  const SizedBox(height: 2),
                  Text('${_fcfa(o.price)} ${app.t(o.period)}', style: TextStyle(color: c, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  for (final p in o.perks)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.check_rounded, size: 16, color: Duo.green),
                          const SizedBox(width: 6),
                          Expanded(child: Text(app.t(p), style: const TextStyle(color: Colors.white70, fontSize: 13))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (selected) Icon(Icons.radio_button_checked, color: c) else const Icon(Icons.radio_button_off, color: Colors.white38),
          ],
        ),
      ),
    );
  }

  static String _fcfa(int v) {
    final s = v.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
      b.write(s[i]);
    }
    return '$b FCFA';
  }

  Widget _payForm() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Duo.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: Duo.line, width: 2)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(app.tr('Payer par Mobile Money', 'Pay with Mobile Money'),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15.5)),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final p in const [('MTN', 'MTN MoMo', Color(0xFFFFCC00)), ('AIRTEL', 'Airtel Money', Color(0xFFE4002B))]) ...[
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _provider = p.$1),
                  child: Container(
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _provider == p.$1 ? p.$3.withValues(alpha: .18) : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _provider == p.$1 ? p.$3 : Duo.line, width: 2),
                    ),
                    child: Text(p.$2, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
              if (p.$1 == 'MTN') const SizedBox(width: 10),
            ],
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d +]')), LengthLimitingTextInputFormatter(16)],
          onChanged: _onPhone,
          style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            labelText: app.tr('Ton numéro Mobile Money', 'Your Mobile Money number'),
            hintText: '06 XXX XX XX',
            prefixText: '+242 ',
            prefixStyle: const TextStyle(color: Colors.white70, fontSize: 17),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(color: Color(0xFFFF8A80), fontWeight: FontWeight.w700)),
        ],
        if (_state == 'failed' || _state == 'timeout') ...[
          const SizedBox(height: 8),
          Text(
            _state == 'failed'
                ? app.tr('Paiement refusé ou annulé. Rien n\'a été débité.', 'Payment refused or cancelled. Nothing was charged.')
                : app.tr('Pas de réponse à temps. Si tu as validé, ton offre s\'activera d\'elle-même.',
                    'No answer in time. If you approved it, your plan will turn on by itself.'),
            style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.w700),
          ),
        ],
        const SizedBox(height: 12),
        ChunkyButton(
          height: 52,
          color: Duo.green,
          onTap: _pay,
          child: Text(
            '${app.tr('PAYER', 'PAY')} ${_fcfa(_offer.price)}',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          app.tr(
            'Tu recevras une demande de validation sur ton téléphone. Paiement sécurisé par OpenPay.',
            'You will get an approval request on your phone. Payment secured by OpenPay.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white60, fontSize: 12),
        ),
      ],
    ),
  );

  Widget _progress() {
    final paid = _state == 'paid';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Duo.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: paid ? Duo.green : Duo.line, width: 2),
      ),
      child: Column(
        children: [
          if (paid)
            const Icon(Icons.verified_rounded, color: Duo.green, size: 54)
          else
            const SizedBox(width: 44, height: 44, child: CircularProgressIndicator(strokeWidth: 4)),
          const SizedBox(height: 12),
          Text(
            paid
                ? app.tr('Merci ! Ton offre est active.', 'Thank you! Your plan is on.')
                : _state == 'starting'
                ? app.tr('Envoi de la demande…', 'Sending the request…')
                : app.tr('Valide le paiement sur ton téléphone ($_provider), avec ton code secret.',
                    'Approve the payment on your phone ($_provider) with your PIN.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15.5),
          ),
          if (paid) ...[
            const SizedBox(height: 14),
            ChunkyButton(
              height: 48,
              color: Duo.green,
              onTap: () => Navigator.of(context).pop(),
              child: Text(app.tr('JOUER', 'PLAY'), style: const TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _note(IconData icon, Color c, String text) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(14), border: Border.all(color: c)),
    child: Row(
      children: [
        Icon(icon, color: c),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
      ],
    ),
  );
}
