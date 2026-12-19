import 'subscribe_page.dart';
import 'dart:async';
import 'dart:collection';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../services/auth.dart';
import '../services/cloud.dart';
import '../services/sound/sound.dart';
import 'common.dart';

/// Material icon for each emoji id (emoji fonts are not bundled on the web,
/// so they would show as empty boxes offline).
Widget glyph(String e, {double size = 24, bool dim = false}) {
  final (icon, color) = switch (e) {
    '🚦' => (Icons.traffic, Colors.greenAccent),
    '📘' => (Icons.menu_book, Colors.lightBlueAccent),
    '🧠' => (Icons.psychology, Colors.pinkAccent),
    '🎓' => (Icons.school, Colors.indigoAccent),
    '🟠' => (Icons.change_history, Colors.deepOrangeAccent),
    '🅿️' => (Icons.local_parking, Colors.blueAccent),
    '🏁' => (Icons.sports_score, Colors.white),
    '🛑' => (Icons.do_not_disturb_on, Colors.redAccent),
    '↪️' => (Icons.turn_right, Colors.amberAccent),
    '🛣️' => (Icons.add_road, Colors.tealAccent),
    '🌙' => (Icons.nightlight_round, Colors.purpleAccent),
    '💎' => (Icons.diamond, Colors.cyanAccent),
    '🪪' => (Icons.badge, Colors.greenAccent),
    '🔥' => (Icons.local_fire_department, Colors.deepOrange),
    '⭐' => (Icons.star, Colors.amber),
    '✨' => (Icons.auto_awesome, Colors.amber),
    '🏆' => (Icons.emoji_events, Colors.amber),
    '🎯' => (Icons.track_changes, Colors.redAccent),
    '🌟' => (Icons.stars, Colors.amber),
    '✅' => (Icons.check_circle, Colors.greenAccent),
    '🏅' => (Icons.military_tech, Colors.amber),
    _ => (Icons.emoji_events, Colors.amber),
  };
  return Icon(icon, size: size, color: dim ? Colors.white24 : color);
}

// ------------------------------------------------------------ reward toasts

/// Shows rewards (XP, badges, level ups, challenges) on top of every screen.
class RewardOverlay extends StatefulWidget {
  const RewardOverlay({super.key, required this.child});
  final Widget child;

  @override
  State<RewardOverlay> createState() => _RewardOverlayState();
}

