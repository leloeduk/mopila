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
      _snack(app.tr('Tu as déjà ${AdService.perUser} publicités. Supprimes-en une d\'abord.', 'You already have ${AdService.perUser} ads. Delete one first.'));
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
      backgroundColor: Duo.bg,
      appBar: AppBar(
        backgroundColor: Duo.bg,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: Row(
          children: [
            const MopilaLogo(size: 30),
            const SizedBox(width: 10),
            Text(app.tr('Ma publicité', 'My ad'), style: const TextStyle(fontWeight: FontWeight.w900)),
          ],
        ),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([app, auth]),
        builder: (context, _) {
          final mine = _mine;
          final active = (mine ?? const <UserAd>[]).where((a) => a.status != 'rejected').length;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                children: [
                  const _Hero(),
                  const SizedBox(height: 18),
                  if (!auth.available || !auth.signedIn)
                    _SignInCard(
                      onSignIn: () {
                        Navigator.of(context).popUntil((r) => r.isFirst);
                        auth.showLogin();
                      },
                    )
                  else ...[
                    _Label(Icons.visibility_outlined, app.tr('Aperçu en direct', 'Live preview')),
                    _BillboardFrame(child: BoardPreview(Billboard.of(_draft().withDefaults(app.tr('TON NOM ICI', 'YOUR NAME HERE'))))),
                    const SizedBox(height: 18),
                    _Label(Icons.edit_note_rounded, app.tr('Ton annonce', 'Your ad')),
                    ChunkyCard(
                      padding: const EdgeInsets.fromLTRB(14, 16, 14, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _field(_title, app.tr('Nom / commerce', 'Name / shop'), UserAd.maxTitle, Icons.storefront_rounded),
                          _field(_line, app.tr('Slogan (facultatif)', 'Slogan (optional)'), UserAd.maxLine, Icons.format_quote_rounded),
                          _field(
                            _contact,
                            app.tr('Contact : WhatsApp, téléphone ou site', 'Contact: WhatsApp, phone or website'),
                            UserAd.maxContact,
                            Icons.phone_rounded,
                            type: TextInputType.phone,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    _Label(Icons.palette_outlined, app.tr('Couleur du panneau', 'Board colour')),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (var i = 0; i < _palette.length; i++)
                          _Swatch(
                            bg: Color(_palette[i].$1),
                            fg: Color(_palette[i].$2),
                            selected: i == _color,
                            onTap: () {
                              Sound.instance.ui(Sfx.select);
                              setState(() => _color = i);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _Label(Icons.image_outlined, app.tr('Photo (facultatif)', 'Photo (optional)')),
                    _PhotoPicker(picture: _picture, busy: _busy, onPick: _pickPicture, onRemove: () => setState(() => _picture = null)),
                    const SizedBox(height: 22),
                    ChunkyButton(
                      color: Duo.green,
                      height: 58,
                      onTap: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.campaign_rounded, size: 24),
                                const SizedBox(width: 10),
                                Flexible(child: Text(app.tr('PUBLIER MA PUB', 'POST MY AD'), overflow: TextOverflow.ellipsis)),
                              ],
                            ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.lock_outline_rounded, size: 14, color: Duo.sub),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            app.tr('Visible seulement par toi tant qu\'elle n\'est pas payée.', 'Only you see it until it is paid.'),
                            style: const TextStyle(color: Duo.sub, fontSize: 12.5),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),
                    Row(
                      children: [
                        Expanded(
                          child: Text(app.tr('Mes publicités', 'My ads'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
                        ),
                        if (mine != null) _Pill('$active / ${AdService.perUser}', active >= AdService.perUser ? Duo.orange : Duo.sub),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (mine == null)
                      const Center(
                        child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()),
                      )
                    else if (mine.isEmpty)
                      const _EmptyAds()
                    else
                      for (final a in mine) _AdTile(a, onDelete: () => _delete(a), onPay: a.status == 'rejected' ? null : () => _payFor(a)),
                    if (_admin) ...[
                      const SizedBox(height: 28),
                      Text(app.tr('À valider (modération)', 'To review (moderation)'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 10),
                      if ((_pending ?? const []).isEmpty)
                        Text(app.tr('Rien en attente.', 'Nothing waiting.'), style: const TextStyle(color: Duo.sub))
                      else
                        for (final a in _pending!) _AdTile(a, onReview: (ok) => _review(a, ok)),
                    ],
                  ],
                ],
              ),
            ),
          );
        },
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
      style: const TextStyle(fontWeight: FontWeight.w700),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: Duo.sub),
        filled: true,
        fillColor: Duo.bg,
        counterStyle: const TextStyle(color: Duo.sub, fontSize: 11),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Duo.line, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Duo.yellow, width: 2),
        ),
      ),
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
      showDragHandle: true,
      backgroundColor: Duo.card,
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
  UserAd withDefaults(String name) => title.isNotEmpty ? this : UserAd(uid: uid, title: name, line: line, contact: contact, bg: bg, fg: fg, image: image);
}

