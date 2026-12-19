import 'package:material_ui/material_ui.dart';

import '../drive/city_exam.dart';
import '../services/auth.dart';
import '../services/cloud.dart';
import '../services/competition.dart';
import '../world/regions.dart';
import 'common.dart';
import 'gamification.dart';
import 'launch.dart';
import 'trips_page.dart';
import '../services/sound/sound.dart';
import 'screen_music.dart';

/// The weekly competition for every player, with its podium, and the
/// all-time XP ranking.
class CompetitionPage extends StatefulWidget {
  const CompetitionPage({super.key});

  @override
  State<CompetitionPage> createState() => _CompetitionPageState();
}

enum _Board { week, allTime }

class _CompetitionPageState extends State<CompetitionPage> {
  _Board _board = _Board.week;

  /// null = both countries.
  Country? _country;
  Future<List<Competitor>>? _week;
  Future<List<Competitor>>? _last;
  Future<List<LeaderEntry>>? _xp;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    if (!AuthService.instance.available) return;
    _week = Competition.instance.ranking(Competition.thisWeek);
    _last = Competition.instance.ranking(Competition.lastWeek, limit: 3);
    if (AuthService.instance.signedIn) {
      _xp = CloudSync.instance.flush().then((_) => CloudSync.instance.leaderboard(limit: 100));
    }
  }

  @override
  Widget build(BuildContext context) => ScreenMusic(MusicTrack.missionSelection, child: Scaffold(
    backgroundColor: const Color(0xFF0B0F1A),
    appBar: AppBar(backgroundColor: const Color(0xFF0B0F1A), title: Text(app.tr('Compétition', 'Competition'))),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: RefreshIndicator(
          onRefresh: () async {
            setState(_load);
            await _week;
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              const _WeekHeader(),
              const SizedBox(height: 12),
              SegmentedButton<_Board>(
                segments: [
                  ButtonSegment(value: _Board.week, icon: const Icon(Icons.emoji_events), label: Text(app.tr('Semaine', 'Week'))),
                  ButtonSegment(value: _Board.allTime, icon: const Icon(Icons.military_tech), label: Text(app.tr('Général', 'All time'))),
                ],
                selected: {_board},
                onSelectionChanged: (s) => setState(() => _board = s.first),
              ),
              const SizedBox(height: 10),
              if (_board == _Board.week) ...[
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text(app.tr('Tous', 'All')),
                      selected: _country == null,
                      onSelected: (_) => setState(() => _country = null),
                    ),
                    for (final c in Country.shown)
                      ChoiceChip(
                        avatar: CountryFlag(c, width: 22),
                        label: Text(app.t(c.name)),
                        selected: _country == c,
                        onSelected: (_) => setState(() => _country = c),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                _weekBoard(),
              ] else
                _xpBoard(),
            ],
          ),
        ),
      ),
    ),
  ));

  Widget _signIn(String text) {
    final auth = AuthService.instance;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFF131A2B), borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
          if (auth.available) ...[
            const SizedBox(height: 10),
            WideButton(app.tr('Se connecter', 'Sign in'), Icons.login, () {
              Navigator.of(context).popUntil((r) => r.isFirst);
              auth.showLogin();
            }),
          ],
        ],
      ),
    );
  }

  Widget _weekBoard() {
    if (_week == null) {
      return _signIn(app.tr('La compétition en ligne sera disponible une fois Firebase configuré.',
          'The online competition will be available once Firebase is configured.'));
    }
    return FutureBuilder<List<Competitor>>(
      future: _week,
      builder: (context, snap) {
        if (!snap.hasData && !snap.hasError) {
          return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
        }
        final offline = snap.hasError;
        final all = snap.data ?? const <Competitor>[];
        final list = _country == null ? all : all.where((c) => c.country == _country!.code).toList();
        final me = AuthService.instance.user?.uid;
        final myIndex = list.indexWhere((c) => c.uid == me);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Podium([
              for (final c in list.take(3)) (c.name, '${c.points} pts', c.city, _countryOf(c.country), c.uid == me),
            ]),
            if (offline)
              _MyLine(
                text: app.tr('Classement en ligne indisponible pour le moment (connexion ?). Tire vers le bas pour réessayer.',
                    'Online ranking unavailable right now (connection?). Pull down to retry.'),
              ),
            if (!Competition.instance.canPlay)
              _signIn(app.tr(
                'Tu as ${Competition.instance.myPoints} points cette semaine sur cet appareil. Connecte-toi pour entrer au classement.',
                'You have ${Competition.instance.myPoints} points this week on this device. Sign in to enter the ranking.',
              ))
            else if (myIndex < 0)
              _MyLine(
                text: app.tr(
                  'Tu n\'es pas encore classé. Passe un examen, une mission pro ou une étape de voyage !',
                  'Not ranked yet. Take an exam, a pro mission or a road-trip leg!',
                ),
              )
            else
              _MyLine(text: app.tr('Ta place : ${myIndex + 1}e · ${list[myIndex].points} pts', 'Your rank: #${myIndex + 1} · ${list[myIndex].points} pts')),
            const SizedBox(height: 8),
            for (var i = 3; i < list.length; i++)
              _RankRow(
                rank: i + 1,
                name: list[i].name,
                sub: '${list[i].city} · ${list[i].drives} ${app.tr('conduites', 'drives')} · ${list[i].wins} ${app.tr('réussies', 'passed')}',
                value: '${list[i].points} pts',
                country: _countryOf(list[i].country),
                me: list[i].uid == me,
              ),
            if (list.isEmpty && !offline)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(app.tr('Personne n\'a encore marqué de points cette semaine. Sois le premier !', 'Nobody has scored this week yet. Be the first!'),
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60)),
              ),
            const SizedBox(height: 12),
            _HowToScore(),
            const SizedBox(height: 12),
            _LastWeek(future: _last),
          ],
        );
      },
    );
  }

  Widget _xpBoard() {
    if (_xp == null) {
      return _signIn(app.tr('Connecte-toi pour voir le classement général et y figurer.', 'Sign in to see the all-time ranking and join it.'));
    }
    return FutureBuilder<List<LeaderEntry>>(
      future: _xp,
      builder: (context, snap) {
        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Text(app.tr('Classement indisponible pour le moment.', 'Ranking unavailable for now.'), textAlign: TextAlign.center),
          );
        }
        if (!snap.hasData) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
        final list = snap.data!;
        final me = AuthService.instance.user?.uid;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Podium([
              for (final e in list.take(3)) (e.name, '${e.xp} XP', '${app.tr('Niveau', 'Level')} ${e.level}', null, e.uid == me),
            ]),
            for (var i = 3; i < list.length; i++)
              _RankRow(
                rank: i + 1,
                name: list[i].name,
                sub: '${app.tr('Niveau', 'Level')} ${list[i].level}${list[i].licensed ? ' · 🪪' : ''}',
                value: '${list[i].xp} XP',
                me: list[i].uid == me,
              ),
          ],
        );
      },
    );
  }

  static Country? _countryOf(String code) {
    for (final c in Country.shown) {
      if (c.code == code) return c;
    }
    return null;
  }
}