class _RewardOverlayState extends State<RewardOverlay> {
  final _queue = Queue<Reward>();
  Reward? _current;
  late final StreamSubscription<Reward> _sub;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sub = app.rewards.stream.listen((r) {
      _queue.add(r);
      if (_current == null) _next();
    });
  }

  void _next() {
    if (!mounted) return;
    setState(() => _current = _queue.isEmpty ? null : _queue.removeFirst());
    if (_current != null) {
      // Each reward toast gets its jingle: points, or the level-up fanfare
      // for the big ones (a new level, a badge).
      Sound.instance.clip(_current!.big ? SoundClip.levelUp : SoundClip.rewardPoints);
      _timer = Timer(Duration(milliseconds: _current!.big ? 2800 : 1600), _next);
    }
  }

  @override
  void dispose() {
    _sub.cancel();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = _current;
    return Stack(
      children: [
        widget.child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            child: IgnorePointer(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (c, a) => SlideTransition(
                  position: Tween(begin: const Offset(0, -1), end: Offset.zero).animate(a),
                  child: FadeTransition(opacity: a, child: c),
                ),
                child: r == null
                    ? const SizedBox(key: ValueKey('none'))
                    : Center(
                        key: ValueKey(r),
                        child: Container(
                          margin: const EdgeInsets.only(top: 8),
                          padding: EdgeInsets.symmetric(horizontal: 16, vertical: r.big ? 12 : 8),
                          decoration: BoxDecoration(
                            color: r.big ? const Color(0xF0402E00) : const Color(0xE0101828),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: r.big ? Colors.amber : Colors.white24, width: r.big ? 2 : 1),
                            boxShadow: const [BoxShadow(blurRadius: 12, color: Colors.black54)],
                          ),
                          child: Material(
                            type: MaterialType.transparency,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                glyph(r.icon, size: r.big ? 32 : 22),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(app.t(r.title),
                                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: r.big ? 17 : 14, color: Colors.white)),
                                      if (r.subtitle != null)
                                        Text(app.t(r.subtitle!), style: const TextStyle(fontSize: 12, color: Colors.white70)),
                                    ],
                                  ),
                                ),
                                if (r.xp > 0) ...[
                                  const SizedBox(width: 10),
                                  Text('+${r.xp} XP',
                                      style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.w900, fontSize: 15)),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------ home widgets

/// Level, XP bar and streak; opens the profile.
class PlayerHeader extends StatelessWidget {
  const PlayerHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final p = app.profile;
    final name = p.name.isEmpty ? app.tr('Invité', 'Guest') : p.name;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ProfilePage())),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              _LevelBadge(level: app.level),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    Text(app.t(levelTitle(app.level)), style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: app.levelProgress.clamp(0.0, 1.0),
                        minHeight: 8,
                        color: Colors.amber,
                        backgroundColor: Colors.white12,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text('${app.xp} / ${xpForLevel(app.level + 1)} XP', style: const TextStyle(fontSize: 11, color: Colors.white54)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                children: [
                  glyph('🔥', size: 28, dim: app.streak == 0),
                  Text('${app.streak}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LevelBadge extends StatelessWidget {
  const _LevelBadge({required this.level, this.size = 52});
  final int level;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: const LinearGradient(colors: [Color(0xFFFFC107), Color(0xFFFF8F00)]),
      border: Border.all(color: Colors.white, width: 2),
    ),
    child: Text('$level', style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w900, color: Colors.black)),
  );
}

/// Today's three challenges.
class DailyChallenges extends StatelessWidget {
  const DailyChallenges({super.key});

  @override
  Widget build(BuildContext context) {
    final list = app.todayChallenges;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                glyph('🎯', size: 20),
                const SizedBox(width: 6),
                Text(app.tr('Défis du jour', 'Daily challenges'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const Spacer(),
                Text('+50 XP', style: TextStyle(color: Colors.amber.shade300, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 6),
            for (final c in list)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(app.challengeDone(c) ? Icons.check_circle : Icons.radio_button_unchecked,
                        color: app.challengeDone(c) ? Duo.green : Colors.white38, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(app.t(c.text),
                              style: TextStyle(
                                decoration: app.challengeDone(c) ? TextDecoration.lineThrough : null,
                                color: app.challengeDone(c) ? Colors.white54 : null,
                              )),
                          const SizedBox(height: 3),
                          LinearProgressIndicator(
                            value: app.challengeProgress(c) / c.target,
                            minHeight: 4,
                            color: Duo.green,
                            backgroundColor: Duo.line,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      c.stat == 'meters'
                          ? '${(app.challengeProgress(c) / 1000).toStringAsFixed(1)}/${c.target ~/ 1000} km'
                          : '${app.challengeProgress(c)}/${c.target}',
                      style: const TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            if (app.activeBonus case final b?) _BonusRow(b),
          ],
        ),
      ),
    );
  }
}

/// The endless bonus challenge shown once the daily ones are done.
class _BonusRow extends StatelessWidget {
  const _BonusRow(this.b);
  final Challenge b;

  @override
  Widget build(BuildContext context) {
    final p = app.bonusProgress(b);
    final km = b.stat == 'meters';
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Duo.yellow.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Duo.yellow, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bolt_rounded, color: Duo.yellow, size: 20),
              const SizedBox(width: 4),
              Text(
                app.tr('DÉFI BONUS N°${app.bonusDone + 1}', 'BONUS CHALLENGE #${app.bonusDone + 1}'),
                style: const TextStyle(fontWeight: FontWeight.w900, color: Duo.yellow, fontSize: 13),
              ),
              const Spacer(),
              Text('+${20 + 5 * (app.bonusDone > 20 ? 20 : app.bonusDone)} XP',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Duo.yellow)),
            ],
          ),
          const SizedBox(height: 4),
          Text(app.t(b.text), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(value: p / b.target, minHeight: 8, color: Duo.yellow, backgroundColor: Duo.line),
                ),
              ),
              const SizedBox(width: 8),
              Text(km ? '${(p / 1000).toStringAsFixed(1)}/${(b.target / 1000).toStringAsFixed(1)} km' : '$p/${b.target}',
                  style: const TextStyle(fontSize: 12, color: Duo.sub)),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(app.tr('Les défis bonus ne s\'arrêtent jamais : un nouveau arrive à chaque réussite.',
                'Bonus challenges never stop: a new one arrives every time you finish.'),
                style: const TextStyle(fontSize: 11.5, color: Duo.sub)),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ profile

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, AuthService.instance]),
    builder: (context, _) {
      final auth = AuthService.instance;
      final p = app.profile;
      final earned = achievements.where((b) => p.badges.contains(b.id)).length;
      return Scaffold(
        appBar: AppBar(title: Text(app.tr('Mon profil', 'My profile'))),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    _LevelBadge(level: app.level, size: 72),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.name.isEmpty ? app.tr('Invité', 'Guest') : p.name,
                              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                          Row(
                            children: [
                              Flexible(child: Text(app.t(levelTitle(app.level)), style: const TextStyle(color: Colors.amber))),
                              const SizedBox(width: 8),
                              const PlanChip(),
                            ],
                          ),
                          Text(
                            auth.signedIn
                                ? (auth.user!.email ?? '')
                                : app.tr('Invité : progression sur cet appareil', 'Guest: progress on this device'),
                            style: const TextStyle(color: Colors.white54, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: app.tr('Changer de pseudo', 'Change nickname'),
                      icon: const Icon(Icons.edit),
                      onPressed: () => _rename(context),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _Stat('✨', '${app.xp}', 'XP'),
                    _Stat('🔥', '${app.streak}', app.tr('jours de suite', 'day streak')),
                    _Stat('🏅', '$earned/${achievements.length}', 'badges'),
                    _Stat('🛣️', (p.stat('meters') / 1000).toStringAsFixed(1), 'km'),
                    _Stat('✅', '${p.stat('code_correct')}', app.tr('bonnes réponses', 'correct answers')),
                    _Stat('🛑', '${p.stat('stop_ok')}', app.tr('STOP parfaits', 'perfect stops')),
                  ],
                ),
                const SizedBox(height: 16),
                const _PlanCard(),
                const SizedBox(height: 20),
                Text(app.tr('Badges', 'Badges'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                GridView.count(
                  crossAxisCount: MediaQuery.sizeOf(context).width > 520 ? 3 : 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.25,
                  children: [
                    for (final b in achievements) _BadgeTile(b, p.badges.contains(b.id)),
                  ],
                ),
                const SizedBox(height: 20),
                if (auth.signedIn)
                  WideButton(app.tr('Se déconnecter', 'Sign out'), Icons.logout, () {
                    auth.signOut();
                    Navigator.of(context).popUntil((r) => r.isFirst);
                  }, tonal: true)
                else
                  WideButton(app.tr('Se connecter / créer un compte', 'Sign in / create an account'), Icons.login, () {
                    Navigator.of(context).popUntil((r) => r.isFirst);
                    auth.showLogin();
                  }),
              ],
            ),
          ),
        ),
      );
    },
  );

  void _rename(BuildContext context) {
    final c = TextEditingController(text: app.profile.name);
    showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(app.tr('Ton pseudo', 'Your nickname')),
        content: TextField(controller: c, maxLength: 24, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: Text(app.tr('Annuler', 'Cancel'))),
          FilledButton(
            onPressed: () {
              if (c.text.trim().length >= 2) app.setName(c.text);
              Navigator.pop(d);
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.icon, this.value, this.label);
  final String icon, value, label;

  @override
  Widget build(BuildContext context) => Container(
    width: 140,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(12)),
    child: Row(
      children: [
        glyph(icon, size: 24),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              Text(label, style: const TextStyle(fontSize: 11, color: Colors.white60), overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ],
    ),
  );
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile(this.b, this.earned);
  final Achievement b;
  final bool earned;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: earned ? Colors.amber.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.04),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: earned ? Colors.amber : Colors.white12),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        glyph(b.icon, size: 34, dim: !earned),
        const SizedBox(height: 4),
        Text(app.t(b.title),
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w700, color: earned ? Colors.white : Colors.white54)),
        Text(app.t(b.desc),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: Colors.white54)),
      ],
    ),
  );
}