/// Top of the page: what it is, the price and the three steps.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    Widget step(int n, IconData icon, String text) => Expanded(
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .14),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: .25)),
            ),
            child: Icon(icon, size: 20, color: Colors.white),
          ),
          const SizedBox(height: 6),
          Text(
            '$n. $text',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, height: 1.2),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1E6BD6), Color(0xFF0E3F8F), Color(0xFF2B1B6B)]),
        boxShadow: const [BoxShadow(color: Color(0xFF07203F), offset: Offset(0, 5))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      app.tr('Ta pub sur les routes 3D', 'Your ad on the 3D roads'),
                      style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, height: 1.15),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      app.tr(
                        'Ton commerce sur les panneaux des villes et des routes nationales, vu par tous les joueurs.',
                        'Your shop on the billboards of the cities and national roads, seen by every player.',
                      ),
                      style: TextStyle(color: Colors.white.withValues(alpha: .82), height: 1.35, fontSize: 13.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              const Icon(Icons.campaign_rounded, size: 52, color: Duo.yellow),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: Duo.yellow, borderRadius: BorderRadius.circular(20)),
            child: Text(
              app.tr('${fcfa(UserAd.pricePerDay)} / jour', '${fcfa(UserAd.pricePerDay)} / day'),
              style: const TextStyle(color: Color(0xFF14120A), fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              step(1, Icons.edit_rounded, app.tr('Crée', 'Create')),
              step(2, Icons.phone_iphone_rounded, app.tr('Paie (Mobile Money)', 'Pay (Mobile Money)')),
              step(3, Icons.add_road_rounded, app.tr('Sur la route', 'On the road')),
            ],
          ),
        ],
      ),
    );
  }
}

class _SignInCard extends StatelessWidget {
  const _SignInCard({required this.onSignIn});
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) => ChunkyCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      children: [
        const Icon(Icons.lock_person_rounded, size: 44, color: Duo.yellow),
        const SizedBox(height: 10),
        Text(
          app.tr('Connecte-toi pour publier une annonce.', 'Sign in to post an ad.'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 14),
        ChunkyButton(
          color: Duo.blue,
          onTap: onSignIn,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [const Icon(Icons.login_rounded), const SizedBox(width: 8), Text(app.tr('SE CONNECTER', 'SIGN IN'))],
          ),
        ),
      ],
    ),
  );
}

/// Small section title.
class _Label extends StatelessWidget {
  const _Label(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8, left: 2),
    child: Row(
      children: [
        Icon(icon, size: 17, color: Duo.sub),
        const SizedBox(width: 6),
        Text(
          text.toUpperCase(),
          style: const TextStyle(color: Duo.sub, fontSize: 12.5, fontWeight: FontWeight.w900, letterSpacing: 1),
        ),
      ],
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, this.color, {this.icon});
  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .16),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: .6)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 5)],
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12.5),
          ),
        ),
      ],
    ),
  );
}

