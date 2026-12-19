import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../drive/city_exam.dart';
import '../services/auth.dart';
import '../services/company.dart';
import 'common.dart';
import 'courses_page.dart';
import 'launch.dart';
import '../services/sound/sound.dart';
import 'screen_music.dart';

/// Professional driving: taxi, moto-taxi, delivery and transport drivers.
/// Missions in the 3D city, a dedicated course and a company space where a
/// company follows its drivers' results.
class ProPage extends StatelessWidget {
  const ProPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ScreenMusic(MusicTrack.missionSelection, child: Scaffold(
      backgroundColor: const Color(0xFF0B0F1A),
      appBar: AppBar(backgroundColor: const Color(0xFF0B0F1A), title: Text(app.tr('Conduite professionnelle', 'Professional driving'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([app, AuthService.instance]),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            Text(
              app.tr(
                'Pour les chauffeurs de taxi, moto-taxi, les livreurs et les sociétés de transport : des missions notées sur la sécurité ET le confort, '
                    'un cours dédié, et un espace entreprise pour suivre ses chauffeurs.',
                'For taxi and moto-taxi drivers, couriers and transport companies: missions scored on safety AND comfort, '
                    'a dedicated course, and a company space to follow your drivers.',
              ),
              style: const TextStyle(color: Colors.white70, height: 1.4),
            ),
            const SizedBox(height: 16),
            _Heading(app.tr('Missions à ${app.city.name}', 'Missions in ${app.city.name}')),
            _MissionTile(
              MissionKind.taxi,
              Icons.local_taxi,
              const Color(0xFFFFC107),
              app.tr('3 courses : prendre et déposer les clients, conduite souple.', '3 rides: pick up and drop off, smooth driving.'),
            ),
            _MissionTile(
              MissionKind.delivery,
              Icons.inventory_2,
              const Color(0xFFFF7043),
              app.tr('4 colis à livrer dans l\'ordre, sans se presser.', '4 parcels to deliver in order, without rushing.'),
            ),
            _MissionTile(
              MissionKind.bus,
              Icons.directions_bus,
              const Color(0xFF40C4FF),
              app.tr('Ligne de 5 arrêts : arrêts complets, freinage anticipé.', 'A 5-stop line: full stops, early braking.'),
            ),
            const SizedBox(height: 8),
            _Heading(app.tr('Formation', 'Training')),
            Card(
              color: const Color(0xFF131A2B),
              child: ListTile(
                leading: const Text('📚', style: TextStyle(fontSize: 28)),
                title: Text(app.tr('Cours professionnels', 'Professional lessons'), style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(app.tr('Taxi, moto-taxi, livraison, bus, éco-conduite', 'Taxi, moto-taxi, delivery, bus, eco-driving')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CoursesPage(pro: true))),
              ),
            ),
            const SizedBox(height: 16),
            _Heading(app.tr('Espace entreprise', 'Company space')),
            const _CompanyCard(),
          ],
        ),
      ),
    ));
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8, top: 4),
    child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
  );
}

class _MissionTile extends StatelessWidget {
  const _MissionTile(this.kind, this.icon, this.color, this.desc);
  final MissionKind kind;
  final IconData icon;
  final Color color;
  final String desc;

