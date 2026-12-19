import 'settings_page.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../drive/city_exam.dart';
import '../drive/plateau.dart';
import 'city_art.dart';
import 'city_plan_page.dart';
import 'ads_page.dart';
import 'garage_page.dart';
import 'languages_page.dart';
import 'licence_page.dart';
import 'code_course_page.dart';
import 'code_page.dart';
import 'common.dart';
import 'competition_page.dart';
import 'music_page.dart';
import 'courses_page.dart';
import 'drive_page.dart';
import 'gamification.dart';
import 'launch.dart';
import 'pro_page.dart';
import 'trips_page.dart';
import 'world_map_page.dart';
import '../services/sound/sound.dart';
import 'screen_music.dart';
import '../world/regions.dart' show corridors;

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
      Stage.code => const CodeCoursePage(),
      Stage.plateau => DrivePage(course: PlateauCourse()),
      Stage.city => DrivePage(course: CityCourse(mission: Mission(MissionKind.exam, city: app.city))),
    };
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  void _drive(BuildContext context, {required bool practice}) =>
      startDrive(context, Mission(practice ? MissionKind.free : MissionKind.exam, city: app.city));

  void _go(BuildContext context, Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  void _stageSheet(BuildContext context, int i) {
    final s = _stages[i];
    final stage = s.$1;
    final locked = !app.unlocked(stage);
    final passed = app.passed[stage]!;
    final best = app.best[stage]!;
    final bestText = stage == Stage.code ? '$best/40' : '$best/100';
    final color = _nodeColor(i);
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${app.tr('Étape', 'Step')} ${i + 1} · ${app.t(s.$3)}',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: locked ? Duo.sub : color),
              ),
              const SizedBox(height: 6),
              Text(app.t(s.$4), style: const TextStyle(fontSize: 15, height: 1.3, color: Duo.sub)),
              if (best > 0 || passed)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '${passed ? app.tr('Réussi', 'Passed') : app.tr('Non validé', 'Not passed')} · '
                    '${app.tr('meilleur', 'best')} $bestText',
                    style: TextStyle(fontWeight: FontWeight.w800, color: passed ? Duo.green : Duo.orange),
                  ),
                ),
              const SizedBox(height: 16),
              if (locked)
                ChunkyButton(
                  onTap: null,
                  child: Text(app.tr('Réussis l\'étape précédente', 'Pass the previous step').toUpperCase()),
                )
              else
                ChunkyButton(
                  color: color,
                  onTap: () {
                    Navigator.pop(c);
                    _open(context, stage);
                  },
                  child: Text((passed ? app.tr('Refaire', 'Retry') : app.tr('Commencer', 'Start')).toUpperCase()),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static Color _nodeColor(int i) => const [Duo.green, Duo.blue, Duo.purple][i];

  String _mascotLine(int done) {
    if (app.licensed) return app.tr('Tu as ton permis ! Continue à conduire pour progresser.', 'You got your licence! Keep driving to level up.');
    if (done == 0) return app.tr('Salut, je suis Mopi ! Commence par le code de la route.', "Hi, I'm Mopi! Start with the highway code.");
    if (done == 1) return app.tr('Bravo ! Direction le plateau.', 'Well done! On to the yard.');
    return app.tr('Dernière ligne droite : l\'examen en ville !', 'Final stretch: the city test!');
  }

  @override
  Widget build(BuildContext context) => ScreenMusic(MusicTrack.mainMenu, theme: true, child: ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final done = Stage.values.where((s) => app.passed[s]!).length;
      final current = Stage.values.indexWhere((s) => !app.passed[s]!);
      const xs = [0.0, -.5, .45, 0.0];
      return Scaffold(
        backgroundColor: Duo.bg,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  _TopBar(onMap: () => _go(context, const WorldMapPage())),
                  const SizedBox(height: 14),
                  MascotSays(_mascotLine(done), cheer: done > 0),
                  const SizedBox(height: 14),
                  if (app.licensed) const _LicenceCard(),
                  _CityHero(
                    examUnlocked: app.unlocked(Stage.city),
                    examPassed: app.passed[Stage.city]!,
                    onFree: () => _drive(context, practice: true),
                    onExam: () => _drive(context, practice: false),
                    onCity: () => _go(context, const WorldMapPage()),
                  ),
                  const SizedBox(height: 18),
                  _UnitBanner(
                    title: app.tr('Permis B', 'Licence B'),
                    subtitle: app.tr('Ton parcours en 3 étapes', 'Your path in 3 steps'),
                    trailing: '$done/3',
                  ),
                  const SizedBox(height: 14),
                  for (final (i, s) in _stages.indexed) ...[
                    Align(
                      alignment: Alignment(xs[i], 0),
                      child: _PathNode(
                        icon: s.$2,
                        color: _nodeColor(i),
                        done: app.passed[s.$1]!,
                        locked: !app.unlocked(s.$1),
                        current: i == current,
                        label: app.t(s.$3),
                        onTap: () => _stageSheet(context, i),
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],
                  Align(
                    alignment: Alignment(xs[3], 0),
                    child: _PathNode(
                      icon: Icons.emoji_events_rounded,
                      color: Duo.yellow,
                      done: app.licensed,
                      locked: !app.licensed,
                      current: false,
                      label: app.tr('Permis', 'Licence'),
                      onTap: () {
                        if (app.licensed) {
                          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LicencePage()));
                          return;
                        }
                        Sound.instance.refuse();
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text(app.tr('Valide le code, le plateau puis l\'examen pour recevoir ton permis.',
                                'Pass the theory, the yard and the road test to get your licence.')),
                          ));
                      },
                    ),
                  ),
                  const SizedBox(height: 20),
                  const DailyChallenges(),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _BigAction(
                          icon: Icons.garage_rounded,
                          color: const Color(0xFF1E88E5),
                          title: app.tr('Mon véhicule', 'My vehicle'),
                          line: app.tr('Voiture, moto, vélo, bus, camion', 'Car, moto, bike, bus, lorry'),
                          onTap: () => _go(context, const GaragePage()),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _BigAction(
                          icon: Icons.campaign,
                          color: const Color(0xFF2E7D32),
                          title: app.tr('Ma publicité', 'My ad'),
                          line: app.tr('Texte ou image + contact sur les panneaux', 'Text or picture + contact on the boards'),
                          onTap: () => _go(context, const AdsPage()),
                        ),
                      ),
                    ],
                  ),
                  _SectionTitle(app.tr('Explorer', 'Explore')),
                  _ExploreGrid(
                    tiles: [
                      (
                        Icons.menu_book_rounded,
                        Duo.purple,
                        app.tr('Réviser le code', 'Study the code'),
                        app.tr('Par thème, corrigé expliqué', 'By topic, explained'),
                        () => _go(context, const CodePage(practice: true)),
                      ),
                      (
                        Icons.school_rounded,
                        Duo.blue,
                        app.tr('Le cours', 'The course'),
                        app.tr('Leçons et quiz', 'Lessons and quizzes'),
                        () => _go(context, const CoursesPage()),
                      ),
                      (
                        Icons.translate_rounded,
                        const Color(0xFF00A651),
                        app.tr('Dans ta langue', 'In your language'),
                        app.tr('Lingala, kituba, lari, vili…', 'Lingala, Kituba, Lari, Vili…'),
                        () => _go(context, const LanguagesPage()),
                      ),
                      (
                        Icons.route_rounded,
                        Duo.blue,
                        app.tr('Plan & itinéraire', 'Plan & route'),
                        app.tr('Trace ton trajet à ${app.city.name}', 'Trace your route in ${app.city.name}'),
                        () => _go(context, CityPlanPage(city: app.city)),
                      ),
                      (
                        Icons.public,
                        const Color(0xFF00CDA6),
                        app.tr('Carte du Congo', 'Congo map'),
                        app.tr('4 villes en 3D', '4 cities in 3D'),
                        () => _go(context, const WorldMapPage()),
                      ),
                      (
                        Icons.alt_route,
                        Duo.yellow,
                        app.tr('Voyager', 'Road trips'),
                        app.tr('${corridors.length} routes du Congo', '${corridors.length} roads of Congo'),
                        () => _go(context, const TripsPage()),
                      ),
                      (
                        Icons.local_taxi,
                        Duo.orange,
                        app.tr('Conduite pro', 'Pro driving'),
                        app.tr('Taxi, bus, livraison', 'Taxi, bus, delivery'),
                        () => _go(context, const ProPage()),
                      ),
                      (
                        Icons.emoji_events,
                        const Color(0xFFFFB020),
                        app.tr('Compétition', 'Competition'),
                        app.tr('Podium chaque semaine', 'Weekly podium'),
                        () => _go(context, const CompetitionPage()),
                      ),
                      (
                        Icons.campaign,
                        Duo.green,
                        app.tr('Ma publicité', 'My ad'),
                        app.tr('Ta pub sur les panneaux', 'Your ad on the billboards'),
                        () => _go(context, const AdsPage()),
                      ),
                      (
                        Icons.library_music,
                        const Color(0xFFFF6BD6),
                        app.tr('Ma musique', 'My music'),
                        app.tr('Tes chansons en voiture', 'Your songs in the car'),
                        () => _go(context, const MusicPage()),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size(0, 52)),
                      icon: const Icon(Icons.settings_rounded),
                      label: Text(app.tr('Paramètres · compte, sons, partage, aide', 'Settings · account, sound, sharing, help')),
                      onPressed: () => _go(context, const SettingsPage()),
                    ),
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
      );
    },
  ));
}