class _WeekHeader extends StatelessWidget {
  const _WeekHeader();

  @override
  Widget build(BuildContext context) {
    final left = Competition.timeLeft;
    final d = left.inDays, h = left.inHours % 24;
    final start = Competition.weekStart();
    final end = start.add(const Duration(days: 6));
    String day(DateTime t) => '${t.day}/${t.month}';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(colors: [Color(0xFF7A4B00), Color(0xFF2A1A4A)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        border: Border.all(color: const Color(0x66FFC107)),
      ),
      child: Row(
        children: [
          glyph('🏆', size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(app.tr('Coupe Mopila de la semaine', 'Mopila weekly cup'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
                Text('${day(start)} → ${day(end)} · Congo', style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 4),
                Text(
                  app.tr('Fin dans $d j $h h', 'Ends in ${d}d ${h}h'),
                  style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Gold in the middle, silver on the left, bronze on the right.
class _Podium extends StatelessWidget {
  const _Podium(this.top);

  /// name, value, subtitle, country, is me.
  final List<(String, String, String, Country?, bool)> top;

  static const _colors = [Color(0xFFFFC107), Color(0xFFB0BEC5), Color(0xFFCD7F32)];
  static const _medals = ['🥇', '🥈', '🥉'];
  static const _heights = [120.0, 88.0, 66.0];

  @override
  Widget build(BuildContext context) {
    Widget step(int i) {
      final has = i < top.length;
      final e = has ? top[i] : null;
      return Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            glyph(_medals[i], size: i == 0 ? 44 : 34, dim: !has),
            const SizedBox(height: 4),
            Text(
              e?.$1 ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: i == 0 ? 16 : 14, color: e?.$5 == true ? const Color(0xFF82B1FF) : null),
            ),
            if (e != null)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (e.$4 != null) ...[CountryFlag(e.$4!, width: 16), const SizedBox(width: 4)],
                  Flexible(
                    child: Text(e.$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Colors.white60)),
                  ),
                ],
              ),
            const SizedBox(height: 6),
            Container(
              height: _heights[i],
              margin: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.topCenter,
              padding: const EdgeInsets.only(top: 10),
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [_colors[i].withValues(alpha: has ? 0.9 : 0.25), _colors[i].withValues(alpha: has ? 0.45 : 0.1)],
                ),
              ),
              child: Column(
                children: [
                  // Dark on a lit step, white on an empty (dimmed) one.
                  Text('${i + 1}',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: has ? const Color(0xFF14120A) : Colors.white70)),
                  if (e != null)
                    Text(e.$2, style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF14120A), fontSize: 12.5)),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: SizedBox(
        height: 240,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [step(1), step(0), step(2)]),
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({required this.rank, required this.name, required this.sub, required this.value, this.country, this.me = false});
  final int rank;
  final String name, sub, value;
  final Country? country;
  final bool me;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: me ? const Color(0xFF1B3A66) : const Color(0xFF131A2B),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        SizedBox(width: 34, child: Text('$rank', style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white70))),
        if (country != null) ...[CountryFlag(country!, width: 20), const SizedBox(width: 8)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.white54)),
            ],
          ),
        ),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFFFC107))),
      ],
    ),
  );
}