/// The preview drawn as a real roadside board: a dark frame on two posts.
class _BillboardFrame extends StatelessWidget {
  const _BillboardFrame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: const Color(0xFF1C2433),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF2E3A50), width: 2),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 18, offset: Offset(0, 8))],
        ),
        child: child,
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (var i = 0; i < 2; i++)
            Container(
              width: 12,
              height: 26,
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFF3A465C), Color(0xFF242E40)]),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(3)),
              ),
            ),
        ],
      ),
      Container(
        height: 6,
        margin: const EdgeInsets.symmetric(horizontal: 40),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: .35), borderRadius: BorderRadius.circular(6)),
      ),
    ],
  );
}

/// A board colour: the background with a sample of its text colour.
class _Swatch extends StatelessWidget {
  const _Swatch({required this.bg, required this.fg, required this.selected, required this.onTap});
  final Color bg, fg;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 50,
        height: 50,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? Duo.yellow : Colors.white24, width: selected ? 3.5 : 1.5),
          boxShadow: selected ? [BoxShadow(color: Duo.yellow.withValues(alpha: .35), blurRadius: 10)] : null,
        ),
        child: selected
            ? Icon(Icons.check_rounded, color: fg, size: 26)
            : Text(
                'Aa',
                style: TextStyle(color: fg, fontWeight: FontWeight.w900, fontSize: 15),
              ),
      ),
    ),
  );
}

/// The optional photo: a big target to add one, or its thumbnail.
class _PhotoPicker extends StatelessWidget {
  const _PhotoPicker({required this.picture, required this.busy, required this.onPick, required this.onRemove});
  final Uint8List? picture;
  final bool busy;
  final VoidCallback onPick, onRemove;

  @override
  Widget build(BuildContext context) {
    final p = picture;
    return ChunkyCard(
      onTap: busy ? null : onPick,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 64,
              height: 64,
              color: Duo.bg,
              child: busy
                  ? const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)))
                  : p != null
                  ? Image.memory(p, fit: BoxFit.cover)
                  : const Icon(Icons.add_photo_alternate_rounded, color: Duo.blue, size: 32),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p == null ? app.tr('Ajouter une photo', 'Add a photo') : app.tr('Changer la photo', 'Change the photo'),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 2),
                Text(
                  app.tr('Ton logo ou ta boutique, en JPEG ou PNG', 'Your logo or shop, JPEG or PNG'),
                  style: const TextStyle(color: Duo.sub, fontSize: 12.5),
                ),
              ],
            ),
          ),
          if (p != null)
            IconButton(
              tooltip: app.tr('Retirer', 'Remove'),
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded, color: Duo.sub),
            )
          else
            const Icon(Icons.chevron_right_rounded, color: Duo.sub),
        ],
      ),
    );
  }
}