/// Streak, XP/level, map and language (top of the home screen).
class _TopBar extends StatelessWidget {
  const _TopBar({required this.onMap});
  final VoidCallback onMap;

  @override
  Widget build(BuildContext context) {
    void profile() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ProfilePage()));
    return Column(
      children: [
        Row(
          children: [
            const MopilaLogo(size: 34),
            const SizedBox(width: 8),
            GestureDetector(onTap: onMap, child: CountryFlag(app.country, width: 34)),
            // Shrinks on a small phone with enlarged text rather than overflow.
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(width: 6),
                      _Stat(glyph('🔥', size: 26, dim: app.streak == 0), '${app.streak}', Duo.orange, profile),
                      const SizedBox(width: 6),
                      _Stat(glyph('⭐', size: 24), '${app.xp}', Duo.yellow, profile),
                      const SizedBox(width: 6),
                      _Stat(const Icon(Icons.emoji_events_outlined, color: Duo.yellow, size: 26), '', Duo.yellow,
                          () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CompetitionPage()))),
                      const SizedBox(width: 6),
                      const LangSwitch(),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: profile,
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Duo.blue, borderRadius: BorderRadius.circular(10)),
                child: Text('${app.level}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(app.t(levelTitle(app.level)), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: app.levelProgress.clamp(0.0, 1.0),
                        minHeight: 10,
                        color: Duo.green,
                        backgroundColor: Duo.line,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              const _MuteButton(),
            ],
          ),
        ),
      ],
    );
  }
}

