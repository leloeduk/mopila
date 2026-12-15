import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart' show Lang;
import '../services/ads.dart';
import '../services/auth.dart';
import '../services/payments.dart';
import '../services/sound/sound.dart';
import '../world/billboards.dart';
import 'common.dart';
import 'mobile_money.dart';

/// "Ma publicité": a player puts their own ad on the billboards of the 3D
/// cities and roads (name, slogan, contact and an optional picture). It
/// costs 500 FCFA a day, paid by Mobile Money; once paid it is on the road
/// for every player until the end of the days bought. Until then only its
/// author sees it.
class AdsPage extends StatefulWidget {
  const AdsPage({super.key});

  @override
  State<AdsPage> createState() => _AdsPageState();
}

class _AdsPageState extends State<AdsPage> {
  final svc = AdService.instance;
  final _title = TextEditingController(), _line = TextEditingController(), _contact = TextEditingController();
  Uint8List? _picture;
  int _color = 0;
  bool _busy = false;
  List<UserAd>? _mine, _pending;
  bool _admin = false;

  static const _palette = [
    (0xFF1155B5, 0xFFFFFFFF),
    (0xFFD32F2F, 0xFFFFFFFF),
    (0xFF00A651, 0xFFFFFFFF),
    (0xFFFFD600, 0xFF14120A),
    (0xFF212121, 0xFFFFC107),
    (0xFF6A1B9A, 0xFFFFFFFF),
    (0xFFFFFFFF, 0xFFD32F2F),
  ];

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _line, _contact]) {
      c.addListener(() => setState(() {}));
    }
    _reload();
  }

  @override
  void dispose() {
    _title.dispose();
    _line.dispose();
    _contact.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    if (!svc.canPost) return;
    try {
      final mine = await svc.mine();
      final admin = await svc.isAdmin();
      final pending = admin ? await svc.pending() : null;
      if (!mounted) return;
      setState(() {
        _mine = mine;
        _admin = admin;
        _pending = pending;
      });
    } catch (e) {
      if (mounted) setState(() => _mine = const []);
    }
  }

  UserAd _draft() => UserAd(
    uid: AuthService.instance.user?.uid ?? '',
    title: _title.text.trim(),
    line: _line.text.trim(),
    contact: _contact.text.trim(),
    bg: _palette[_color].$1,
    fg: _palette[_color].$2,
    image: _picture,
  );

  Future<void> _pickPicture() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    setState(() => _busy = true);
    try {
      final bytes = await files.first.xFile.readAsBytes();
      final small = await AdService.preparePicture(bytes);
      if (!mounted) return;
      if (small == null) {
        _snack(app.tr('Image illisible, choisis une photo JPEG ou PNG.', 'Unreadable picture, pick a JPEG or PNG photo.'));
      }
      setState(() => _picture = small ?? _picture);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    final ad = _draft();
    if (ad.title.isEmpty || ad.contact.length < 3) {
      _snack(app.tr('Indique au moins un nom et un contact.', 'Give at least a name and a contact.'));
      return;
    }
    if ((_mine ?? const []).where((a) => a.status != 'rejected').length >= AdService.perUser) {
      _snack(app.tr('Tu as déjà ${AdService.perUser} publicités. Supprimes-en une d\'abord.',
          'You already have ${AdService.perUser} ads. Delete one first.'));
      return;
    }
    setState(() => _busy = true);
    try {
      final id = await svc.submit(ad);
      _title.clear();
      _line.clear();
      _contact.clear();
      _picture = null;
      await _reload();
      // Straight to the payment: once paid, the ad is on the road.
      final saved = (_mine ?? const <UserAd>[]).where((a) => a.id == id);
      if (mounted && saved.isNotEmpty) await _payFor(saved.first);
    } catch (e) {
      _snack(app.tr('Envoi impossible, vérifie ta connexion.', 'Could not send, check your connection.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  @override
  Widget build(BuildContext context) {
    final auth = AuthService.instance;
    return Scaffold(
      backgroundColor: const Color(0xFF0B0F1A),
      appBar: AppBar(backgroundColor: const Color(0xFF0B0F1A), title: Text(app.tr('Ma publicité', 'My ad'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([app, auth]),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            Text(
              app.tr(
                'Ta publicité sur les panneaux des villes et des routes en 3D : ton nom ou ton commerce, un slogan, ton contact et, si tu veux, une photo. '
                    '${fcfa(UserAd.pricePerDay)} par jour, payés par Mobile Money : dès le paiement reçu, ta pub est sur la route pour tous les joueurs.',
                'Your ad on the billboards of the 3D cities and roads: your name or shop, a slogan, your contact and, if you want, a photo. '
                    '${fcfa(UserAd.pricePerDay)} a day, paid by Mobile Money: as soon as it is paid, your ad is on the road for every player.',
              ),
              style: const TextStyle(color: Colors.white70, height: 1.4),
            ),
            const SizedBox(height: 16),
            if (!auth.available || !auth.signedIn) ...[
              Text(app.tr('Connecte-toi pour publier une annonce.', 'Sign in to post an ad.'), style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).popUntil((r) => r.isFirst);
                  auth.showLogin();
                },
                icon: const Icon(Icons.login),
                label: Text(app.tr('Se connecter', 'Sign in')),
              ),
            ] else ...[
              BoardPreview(Billboard.of(_draft().withDefaults(app.tr('TON NOM ICI', 'YOUR NAME HERE')))),
              const SizedBox(height: 14),
              _field(_title, app.tr('Nom / commerce', 'Name / shop'), UserAd.maxTitle, Icons.storefront),
              _field(_line, app.tr('Slogan (facultatif)', 'Slogan (optional)'), UserAd.maxLine, Icons.short_text),
              _field(_contact, app.tr('Contact (WhatsApp, téléphone ou site web)', 'Contact (WhatsApp, phone or website)'), UserAd.maxContact, Icons.phone,
                  type: TextInputType.phone),
              const SizedBox(height: 4),
              Text(app.tr('Couleur du panneau', 'Board colour'), style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                children: [
                  for (var i = 0; i < _palette.length; i++)
                    GestureDetector(
                      onTap: () => setState(() => _color = i),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: Color(_palette[i].$1),
                          shape: BoxShape.circle,
                          border: Border.all(color: i == _color ? Duo.yellow : Colors.white24, width: i == _color ? 3 : 1),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _pickPicture,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(_picture == null ? app.tr('Ajouter une image', 'Add a picture') : app.tr('Changer l\'image', 'Change picture')),
                  ),
                  if (_picture != null) ...[
                    const SizedBox(width: 8),
                    TextButton(onPressed: () => setState(() => _picture = null), child: Text(app.tr('Retirer', 'Remove'))),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Duo.green, minimumSize: const Size.fromHeight(52)),
                onPressed: _busy ? null : _submit,
                icon: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.campaign),
                label: Text(app.tr('PUBLIER MA PUB', 'POST MY AD'), style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
              const SizedBox(height: 24),
              Text(app.tr('Mes publicités', 'My ads'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              if (_mine == null)
                const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
              else if (_mine!.isEmpty)
                Text(app.tr('Aucune pour l\'instant.', 'None yet.'), style: const TextStyle(color: Colors.white54))
              else
                for (final a in _mine!) _AdTile(a, onDelete: () => _delete(a), onPay: a.status == 'rejected' ? null : () => _payFor(a)),
              if (_admin) ...[
                const SizedBox(height: 24),
                Text(app.tr('À valider (modération)', 'To review (moderation)'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                if ((_pending ?? const []).isEmpty)
                  Text(app.tr('Rien en attente.', 'Nothing waiting.'), style: const TextStyle(color: Colors.white54))
                else
                  for (final a in _pending!) _AdTile(a, onReview: (ok) => _review(a, ok)),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, int max, IconData icon, {TextInputType? type}) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: TextField(
      controller: c,
      keyboardType: type,
      maxLength: max,
      inputFormatters: [LengthLimitingTextInputFormatter(max)],
      decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon), border: const OutlineInputBorder()),
    ),
  );

  Future<void> _delete(UserAd a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(app.tr('Supprimer cette publicité ?', 'Delete this ad?')),
        content: Text(app.tr('Elle disparaîtra des panneaux.', 'It will leave the billboards.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(app.tr('Annuler', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(app.tr('Supprimer', 'Delete'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await svc.delete(a.id);
      await _reload();
    } catch (_) {
      _snack(app.tr('Suppression impossible.', 'Could not delete.'));
    }
  }

  /// Bottom sheet: how many days on the road, then Mobile Money.
  Future<void> _payFor(UserAd ad) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => _AdPaySheet(
        ad: ad,
        onPaid: () {
          Sound.instance.ui(Sfx.pass);
          svc.refresh();
          _reload();
        },
      ),
    );
    await _reload();
  }

  Future<void> _review(UserAd a, bool ok) async {
    try {
      await svc.review(a.id, ok);
      await _reload();
    } catch (_) {
      _snack(app.tr('Action impossible.', 'Could not do it.'));
    }
  }
}

extension on UserAd {
  /// The draft with a placeholder name, for the preview of an empty form.
  UserAd withDefaults(String name) => title.isNotEmpty
      ? this
      : UserAd(uid: uid, title: name, line: line, contact: contact, bg: bg, fg: fg, image: image);
}

class _AdTile extends StatelessWidget {
  const _AdTile(this.ad, {this.onDelete, this.onReview, this.onPay});
  final UserAd ad;
  final VoidCallback? onDelete, onPay;
  final void Function(bool ok)? onReview;

  @override
  Widget build(BuildContext context) {
    final until = ad.paidUntil;
    final (label, color) = switch (ad.status) {
      'rejected' => (app.tr('Refusée', 'Rejected'), Duo.red),
      'approved' when ad.live => (
        until == null ? app.tr('Sur la route', 'On the road') : app.tr('Sur la route jusqu\'au ${_date(until)}', 'On the road until ${_date(until)}'),
        Duo.green,
      ),
      'approved' => (app.tr('Terminée', 'Ended'), Duo.orange),
      _ => (app.tr('Pas encore payée', 'Not paid yet'), Duo.orange),
    };
    return Card(
      color: const Color(0xFF131A2B),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BoardPreview(Billboard.of(ad)),
            const SizedBox(height: 8),
            Row(
              children: [
                Flexible(
                  child: Chip(label: Text(label, overflow: TextOverflow.ellipsis), backgroundColor: color.withValues(alpha: 0.25), side: BorderSide(color: color)),
                ),
                const Spacer(),
                if (onPay != null)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Duo.green),
                    onPressed: onPay,
                    icon: const Icon(Icons.add_road, size: 18),
                    label: Text(ad.live ? app.tr('Prolonger', 'Extend') : app.tr('Mettre sur la route', 'Put on the road')),
                  ),
                if (onDelete != null)
                  IconButton(tooltip: app.tr('Supprimer', 'Delete'), onPressed: onDelete, icon: const Icon(Icons.delete_outline)),
                if (onReview != null) ...[
                  TextButton(onPressed: () => onReview!(false), child: Text(app.tr('Refuser', 'Reject'))),
                  FilledButton(onPressed: () => onReview!(true), child: Text(app.tr('Approuver', 'Approve'))),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _date(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// How many days on the road (500 FCFA each), then the payment.
class _AdPaySheet extends StatefulWidget {
  const _AdPaySheet({required this.ad, required this.onPaid});
  final UserAd ad;
  final VoidCallback onPaid;

  @override
  State<_AdPaySheet> createState() => _AdPaySheetState();
}

class _AdPaySheetState extends State<_AdPaySheet> {
  static const _choices = [1, 3, 7, 15, 30];
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final total = _days * UserAd.pricePerDay;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(app.tr('Mettre ma pub sur la route', 'Put my ad on the road'),
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Colors.white)),
            const SizedBox(height: 4),
            Text(
              app.tr('${fcfa(UserAd.pricePerDay)} par jour. Ta pub apparaît sur les panneaux des villes et des routes dès le paiement reçu.',
                  '${fcfa(UserAd.pricePerDay)} a day. Your ad shows on the city and road billboards as soon as it is paid.'),
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final d in _choices)
                  ChoiceChip(
                    label: Text(d == 1 ? app.tr('1 jour', '1 day') : app.tr('$d jours', '$d days')),
                    selected: _days == d,
                    onSelected: (_) => setState(() => _days = d),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(app.tr('Total : ${fcfa(total)}', 'Total: ${fcfa(total)}'),
                style: const TextStyle(color: Duo.yellow, fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            MobileMoneyForm(
              key: ValueKey(_days),
              amount: total,
              start: (phone, provider) => PaymentService.instance.startAd(widget.ad.id, _days, phone, provider),
              onPaid: widget.onPaid,
              paidText: app.tr('Merci ! Ta pub est sur la route.', 'Thank you! Your ad is on the road.'),
            ),
          ],
        ),
      ),
    );
  }
}

/// The board exactly as the city shows it (2:1).
class BoardPreview extends StatefulWidget {
  const BoardPreview(this.board, {super.key});
  final Billboard board;

  @override
  State<BoardPreview> createState() => _BoardPreviewState();
}

class _BoardPreviewState extends State<BoardPreview> {
  ui.Image? _pic;
  Uint8List? _for;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _decode();
  }

  @override
  void didUpdateWidget(BoardPreview old) {
    super.didUpdateWidget(old);
    _decode();
  }

  void _decode() {
    final bytes = widget.board.picture;
    if (identical(bytes, _for)) return;
    _for = bytes;
    decodePicture(bytes).then((p) {
      if (!mounted || !identical(bytes, _for)) {
        p?.dispose();
        return;
      }
      setState(() {
        _pic?.dispose();
        _pic = p;
      });
    });
  }

  @override
  void dispose() {
    _pic?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: AspectRatio(
      aspectRatio: 2,
      child: CustomPaint(painter: _BoardPainter(widget.board, widget.board.picture == null ? null : _pic, app.lang)),
    ),
  );
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.b, this.pic, this.lang);
  final Billboard b;
  final ui.Image? pic;
  final Lang lang;

  @override
  void paint(Canvas canvas, Size size) => paintBoard(canvas, size, b, pic, lang);

  @override
  bool shouldRepaint(_BoardPainter old) => true;
}