class _EmptyAds extends StatelessWidget {
  const _EmptyAds();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Duo.line, width: 2),
    ),
    child: Column(
      children: [
        const Icon(Icons.signpost_outlined, size: 40, color: Duo.sub),
        const SizedBox(height: 8),
        Text(app.tr('Aucune publicité pour l\'instant.', 'No ads yet.'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(
          app.tr('Remplis le formulaire ci-dessus : ta première pub est à deux minutes.', 'Fill in the form above: your first ad is two minutes away.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Duo.sub, fontSize: 13),
        ),
      ],
    ),
  );
}

class _AdTile extends StatelessWidget {
  const _AdTile(this.ad, {this.onDelete, this.onReview, this.onPay});
  final UserAd ad;
  final VoidCallback? onDelete, onPay;
  final void Function(bool ok)? onReview;

  @override
  Widget build(BuildContext context) {
    final until = ad.paidUntil;
    final (label, color, icon) = switch (ad.status) {
      'rejected' => (app.tr('Refusée', 'Rejected'), Duo.red, Icons.block_rounded),
      'approved' when ad.live => (
        until == null ? app.tr('Sur la route', 'On the road') : app.tr('Sur la route jusqu\'au ${_date(until)}', 'On the road until ${_date(until)}'),
        Duo.green,
        Icons.check_circle_rounded,
      ),
      'approved' => (app.tr('Terminée', 'Ended'), Duo.sub, Icons.history_rounded),
      _ => (app.tr('Pas encore payée', 'Not paid yet'), Duo.orange, Icons.hourglass_top_rounded),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ChunkyCard(
        border: ad.live ? Duo.edge(Duo.green) : Duo.line,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Flexible(child: _Pill(label, color, icon: icon)),
                const Spacer(),
                if (onDelete != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: app.tr('Supprimer', 'Delete'),
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded, color: Duo.sub),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(borderRadius: BorderRadius.circular(10), child: BoardPreview(Billboard.of(ad))),
            if (onPay != null) ...[
              const SizedBox(height: 12),
              ChunkyButton(
                color: ad.live ? Duo.blue : Duo.green,
                height: 48,
                onTap: onPay,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(ad.live ? Icons.more_time_rounded : Icons.add_road_rounded, size: 20),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(ad.live ? app.tr('PROLONGER', 'EXTEND') : app.tr('METTRE SUR LA ROUTE', 'PUT ON THE ROAD'), overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
            ],
            if (onReview != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ChunkyButton(outlined: true, color: Duo.red, height: 46, onTap: () => onReview!(false), child: Text(app.tr('REFUSER', 'REJECT'))),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ChunkyButton(color: Duo.green, height: 46, onTap: () => onReview!(true), child: Text(app.tr('APPROUVER', 'APPROVE'))),
                  ),
                ],
              ),
            ],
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
            Text(
              app.tr('Mettre ma pub sur la route', 'Put my ad on the road'),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white),
            ),
            const SizedBox(height: 4),
            Text(
              app.tr(
                '${fcfa(UserAd.pricePerDay)} par jour. Ta pub apparaît sur les panneaux des villes et des routes dès le paiement reçu.',
                '${fcfa(UserAd.pricePerDay)} a day. Your ad shows on the city and road billboards as soon as it is paid.',
              ),
              style: const TextStyle(color: Duo.sub, height: 1.35),
            ),
            const SizedBox(height: 14),
            ClipRRect(borderRadius: BorderRadius.circular(10), child: BoardPreview(Billboard.of(widget.ad))),
            const SizedBox(height: 14),
            Text(
              app.tr('COMBIEN DE JOURS ?', 'HOW MANY DAYS?'),
              style: const TextStyle(color: Duo.sub, fontSize: 12.5, fontWeight: FontWeight.w900, letterSpacing: 1),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final d in _choices) ...[
                  if (d != _choices.first) const SizedBox(width: 8),
                  Expanded(
                    child: _DaysCard(days: d, selected: _days == d, best: d == 7, onTap: () => setState(() => _days = d)),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Duo.bg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Duo.line, width: 1.5),
              ),
              child: Row(
                children: [
                  Text(
                    app.tr('Total', 'Total'),
                    style: const TextStyle(color: Duo.sub, fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  Text(
                    fcfa(total),
                    style: const TextStyle(color: Duo.yellow, fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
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

/// One duration in the payment sheet: days and price.
class _DaysCard extends StatelessWidget {
  const _DaysCard({required this.days, required this.selected, required this.best, required this.onTap});
  final int days;
  final bool selected, best;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: GestureDetector(
      onTap: () {
        Sound.instance.ui(Sfx.select);
        onTap();
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: selected ? Duo.blue.withValues(alpha: .22) : Duo.bg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? Duo.yellow : Duo.line, width: selected ? 2.5 : 1.5),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$days', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                Text(
                  days == 1 ? app.tr('jour', 'day') : app.tr('jours', 'days'),
                  style: const TextStyle(color: Duo.sub, fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          if (best)
            Positioned(
              top: -9,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(color: Duo.yellow, borderRadius: BorderRadius.circular(8)),
                  child: const Text(
                    '★',
                    style: TextStyle(color: Color(0xFF14120A), fontSize: 11, fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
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
    child: AspectRatio(aspectRatio: 2, child: CustomPaint(painter: _BoardPainter(widget.board, widget.board.picture == null ? null : _pic, app.lang))),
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
