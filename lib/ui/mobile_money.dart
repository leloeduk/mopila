import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/payments.dart';
import 'common.dart';

/// "12 000 FCFA".
String fcfa(int v) {
  final s = v.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return '$b FCFA';
}

/// Mobile Money payment (MTN / Airtel through OpenPay): operator, number,
/// PAY button, then follows the order until it is paid, refused or late.
/// [start] sends the request and returns the order id.
class MobileMoneyForm extends StatefulWidget {
  const MobileMoneyForm({super.key, required this.amount, required this.start, this.onPaid, this.paidText});
  final int amount;
  final Future<String> Function(String phone, String provider) start;
  final VoidCallback? onPaid;
  final String? paidText;

  @override
  State<MobileMoneyForm> createState() => _MobileMoneyFormState();
}

class _MobileMoneyFormState extends State<MobileMoneyForm> {
  String _provider = 'MTN';
  final _phone = TextEditingController();
  String? _error;

  /// null: filling in; 'starting', 'pending', 'paid', 'failed', 'timeout'.
  String? _state;
  StreamSubscription<String>? _sub;

  @override
  void dispose() {
    _sub?.cancel();
    _phone.dispose();
    super.dispose();
  }

  String _local() {
    final d = _phone.text.replaceAll(RegExp(r'\D'), '');
    return d.startsWith('242') ? d.substring(3) : d;
  }

  void _onPhone(String _) {
    final local = _local();
    // 06… is MTN, 05… and 04… are Airtel: pick the operator for the player.
    if (local.startsWith('06')) setState(() => _provider = 'MTN');
    if (local.startsWith('05') || local.startsWith('04')) setState(() => _provider = 'AIRTEL');
  }

  Future<void> _pay() async {
    final local = _local();
    if (!RegExp(r'^0[4-6]\d{7}$').hasMatch(local)) {
      setState(() => _error = app.tr('Numéro à 9 chiffres : 06 XXX XX XX ou 05 XXX XX XX.', '9-digit number: 06 XXX XX XX or 05 XXX XX XX.'));
      return;
    }
    setState(() {
      _error = null;
      _state = 'starting';
    });
    try {
      final id = await widget.start(local, _provider);
      if (!mounted) return;
      setState(() => _state = 'pending');
      _sub = PaymentService.instance.follow(id).listen((s) {
        if (!mounted || s == 'pending') return;
        setState(() => _state = s);
        if (s == 'paid') widget.onPaid?.call();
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
    if (_state == 'starting' || _state == 'pending' || _state == 'paid') return _progress();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                : app.tr('Pas de réponse à temps. Si tu as validé, ce sera activé de lui-même.',
                    'No answer in time. If you approved it, it will turn on by itself.'),
            style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.w700),
          ),
        ],
        const SizedBox(height: 12),
        ChunkyButton(
          height: 52,
          color: Duo.green,
          onTap: _pay,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('${app.tr('PAYER', 'PAY')} ${fcfa(widget.amount)}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          app.tr('Tu recevras une demande de validation sur ton téléphone. Paiement sécurisé par OpenPay.',
              'You will get an approval request on your phone. Payment secured by OpenPay.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white60, fontSize: 12),
        ),
      ],
    );
  }

  Widget _progress() {
    final paid = _state == 'paid';
    return Column(
      children: [
        if (paid)
          const Icon(Icons.verified_rounded, color: Duo.green, size: 54)
        else
          const SizedBox(width: 44, height: 44, child: CircularProgressIndicator(strokeWidth: 4)),
        const SizedBox(height: 12),
        Text(
          paid
              ? (widget.paidText ?? app.tr('Merci ! Paiement reçu.', 'Thank you! Payment received.'))
              : _state == 'starting'
              ? app.tr('Envoi de la demande…', 'Sending the request…')
              : app.tr('Valide le paiement sur ton téléphone ($_provider), avec ton code secret.', 'Approve the payment on your phone ($_provider) with your PIN.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15.5),
        ),
      ],
    );
  }
}