/// Sound on / off in one tap (music, effects and voices).
class _MuteButton extends StatelessWidget {
  const _MuteButton();

  @override
  Widget build(BuildContext context) {
    final on = app.sound.on;
    return Semantics(
      button: true,
      label: on ? app.tr('Couper le son', 'Mute') : app.tr('Remettre le son', 'Unmute'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          app.setSound(on: !on);
          if (on) Sound.instance.stopEngine();
          Sound.instance.refreshMusic();
          if (!on) Sound.instance.ui();
        },
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: on ? Duo.card : Duo.red.withValues(alpha: .2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: on ? Duo.line : Duo.red, width: 2),
          ),
          child: Icon(on ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: on ? Colors.white : Duo.red, size: 24),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.icon, this.value, this.color, this.onTap);
  final Widget icon;
  final String value;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48, minWidth: 40),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          if (value.isNotEmpty) ...[
            const SizedBox(width: 3),
            Text(value, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: color)),
          ],
        ],
      ),
    ),
  );
}

/// Green "unit" banner heading the learning path.
class _UnitBanner extends StatelessWidget {
  const _UnitBanner({required this.title, required this.subtitle, required this.trailing});
  final String title, subtitle, trailing;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
    decoration: BoxDecoration(
      color: Duo.green,
      borderRadius: BorderRadius.circular(18),
      boxShadow: [BoxShadow(color: Duo.edge(Duo.green), offset: const Offset(0, 5))],
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
              Text(subtitle, style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xE6FFFFFF))),
            ],
          ),
        ),
        Text(trailing, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22)),
      ],
    ),
  );
}

