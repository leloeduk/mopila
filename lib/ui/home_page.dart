import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../drive/city_exam.dart';
import '../drive/plateau.dart';
import 'city_art.dart';
import 'code_page.dart';
import 'common.dart';
import 'competition_page.dart';
import 'music_page.dart';
import 'sound_settings.dart';
import 'courses_page.dart';
import 'drive_page.dart';
import 'gamification.dart';
import 'launch.dart';
import 'pro_page.dart';
import 'trips_page.dart';
import 'world_map_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  static const _stages = [
    (
      Stage.code,
      Icons.quiz,
      L('Code de la route', 'Highway code'),
      L('QCM de 40 questions. Il faut 35 bonnes réponses.', '40 multiple-choice questions. 35 correct to pass.'),
    ),
    (
      Stage.plateau,
      Icons.local_parking,
      L('Plateau', 'Yard test'),
      L(
        'Démarrage, marche arrière et créneau sur piste fermée.',
        'Moving off, reversing and parallel parking on a closed yard.',
      ),
    ),
    (
      Stage.city,
      Icons.location_city,
      L('Conduite en ville', 'City driving'),
      L(
        'Examen dans les vraies rues de ta ville avec un inspecteur.',
        'Test in the real streets of your city with an examiner.',
      ),
    ),
  ];

  void _open(BuildContext context, Stage s) {
    final page = switch (s) {
      Stage.code => const CodePage(),
      Stage.plateau => DrivePage(course: PlateauCourse()),
      Stage.city => DrivePage(course: CityCourse(mission: Mission(MissionKind.exam, city: app.city))),
    };
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  void _drive(BuildContext context, {required bool practice}) =>
      startDrive(context, Mission(practice ? MissionKind.free : MissionKind.exam, city: app.city));

  void _go(BuildContext context, Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final done = Stage.values.where((s) => app.passed[s]!).length;
      return Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF0B1F3A), Color(0xFF0B0F1A)],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    Row(
                      children: [
                        CountryFlag(app.country),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Mopila',
                            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: .5),
                          ),
                        ),
                        IconButton(
                          tooltip: app.tr('Carte', 'Map'),
                          icon: const Icon(Icons.public),
                          onPressed: () => _go(context, const WorldMapPage()),
                        ),
                        IconButton(
                          tooltip: app.tr('Compétition', 'Competition'),
                          icon: const Icon(Icons.emoji_events_outlined),
                          onPressed: () => _go(context, const CompetitionPage()),
                        ),
                        const LangSwitch(),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const PlayerHeader(),
                    const SizedBox(height: 4),
                    if (app.licensed) const _LicenceCard(),
                    _CityHero(
                      examUnlocked: app.unlocked(Stage.city),
                      examPassed: app.passed[Stage.city]!,
                      onFree: () => _drive(context, practice: true),
                      onExam: () => _drive(context, practice: false),
                      onCity: () => _go(context, const WorldMapPage()),
                    ),
                    _SectionTitle(app.tr('Explorer', 'Explore')),
                    _ExploreGrid(
                      tiles: [
                        (
                          Icons.public,
                          const Color(0xFF00BFA5),
                          app.tr('Carte Congo & RDC', 'Congo & DRC map'),
                          app.tr('7 vraies villes en 3D', '7 real cities in 3D'),
                          () => _go(context, const WorldMapPage()),
                        ),
                        (
                          Icons.alt_route,
                          const Color(0xFFFFC107),
                          app.tr('Voyager', 'Road trips'),
                          app.tr('Pointe-Noire → Brazzaville, Kinshasa → Matadi…', 'Pointe-Noire → Brazzaville, Kinshasa → Matadi…'),
                          () => _go(context, const TripsPage()),
                        ),
                        (
                          Icons.school,
                          const Color(0xFF7C5CFF),
                          app.tr('Le cours', 'The course'),
                          app.tr('Leçons, quiz et pratique', 'Lessons, quizzes and practice'),
                          () => _go(context, const CoursesPage()),
                        ),
                        (
                          Icons.local_taxi,
                          const Color(0xFFFF7043),
                          app.tr('Conduite pro', 'Pro driving'),
                          app.tr('Taxi, moto-taxi, livraison, bus, entreprises', 'Taxi, moto-taxi, delivery, bus, companies'),
                          () => _go(context, const ProPage()),
                        ),
                        (
                          Icons.emoji_events,
                          const Color(0xFFFFB300),
                          app.tr('Compétition de la semaine', 'Weekly competition'),
                          app.tr('Podium Congo & RDC, chaque lundi on repart à zéro', 'Congo & DRC podium, restarts every Monday'),
                          () => _go(context, const CompetitionPage()),
                        ),
                        (
                          Icons.library_music,
                          const Color(0xFFE040FB),
                          app.tr('Ma musique', 'My music'),
                          app.tr("Tes chansons dans la voiture : religieux, rumba d'antan…", 'Your songs in the car: religious, classic rumba…'),
                          () => _go(context, const MusicPage()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const DailyChallenges(),
                    _SectionTitle(
                      app.tr('Ton parcours vers le permis', 'Your road to the licence'),
                      trailing: '$done/3',
                    ),
                    for (final (i, s) in _stages.indexed)
                      _StageCard(
                        index: i + 1,
                        stage: s.$1,
                        icon: s.$2,
                        title: app.t(s.$3),
                        subtitle: app.t(s.$4),
                        onTap: app.unlocked(s.$1) ? () => _open(context, s.$1) : null,
                      ),
                    _SectionTitle(app.tr('Entraînement', 'Practice')),
                    _ShortcutTile(
                      icon: Icons.menu_book_rounded,
                      color: const Color(0xFF7C5CFF),
                      title: app.tr('Réviser le code', 'Study the highway code'),
                      subtitle: app.tr('Par thème, avec la correction expliquée', 'By topic, with explained answers'),
                      onTap: () =>
                          Navigator.of(context)
                              .push(MaterialPageRoute<void>(builder: (_) => const CodePage(practice: true))),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilterChip(
                          avatar: Icon(app.highQuality ? Icons.hd : Icons.speed, size: 18),
                          label: Text(
                            app.highQuality
                                ? app.tr('Graphismes : élevés', 'Graphics: high')
                                : app.tr('Graphismes : rapides', 'Graphics: fast'),
                          ),
                          selected: app.highQuality,
                          onSelected: (_) => app.toggleQuality(),
                        ),
                        ActionChip(
                          avatar: Icon(app.sound.on ? Icons.volume_up : Icons.volume_off, size: 18),
                          label: Text(app.tr('Sons', 'Sound')),
                          onPressed: () => showSoundSettings(context),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.restart_alt, size: 18),
                          label: Text(app.tr('Remettre à zéro', 'Reset progress')),
                          onPressed: () => _confirmReset(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      app.tr(
                        'Questions d\'entraînement basées sur les règles générales (convention de Vienne). '
                            'Ce n\'est pas l\'examen officiel. Plans des villes : © les contributeurs OpenStreetMap (ODbL).',
                        'Practice questions based on general rules (Vienna convention). '
                            'This is not the official exam. City maps: © OpenStreetMap contributors (ODbL).',
                      ),
                      style: const TextStyle(color: Colors.white38, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  void _confirmReset(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(app.tr('Tout recommencer ?', 'Start over?')),
        content: Text(app.tr('Les étapes réussies seront effacées.', 'Passed stages will be cleared.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(app.tr('Annuler', 'Cancel'))),
          FilledButton(
            onPressed: () {
              app.resetProgress();
              Navigator.pop(c);
            },
            child: Text(app.tr('Effacer', 'Clear')),
          ),
        ],
      ),
    );
  }
}

class _StageCard extends StatelessWidget {
  const _StageCard({
    required this.index,
    required this.stage,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final int index;
  final Stage stage;
  final IconData icon;
  final String title, subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final passed = app.passed[stage]!;
    final locked = onTap == null;
    final best = app.best[stage]!;
    final bestText = stage == Stage.code ? '$best/40' : '$best/100';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: passed ? const Color(0xFF0F3B22) : const Color(0xFF131A2B),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: passed
                ? brandGreen.withValues(alpha: .6)
                : locked
                ? Colors.white10
                : brandBlue.withValues(alpha: .5),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: locked ? Colors.white12 : (passed ? brandGreen : brandBlue),
                  child: Icon(locked ? Icons.lock : (passed ? Icons.check : icon), color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${app.tr('Étape', 'Step')} $index · $title',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: locked ? Colors.white38 : null,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(subtitle, style: TextStyle(color: locked ? Colors.white30 : Colors.white70)),
                      if (best > 0 || passed)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${passed ? app.tr('Réussi', 'Passed') : app.tr('Non validé', 'Not passed')} · '
                            '${app.tr('meilleur', 'best')} $bestText',
                            style: TextStyle(color: passed ? Colors.greenAccent : Colors.amber, fontSize: 12),
                          ),
                        ),
                      if (locked)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            app.tr('Réussis l\'étape précédente pour débloquer', 'Pass the previous step to unlock'),
                            style: const TextStyle(color: Colors.white38, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),
                if (!locked) const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LicenceCard extends StatelessWidget {
  const _LicenceCard();

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      gradient: const LinearGradient(colors: [Color(0xFFE8F0FA), Color(0xFFF7E9EC)]),
      border: Border.all(color: brandBlue, width: 2),
    ),
    child: Row(
      children: [
        CountryFlag(app.country, width: 54),
        const SizedBox(width: 14),
        Expanded(
          child: DefaultTextStyle(
            style: const TextStyle(color: Color(0xFF0B1F3A)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  app.tr('PERMIS DE CONDUIRE · B', 'DRIVING LICENCE · B'),
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                ),
                Text(app.tr('République du Congo — permis d\'entraînement', 'Republic of Congo — practice licence')),
                Text(
                  app.tr('Félicitations, toutes les étapes sont validées !', 'Congratulations, every step is passed!'),
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        const Icon(Icons.verified, color: brandGreen, size: 36),
      ],
    ),
  );
}

/// Featured card: city driving in Pointe-Noire.
class _CityHero extends StatelessWidget {
  const _CityHero({
    required this.examUnlocked,
    required this.examPassed,
    required this.onFree,
    required this.onExam,
    required this.onCity,
  });
  final bool examUnlocked, examPassed;
  final VoidCallback onFree, onExam, onCity;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 560;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: brandYellow.withValues(alpha: .35)),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: wide ? 250 : 210,
              child: Stack(
                children: [
                  const Positioned.fill(child: CityArt()),
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x88000000), Color(0x00000000), Color(0x00000000), Color(0xFF101626)],
                          stops: [0, .3, .78, 1],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 14,
                    top: 12,
                    right: 14,
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: onCity,
                          child: _Pill(Icons.place, '${app.city.name}  ▾', color: brandRed),
                        ),
                        const Spacer(),
                        _Pill(Icons.star_rounded, app.tr('À la une', 'Featured'), color: brandYellow, dark: true),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              color: const Color(0xFF101626),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    app.tr('Conduis en ville', 'Drive in the city'),
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      height: 1.05,
                      shadows: [Shadow(color: Colors.black54, blurRadius: 8)],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    app.tr(
                      'Les vraies rues de ${app.city.name} : feux, STOP, priorités et trafic, avec un inspecteur virtuel.',
                      'The real streets of ${app.city.name}: lights, STOP signs, right of way and traffic, with a virtual examiner.',
                    ),
                    style: const TextStyle(color: Colors.white70, height: 1.3),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _Feature(Icons.map_outlined, app.tr('Vraies rues', 'Real streets')),
                      _Feature(Icons.traffic_outlined, app.tr('Feux & STOP', 'Lights & STOP')),
                      _Feature(Icons.badge_outlined, app.tr('Inspecteur', 'Examiner')),
                      GestureDetector(
                        onTap: onCity,
                        child: _Feature(Icons.swap_horiz, app.tr('Changer de ville', 'Change city')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: brandYellow,
                            foregroundColor: const Color(0xFF14120A),
                            minimumSize: const Size.fromHeight(54),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                          onPressed: onFree,
                          icon: const Icon(Icons.play_arrow_rounded, size: 28),
                          label: Text(app.tr('Conduire', 'Drive')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(54),
                            foregroundColor: Colors.white,
                            backgroundColor: Colors.black.withValues(alpha: .25),
                            side: BorderSide(color: Colors.white.withValues(alpha: examUnlocked ? .6 : .2)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                          onPressed: examUnlocked ? onExam : () => _lockedInfo(context),
                          icon: Icon(
                            examPassed
                                ? Icons.verified
                                : examUnlocked
                                ? Icons.assignment_turned_in_outlined
                                : Icons.lock_outline,
                          ),
                          label: Text(
                            app.tr('Examen', 'Test'),
                            style: TextStyle(color: examUnlocked ? null : Colors.white54),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (!examUnlocked)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        app.tr(
                          'Conduite libre ouverte à tous · l\'examen se débloque après le plateau.',
                          'Free drive open to all · the test unlocks after the yard.',
                        ),
                        style: const TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _lockedInfo(BuildContext context) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            app.tr(
              'Réussis le code puis le plateau pour passer l\'examen en ville.',
              'Pass the code and the yard to take the city test.',
            ),
          ),
        ),
      );
  }
}

/// Two-column grid of big shortcut tiles (one column on narrow phones).
class _ExploreGrid extends StatelessWidget {
  const _ExploreGrid({required this.tiles});
  final List<(IconData, Color, String, String, VoidCallback)> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final cols = box.maxWidth > 520 ? 2 : 1;
      final w = (box.maxWidth - (cols - 1) * 10) / cols;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final t in tiles)
            SizedBox(
              width: w,
              child: _ShortcutTile(icon: t.$1, color: t.$2, title: t.$3, subtitle: t.$4, onTap: t.$5),
            ),
        ],
      );
    },
  );
}

class _Pill extends StatelessWidget {
  const _Pill(this.icon, this.label, {required this.color, this.dark = false});
  final IconData icon;
  final String label;
  final Color color;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? const Color(0xFF14120A) : Colors.white;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(color: fg, fontSize: 12.5, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: Colors.white.withValues(alpha: .15)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: brandYellow),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
      ],
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.trailing});
  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text.toUpperCase(),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
              color: Colors.white60,
            ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: const TextStyle(fontWeight: FontWeight.w800, color: brandYellow),
          ),
      ],
    ),
  );
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final String title, subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFF131A2B),
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: color.withValues(alpha: .18), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(color: Colors.white60, fontSize: 13)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white38),
          ],
        ),
      ),
    ),
  );
}
