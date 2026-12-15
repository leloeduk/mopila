import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_lelo/share_lelo.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../services/app_info.dart';
import '../services/auth.dart';
import '../world/regions.dart';
import 'common.dart';
import 'login_page.dart' show showTerms;
import 'sound_settings.dart';
import 'subscribe_page.dart';

/// Paramètres: account, game, Pro, community and about.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, AuthService.instance, AppInfo.instance.offline]),
    builder: (context, _) {
      final auth = AuthService.instance;
      final user = auth.user;
      return Scaffold(
        appBar: AppBar(title: Text(app.tr('Paramètres', 'Settings'))),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                _section(app.tr('Mon compte', 'My account')),
                _tile(
                  Icons.person_rounded,
                  app.tr('Modifier mon profil', 'Edit my profile'),
                  '${app.profile.name.isEmpty ? app.tr('Sans pseudo', 'No nickname') : app.profile.name} · ${app.city.name}',
                  () => _editProfile(context),
                ),
                if (user != null)
                  _tile(Icons.alternate_email_rounded, app.tr('Compte Google', 'Google account'), user.email ?? '', null),
                _tile(Icons.logout_rounded, app.tr('Se déconnecter', 'Sign out'), null, () => auth.signOut()),
                _tile(
                  Icons.delete_forever_rounded,
                  app.tr('Supprimer mon compte', 'Delete my account'),
                  app.tr('Efface ton compte et toutes tes données', 'Erases your account and all your data'),
                  () => _deleteAccount(context),
                  color: Duo.red,
                ),

                _section(app.tr('Jeu', 'Game')),
                _tile(
                  Icons.translate_rounded,
                  app.tr('Langue', 'Language'),
                  app.lang == Lang.fr ? 'Français' : 'English',
                  () => app.setLang(app.lang == Lang.fr ? Lang.en : Lang.fr),
                ),
                _switch(
                  Icons.hd_rounded,
                  app.tr('Graphismes élevés', 'High graphics'),
                  app.tr('Plus beau, demande un téléphone plus puissant', 'Nicer, needs a stronger phone'),
                  app.highQuality,
                  (_) => app.toggleQuality(),
                ),
                _tile(Icons.volume_up_rounded, app.tr('Sons et voix', 'Sound and voice'), null, () => showSoundSettings(context)),
                _switch(
                  AppInfo.instance.offline.value ? Icons.cloud_off_rounded : Icons.cloud_done_rounded,
                  app.tr('Mode hors ligne', 'Offline mode'),
                  AppInfo.instance.offline.value
                      ? app.tr('Tout se joue sans internet. Classement et sauvegarde en ligne en pause.',
                          'Everything plays offline. Leaderboard and online save paused.')
                      : app.tr('En ligne : sauvegarde, classement et compétition à jour.', 'Online: save, leaderboard and competition up to date.'),
                  AppInfo.instance.offline.value,
                  (v) => AppInfo.instance.setOffline(v),
                ),

                _section('Mopila Pro'),
                _tile(
                  Icons.workspace_premium_rounded,
                  app.isPro ? app.tr('Mon offre : ${app.t(app.planLabel)}', 'My plan: ${app.t(app.planLabel)}') : app.tr('Passer Pro', 'Go Pro'),
                  app.tr('Pro pour les joueurs, Auto-école pour les écoles', 'Pro for players, Driving school for schools'),
                  () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SubscribePage())),
                  color: Duo.yellow,
                ),

                _section(app.tr('Communauté', 'Community')),
                _tile(
                  Icons.groups_rounded,
                  app.tr('Rejoindre le groupe WhatsApp', 'Join the WhatsApp group'),
                  app.tr('Entraide, nouveautés, idées', 'Help, news, ideas'),
                  () => _open(context, Links.whatsappGroup),
                  color: const Color(0xFF25D366),
                ),
                _tile(
                  Icons.share_rounded,
                  app.tr('Envoyer l\'application', 'Send the app'),
                  ShareLelo.isSupported
                      ? app.tr('L\'appli elle-même, par Bluetooth, WhatsApp… sans internet', 'The app itself, by Bluetooth, WhatsApp… no internet needed')
                      : app.tr('Copier le lien de Mopila', 'Copy the Mopila link'),
                  () => _share(context),
                ),
                _tile(
                  Icons.report_problem_rounded,
                  app.tr('Signaler un problème', 'Report a problem'),
                  app.tr('Bug, erreur dans une question, paiement…', 'Bug, wrong question, payment…'),
                  () => _report(context),
                  color: Duo.orange,
                ),

                _section(app.tr('À propos', 'About')),
                _tile(Icons.info_outline_rounded, 'Mopila', '${app.tr('Version', 'Version')} ${AppInfo.instance.version.isEmpty ? '—' : AppInfo.instance.version}',
                    kIsWeb ? null : () => checkForUpdate(context, quietIfNone: false)),
                _tile(Icons.description_outlined, app.tr('Conditions et confidentialité', 'Terms and privacy'), null, () => showTerms(context)),
              ],
            ),
          ),
        ),
      );
    },
  );

  static Widget _section(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
    child: Text(t.toUpperCase(), style: const TextStyle(color: Duo.sub, fontWeight: FontWeight.w900, fontSize: 12.5, letterSpacing: 1)),
  );

  static Widget _tile(IconData icon, String title, String? sub, VoidCallback? onTap, {Color color = Colors.white}) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: Duo.card,
      borderRadius: BorderRadius.circular(16),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Duo.line, width: 1.5)),
        leading: Icon(icon, color: color),
        title: Text(title, style: TextStyle(color: color == Duo.red ? Duo.red : Colors.white, fontWeight: FontWeight.w800)),
        subtitle: sub == null || sub.isEmpty ? null : Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
        trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded, color: Colors.white54),
        onTap: onTap,
      ),
    ),
  );

  static Widget _switch(IconData icon, String title, String sub, bool value, ValueChanged<bool> onChanged) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: Duo.card,
      borderRadius: BorderRadius.circular(16),
      child: SwitchListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Duo.line, width: 1.5)),
        secondary: Icon(icon, color: Colors.white),
        title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        subtitle: Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
        value: value,
        activeThumbColor: Duo.green,
        onChanged: onChanged,
      ),
    ),
  );

  static Future<void> _open(BuildContext context, String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      await Clipboard.setData(ClipboardData(text: url));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(app.tr('Lien copié : $url', 'Link copied: $url'))));
      }
    }
  }

  static Future<void> _share(BuildContext context) async {
    final text = app.tr(
      'Apprends à conduire avec Mopila, le permis en 3D au Congo ! ${Links.web}',
      'Learn to drive with Mopila, the 3D licence game in Congo! ${Links.web}',
    );
    if (ShareLelo.isSupported) {
      try {
        await ShareLelo.shareApk(fileName: 'Mopila', text: text, subject: 'Mopila', chooserTitle: app.tr('Envoyer Mopila', 'Send Mopila'));
        return;
      } catch (_) {}
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(app.tr('Lien copié : colle-le dans WhatsApp ou un SMS.', 'Link copied: paste it in WhatsApp or a text.'))),
      );
    }
  }

  static void _editProfile(BuildContext context) {
    final name = TextEditingController(text: app.profile.name);
    var city = app.cityId;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(app.tr('Mon profil', 'My profile'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 19)),
              const SizedBox(height: 14),
              TextField(
                controller: name,
                maxLength: 24,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(labelText: app.tr('Pseudo (classement)', 'Nickname (leaderboard)'), border: const OutlineInputBorder()),
              ),
              const SizedBox(height: 6),
              Text(app.tr('Ma ville', 'My city'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final ci in cities.where((x) => x.hasMap))
                    ChoiceChip(label: Text(ci.name), selected: city == ci.id, onSelected: (_) => set(() => city = ci.id)),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  if (name.text.trim().length >= 2) app.setName(name.text.trim());
                  if (city != app.cityId) app.setCity(city);
                  Navigator.pop(c);
                },
                child: Text(app.tr('Enregistrer', 'Save')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static void _deleteAccount(BuildContext context) {
    final confirm = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          var busy = false;
          return AlertDialog(
            title: Text(app.tr('Supprimer mon compte ?', 'Delete my account?')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(app.tr(
                  'Ton compte, ta progression, ton classement et tes publicités seront effacés pour toujours. '
                      'Une offre Pro en cours est perdue. Écris SUPPRIMER pour confirmer.',
                  'Your account, progress, leaderboard entries and ads will be erased forever. '
                      'A running Pro plan is lost. Type SUPPRIMER to confirm.',
                )),
                const SizedBox(height: 12),
                TextField(controller: confirm, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(hintText: 'SUPPRIMER')),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c), child: Text(app.tr('Annuler', 'Cancel'))),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Duo.red),
                onPressed: () async {
                  if (busy || confirm.text.trim().toUpperCase() != 'SUPPRIMER') return;
                  set(() => busy = true);
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    await AppInfo.instance.deleteAccount();
                    if (c.mounted) Navigator.pop(c);
                    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                    messenger.showSnackBar(SnackBar(content: Text(app.tr('Compte supprimé.', 'Account deleted.'))));
                  } catch (e) {
                    set(() => busy = false);
                    messenger.showSnackBar(SnackBar(content: Text(app.tr('Suppression impossible : connecte-toi à internet et réessaie.',
                        'Could not delete: go online and try again.'))));
                  }
                },
                child: Text(app.tr('Supprimer', 'Delete')),
              ),
            ],
          );
        },
      ),
    );
  }

  static void _report(BuildContext context) {
    final msg = TextEditingController();
    var kind = 'bug';
    final labels = {
      'bug': app.tr('Bug', 'Bug'),
      'idee': app.tr('Idée', 'Idea'),
      'contenu': app.tr('Erreur de contenu', 'Content error'),
      'paiement': app.tr('Paiement', 'Payment'),
      'autre': app.tr('Autre', 'Other'),
    };
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(app.tr('Signaler un problème', 'Report a problem'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 19)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in AppInfo.reportKinds) ChoiceChip(label: Text(labels[k]!), selected: kind == k, onSelected: (_) => set(() => kind = k)),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: msg,
                maxLines: 5,
                maxLength: 2000,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: app.tr('Explique ce qui s\'est passé (où, quand, quel écran)…', 'Tell what happened (where, when, which screen)…'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                icon: const Icon(Icons.send_rounded),
                label: Text(app.tr('Envoyer', 'Send')),
                onPressed: () async {
                  if (msg.text.trim().length < 5) return;
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    await AppInfo.instance.report(kind, msg.text);
                    if (c.mounted) Navigator.pop(c);
                    messenger.showSnackBar(SnackBar(content: Text(app.tr('Merci ! L\'équipe a reçu ton message.', 'Thanks! The team got your message.'))));
                  } catch (_) {
                    messenger.showSnackBar(SnackBar(content: Text(app.tr('Pas envoyé : connecte-toi et réessaie.', 'Not sent: sign in and try again.'))));
                  }
                },
              ),
              const SizedBox(height: 6),
              TextButton.icon(
                icon: const Icon(Icons.groups_rounded, color: Color(0xFF25D366)),
                label: Text(app.tr('Ou écris-nous sur le groupe WhatsApp', 'Or write to us on the WhatsApp group')),
                onPressed: () => _open(context, Links.whatsappGroup),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Offers the update published in app_config/version (installed apps).
/// A required update cannot be dismissed.
Future<void> checkForUpdate(BuildContext context, {bool quietIfNone = true}) async {
  final u = await AppInfo.instance.checkUpdate();
  if (!context.mounted) return;
  if (u == null) {
    if (!quietIfNone) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(app.tr('Tu as la dernière version.', 'You have the latest version.'))));
    }
    return;
  }
  await showDialog<void>(
    context: context,
    barrierDismissible: !u.required,
    builder: (c) => PopScope(
      canPop: !u.required,
      child: AlertDialog(
        icon: const Icon(Icons.system_update_rounded, size: 44, color: Duo.green),
        title: Text(app.tr('Nouvelle version ${u.latest}', 'New version ${u.latest}')),
        content: Text(u.notes.isNotEmpty
            ? u.notes
            : app.tr('Une mise à jour de Mopila est disponible.', 'A Mopila update is available.')),
        actions: [
          if (!u.required) TextButton(onPressed: () => Navigator.pop(c), child: Text(app.tr('Plus tard', 'Later'))),
          FilledButton(
            onPressed: () => launchUrl(Uri.parse(u.url), mode: LaunchMode.externalApplication),
            child: Text(app.tr('Mettre à jour', 'Update')),
          ),
        ],
      ),
    ),
  );
}