class _MyLine extends StatelessWidget {
  const _MyLine({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0x221155B5),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0x661155B5)),
    ),
    child: Text(text, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
  );
}

class _HowToScore extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: const Color(0xFF131A2B), borderRadius: BorderRadius.circular(16)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(app.tr('Comment marquer des points', 'How to score'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        const SizedBox(height: 6),
        Bullet(app.tr('Chaque examen, mission pro ou étape de voyage rapporte ta note en points (0 à 100).',
            'Every exam, pro mission or road-trip leg earns its score in points (0 to 100).')),
        Bullet(app.tr('+${Competition.passBonus} points si tu réussis.', '+${Competition.passBonus} points when you pass.')),
        Bullet(app.tr('La conduite libre ne compte pas. Le classement repart à zéro chaque lundi.',
            'Free driving does not count. The ranking restarts every Monday.')),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              avatar: const Icon(Icons.local_taxi, size: 18),
              label: Text(app.tr('Mission taxi', 'Taxi mission')),
              onPressed: () => startDrive(context, Mission(MissionKind.taxi, city: app.city)),
            ),
            ActionChip(
              avatar: const Icon(Icons.inventory_2, size: 18),
              label: Text(app.tr('Livraison', 'Delivery')),
              onPressed: () => startDrive(context, Mission(MissionKind.delivery, city: app.city)),
            ),
            ActionChip(
              avatar: const Icon(Icons.alt_route, size: 18),
              label: Text(app.tr('Voyager', 'Road trips')),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TripsPage())),
            ),
          ],
        ),
      ],
    ),
  );
}

class _LastWeek extends StatelessWidget {
  const _LastWeek({required this.future});
  final Future<List<Competitor>>? future;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Competitor>>(
    future: future,
    builder: (context, snap) {
      final list = snap.data;
      if (list == null || list.isEmpty) return const SizedBox();
      const medals = ['🥇', '🥈', '🥉'];
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFF131A2B), borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(app.tr('Champions de la semaine dernière', 'Last week\'s champions'), style: const TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            for (var i = 0; i < list.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    glyph(medals[i], size: 20),
                    const SizedBox(width: 8),
                    Expanded(child: Text('${list[i].name} · ${list[i].city}', maxLines: 1, overflow: TextOverflow.ellipsis)),
                    Text('${list[i].points} pts', style: const TextStyle(color: Color(0xFFFFC107), fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}