/// Round 3D node on the learning path.
class _PathNode extends StatefulWidget {
  const _PathNode({
    required this.icon,
    required this.color,
    required this.done,
    required this.locked,
    required this.current,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final bool done, locked, current;
  final String label;
  final VoidCallback onTap;

  @override
  State<_PathNode> createState() => _PathNodeState();
}

class _PathNodeState extends State<_PathNode> with SingleTickerProviderStateMixin {
  late final AnimationController _bob = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  bool _down = false;

  @override
  void initState() {
    super.initState();
    if (widget.current) _bob.repeat(reverse: true);
  }

  @override
  void dispose() {
    _bob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final face = widget.locked ? Duo.line : (widget.done ? Duo.yellow : widget.color);
    final edge = Duo.edge(face);
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) {
          setState(() => _down = false);
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 28,
              child: widget.current
                  ? AnimatedBuilder(
                      animation: _bob,
                      builder: (_, child) => Transform.translate(offset: Offset(0, -4 * _bob.value), child: child),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                          color: Duo.card,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Duo.line, width: 2),
                        ),
                        child: Text(app.tr('COMMENCER', 'START'),
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: widget.color)),
                      ),
                    )
                  : null,
            ),
            SizedBox(
              width: 84,
              height: 84,
              child: AnimatedPadding(
                duration: const Duration(milliseconds: 60),
                padding: EdgeInsets.only(top: _down ? 6 : 0),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: face,
                    boxShadow: _down ? null : [BoxShadow(color: edge, offset: const Offset(0, 6))],
                  ),
                  child: Icon(
                    widget.locked ? Icons.lock_rounded : (widget.done ? Icons.check_rounded : widget.icon),
                    size: 40,
                    color: widget.locked ? Duo.sub : (widget.done ? const Color(0xFF3A2D00) : Colors.white),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(widget.label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: widget.locked ? Duo.sub : Colors.white)),
          ],
        ),
      ),
    );
  }
}

class _LicenceCard extends StatelessWidget {
  const _LicenceCard();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: ChunkyCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LicencePage())),
      color: const Color(0xFF2A3A14),
      border: Duo.green,
      child: Row(
        children: [
          CountryFlag(app.country, width: 54),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(app.tr('PERMIS DE CONDUIRE · B', 'DRIVING LICENCE · B'),
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Duo.green)),
                Text(app.tr('Toutes les étapes validées · touche pour voir ton certificat', 'Every step passed · tap to see your certificate'),
                    style: const TextStyle(fontSize: 13, color: Duo.sub)),
              ],
            ),
          ),
          const Icon(Icons.verified, color: Duo.green, size: 36),
        ],
      ),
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
        border: const Border.fromBorderSide(BorderSide(color: Duo.line, width: 2)),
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
                          colors: [Color(0x88000000), Color(0x00000000), Color(0x00000000), Duo.card],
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
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: GestureDetector(
                            onTap: onCity,
                            child: _Pill(Icons.place, '${app.city.name}  ▾', color: brandRed),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _Pill(Icons.star_rounded, app.tr('À la une', 'Featured'), color: brandYellow, dark: true),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              color: Duo.card,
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
                        child: ChunkyButton(
                          onTap: onFree,
                          // Shrinks instead of overflowing on narrow phones.
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [const Icon(Icons.play_arrow_rounded, size: 28), Text(app.tr('CONDUIRE', 'DRIVE'))],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ChunkyButton(
                          color: Duo.blue,
                          outlined: true,
                          onTap: examUnlocked ? onExam : () => _lockedInfo(context),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(examPassed ? Icons.verified : (examUnlocked ? Icons.assignment_turned_in_outlined : Icons.lock_outline), size: 22),
                                const SizedBox(width: 6),
                                Text(app.tr('EXAMEN', 'TEST')),
                              ],
                            ),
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
    Sound.instance.refuse();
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
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: fg, fontSize: 12.5, fontWeight: FontWeight.w800),
            ),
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
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        ),
      ],
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;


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
  Widget build(BuildContext context) => ChunkyCard(
    onTap: onTap,
    child: Row(
      children: [
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
          child: Icon(icon, color: Colors.white, size: 28),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900)),
              const SizedBox(height: 2),
              Text(subtitle, style: const TextStyle(color: Duo.sub, fontSize: 12.5, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Large coloured shortcut card (garage, ads) on the home page.
class _BigAction extends StatelessWidget {
  const _BigAction({required this.icon, required this.color, required this.title, required this.line, required this.onTap});
  final IconData icon;
  final Color color;
  final String title, line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Colors.white, size: 30),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(height: 2),
            Text(line, style: const TextStyle(color: Colors.white70, fontSize: 12), maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    ),
  );
}