  @override
  Widget build(BuildContext context) {
    final best = app.profile.stat('pro_best_${kind.name}');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: const Color(0xFF131A2B),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => startDrive(context, Mission(kind, city: app.city)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: color.withValues(alpha: .18), borderRadius: BorderRadius.circular(14)),
                  child: Icon(icon, color: color, size: 30),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(app.t(kind.label), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      Text(desc, style: const TextStyle(fontSize: 13, color: Colors.white70)),
                      if (best > 0)
                        Text('${app.tr('Meilleur score', 'Best score')} : $best/100',
                            style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                const Icon(Icons.play_circle_fill, size: 36, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CompanyCard extends StatefulWidget {
  const _CompanyCard();

  @override
  State<_CompanyCard> createState() => _CompanyCardState();
}

class _CompanyCardState extends State<_CompanyCard> {
  final svc = CompanyService.instance;
  bool _busy = false;
  String? _companyName;
  String? _nameFor;

  @override
  Widget build(BuildContext context) {
    final auth = AuthService.instance;
    final children = <Widget>[];
    if (!auth.available || !auth.signedIn) {
      children.addAll([
        Text(
          app.tr(
            'Connectez-vous pour créer l\'espace de votre entreprise ou rejoindre celle de votre employeur.',
            'Sign in to create your company space or join your employer\'s.',
          ),
          style: const TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () {
            Navigator.of(context).popUntil((r) => r.isFirst);
            auth.showLogin();
          },
          icon: const Icon(Icons.login),
          label: Text(app.tr('Se connecter', 'Sign in')),
        ),
      ]);
    } else {
      final code = app.companyCode;
      if (code != null) {
        if (_nameFor != code) {
          _nameFor = code;
          svc.companyName(code).then((n) {
            if (mounted) setState(() => _companyName = n);
          }, onError: (Object _) {});
        }
        children.addAll([
          Row(
            children: [
              const Icon(Icons.business, color: Color(0xFF82B1FF)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _companyName ?? code,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: () => setState(svc.leave),
                child: Text(app.tr('Quitter', 'Leave')),
              ),
            ],
          ),
          Text(
            app.tr('Vos missions professionnelles sont transmises à votre entreprise.', 'Your professional missions are reported to your company.'),
            style: const TextStyle(color: Colors.white70),
          ),
        ]);
      } else {
        children.addAll([
          Text(
            app.tr('Votre entreprise vous a donné un code ? Rejoignez-la pour qu\'elle suive vos progrès.',
                'Did your company give you a code? Join it so it can follow your progress.'),
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _busy ? null : _join,
            icon: const Icon(Icons.group_add),
            label: Text(app.tr('Rejoindre avec un code', 'Join with a code')),
          ),
        ]);
      }
      children.add(const Divider(height: 28));
      final owned = svc.ownedCode;
      if (owned != null) {
        children.addAll([
          Text(app.tr('Vous gérez une entreprise', 'You manage a company'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(app.tr('Code chauffeurs : ', 'Driver code: '), style: const TextStyle(color: Colors.white70)),
              SelectableText(owned, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 3)),
              IconButton(
                tooltip: app.tr('Copier', 'Copy'),
                icon: const Icon(Icons.copy, size: 20),
                onPressed: () => Clipboard.setData(ClipboardData(text: owned)),
              ),
            ],
          ),
          FilledButton.tonalIcon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CompanyDashboard(code: owned))),
            icon: const Icon(Icons.dashboard),
            label: Text(app.tr('Tableau de bord des chauffeurs', 'Drivers dashboard')),
          ),
        ]);
      } else {
        children.addAll([
          Text(
            app.tr('Vous êtes une auto-école, une société de taxis ou de transport ? Créez votre espace et partagez le code à vos chauffeurs.',
                'Driving school, taxi or transport company? Create your space and share the code with your drivers.'),
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy ? null : _create,
            icon: const Icon(Icons.add_business),
            label: Text(app.tr('Créer mon entreprise', 'Create my company')),
          ),
        ]);
      }
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF131A2B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }

  Future<String?> _ask(String title, String hint, {bool code = false}) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: code ? TextCapitalization.characters : TextCapitalization.words,
          maxLength: code ? 6 : 60,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(app.tr('Annuler', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, ctrl.text.trim()), child: const Text('OK')),
        ],
      ),
    );
  }

  Future<void> _join() async {
    final code = await _ask(app.tr('Code de l\'entreprise', 'Company code'), 'ABC234', code: true);
    if (code == null || code.isEmpty) return;
    setState(() => _busy = true);
    try {
      final name = await svc.join(code);
      _toast(name == null ? app.tr('Code inconnu.', 'Unknown code.') : app.tr('Bienvenue chez $name !', 'Welcome to $name!'));
    } catch (e) {
      _toast(app.tr('Impossible de rejoindre (connexion ?).', 'Could not join (connection?).'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() async {
    final name = await _ask(app.tr('Nom de l\'entreprise', 'Company name'), app.tr('Taxis du Plateau', 'City Cabs'));
    if (name == null || name.isEmpty) return;
    setState(() => _busy = true);
    try {
      final code = await svc.create(name);
      _toast(app.tr('Entreprise créée. Code : $code', 'Company created. Code: $code'));
    } catch (e) {
      _toast(app.tr('Création impossible (connexion ?).', 'Could not create (connection?).'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }
}

/// The company's view of its drivers.
class CompanyDashboard extends StatefulWidget {
  const CompanyDashboard({super.key, required this.code});
  final String code;

  @override
  State<CompanyDashboard> createState() => _CompanyDashboardState();
}

class _CompanyDashboardState extends State<CompanyDashboard> {
  late Future<List<DriverReport>> _f = CompanyService.instance.drivers(widget.code);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0F1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0F1A),
        title: Text(app.tr('Mes chauffeurs', 'My drivers')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() => _f = CompanyService.instance.drivers(widget.code)),
          ),
        ],
      ),
      body: FutureBuilder<List<DriverReport>>(
        future: _f,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text(app.tr('Chargement impossible.', 'Could not load.')));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          if (list.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  app.tr('Aucun chauffeur pour l\'instant. Partagez le code ${widget.code}.', 'No drivers yet. Share the code ${widget.code}.'),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final d = list[i];
              final color = d.average >= 80 ? const Color(0xFF00E676) : (d.average >= 60 ? Colors.amber : const Color(0xFFFF5252));
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFF131A2B), borderRadius: BorderRadius.circular(14)),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: color.withValues(alpha: .2),
                      child: Text('${d.average}', style: TextStyle(color: color, fontWeight: FontWeight.w900)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          Text(
                            app.tr(
                              '${d.missions} missions · ${d.passed} réussies · meilleur ${d.best}',
                              '${d.missions} missions · ${d.passed} passed · best ${d.best}',
                            ),
                            style: const TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                          if (d.lastAt != null)
                            Text(
                              '${app.tr('Dernière activité', 'Last active')} : ${d.lastAt!.day}/${d.lastAt!.month}/${d.lastAt!.year}',
                              style: const TextStyle(color: Colors.white38, fontSize: 12),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