// ------------------------------------------------------------ leaderboard

class LeaderboardPage extends StatefulWidget {
  const LeaderboardPage({super.key});

  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LeaderboardPageState extends State<LeaderboardPage> {
  Future<List<LeaderEntry>>? _future;

  @override
  void initState() {
    super.initState();
    if (AuthService.instance.signedIn) {
      _future = CloudSync.instance.flush().then((_) => CloudSync.instance.leaderboard());
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthService.instance;
    return Scaffold(
      appBar: AppBar(title: Text(app.tr('Classement', 'Leaderboard'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: !auth.signedIn
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      glyph('🏆', size: 64),
                      const SizedBox(height: 8),
                      Text(
                        auth.available
                            ? app.tr('Connecte-toi pour voir le classement et y figurer.', 'Sign in to see the leaderboard and join it.')
                            : app.tr('Le classement en ligne sera disponible une fois Firebase configuré.',
                                'The online leaderboard will be available once Firebase is configured.'),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      if (auth.available)
                        WideButton(app.tr('Se connecter', 'Sign in'), Icons.login, () {
                          Navigator.of(context).popUntil((r) => r.isFirst);
                          auth.showLogin();
                        }),
                    ],
                  ),
                )
              : FutureBuilder<List<LeaderEntry>>(
                  future: _future,
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return Center(child: Text(app.tr('Classement indisponible : ${snap.error}', 'Leaderboard unavailable: ${snap.error}')));
                    }
                    if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                    final list = snap.data!;
                    return RefreshIndicator(
                      onRefresh: () async {
                        setState(() => _future = CloudSync.instance.leaderboard(fresh: true));
                        await _future;
                      },
                      child: ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: list.length,
                        itemBuilder: (context, i) {
                          final e = list[i];
                          final me = e.uid == auth.user?.uid;
                          return Card(
                            color: me ? const Color(0xFF1B3A66) : null,
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: switch (i) {
                                  0 => const Color(0xFFFFC107),
                                  1 => const Color(0xFFB0BEC5),
                                  2 => const Color(0xFFCD7F32),
                                  _ => Colors.white12,
                                },
                                child: Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.w900, color: i < 3 ? Colors.black : null)),
                              ),
                              title: Row(
                                children: [
                                  Flexible(child: Text(e.name, style: const TextStyle(fontWeight: FontWeight.w700))),
                                  if (e.licensed) Padding(padding: const EdgeInsets.only(left: 6), child: glyph('🪪', size: 18)),
                                ],
                              ),
                              subtitle: Row(
                                children: [
                                  Text('${app.tr('Niveau', 'Level')} ${e.level}  '),
                                  glyph('🔥', size: 14),
                                  Text(' ${e.streak}'),
                                ],
                              ),
                              trailing: Text('${e.xp} XP', style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.amber)),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}


/// "GRATUIT", "PRO" or "AUTO-ÉCOLE" next to the player's name.
class PlanChip extends StatelessWidget {
  const PlanChip({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final c = app.isPro ? const Color(0xFFFBDE4A) : const Color(0xFF2A3F5F);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(99)),
      child: Text(app.t(app.planLabel).toUpperCase(),
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.8, color: app.isPro ? Colors.black : Colors.white)),
    );
  }
}

/// The plan and what it gives.
class _PlanCard extends StatelessWidget {
  const _PlanCard();

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final perks = [
      (Icons.check_circle, app.tr('Tout le jeu : code, plateau, ville, voyages, missions', 'The whole game: code, yard, city, trips, missions'), true),
      (Icons.bolt, app.tr('+50 % d\'XP sur tout', '+50% XP on everything'), app.isPro),
      (Icons.lock_open, app.tr('Toutes les séries du code ouvertes', 'Every code series open'), app.isPro),
      (Icons.palette, app.tr('Peintures exclusives au garage', 'Exclusive paints in the garage'), app.isPro),
      if (app.isAdmin) (Icons.admin_panel_settings, app.tr('Admin : toutes les étapes et la modération', 'Admin: every step and moderation'), true),
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF131A2B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: app.isPro ? const Color(0xFFFBDE4A) : Colors.white24, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(app.tr('Formule', 'Plan'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Colors.white)),
              const SizedBox(width: 8),
              const PlanChip(),
            ],
          ),
          const SizedBox(height: 8),
          for (final (icon, text, on) in perks)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Icon(on ? icon : Icons.lock_outline, size: 18, color: on ? const Color(0xFF2EE6A6) : Colors.white38),
                  const SizedBox(width: 8),
                  Expanded(child: Text(text, style: TextStyle(color: on ? Colors.white : Colors.white54, fontSize: 13.5))),
                ],
              ),
            ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFBDE4A), foregroundColor: Colors.black),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SubscribePage())),
              icon: const Icon(Icons.workspace_premium_rounded),
              label: Text(app.isPro
                  ? app.tr('Prolonger mon offre', 'Extend my plan')
                  : app.tr('Passer Pro · Auto-école', 'Go Pro · Driving school')),
            ),
          ),
          if (!app.isPro)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(app.tr('Le jeu reste gratuit et complet. Pro ajoute des avantages.', 'The game stays free and complete. Pro adds advantages.'),
                  style: const TextStyle(color: Colors.white60, fontSize: 12)),
            ),
        ],
      ),
    );
  }
}
