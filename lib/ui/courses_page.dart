import 'package:material_ui/material_ui.dart';

import '../content/lessons.dart';
import '../drive/city_exam.dart';
import '../world/regions.dart';
import 'code_page.dart';
import 'common.dart';
import 'launch.dart';
import '../services/sound/sound.dart';
import 'screen_music.dart';

/// The course: short lessons, each with a self-check and practice.
class CoursesPage extends StatelessWidget {
  const CoursesPage({super.key, this.pro = false});

  /// Show the professional lessons only.
  final bool pro;

  @override
  Widget build(BuildContext context) {
    final list = lessons.where((l) => l.pro == pro).toList();
    return ScreenMusic(MusicTrack.missionSelection, child: Scaffold(
      backgroundColor: const Color(0xFF0B0F1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0F1A),
        title: Text(pro ? app.tr('Cours : conduite professionnelle', 'Course: professional driving') : app.tr('Le cours', 'The course')),
      ),
      body: ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final done = list.where((l) => app.lessonDone(l.id)).length;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(value: list.isEmpty ? 0 : done / list.length, minHeight: 8),
              ),
              const SizedBox(height: 6),
              Text(
                app.tr('$done / ${list.length} leçons terminées', '$done / ${list.length} lessons finished'),
                style: const TextStyle(color: Colors.white60),
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < list.length; i++) _LessonTile(list[i], i + 1),
            ],
          );
        },
      ),
    ));
  }
}

class _LessonTile extends StatelessWidget {
  const _LessonTile(this.l, this.n);
  final Lesson l;
  final int n;

  @override
  Widget build(BuildContext context) {
    final done = app.lessonDone(l.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: const Color(0xFF131A2B),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LessonPage(lesson: l))),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: done ? const Color(0x8800E676) : Colors.white12),
            ),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(14)),
                  child: Text(l.icon, style: const TextStyle(fontSize: 28)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${app.tr('Leçon', 'Lesson')} $n · ${l.minutes} min', style: const TextStyle(fontSize: 12, color: Colors.white54)),
                      Text(app.t(l.title), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      Text(app.t(l.summary), style: const TextStyle(fontSize: 13, color: Colors.white70)),
                    ],
                  ),
                ),
                Icon(done ? Icons.check_circle : Icons.chevron_right, color: done ? const Color(0xFF00E676) : Colors.white38),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A lesson: parts to read, key points, a quick check, then practice.
class LessonPage extends StatefulWidget {
  const LessonPage({super.key, required this.lesson});
  final Lesson lesson;

  @override
  State<LessonPage> createState() => _LessonPageState();
}

class _LessonPageState extends State<LessonPage> {
  final Map<int, int> _picked = {};

  bool get _allRight => widget.lesson.checks.asMap().entries.every((e) => _picked[e.key] == e.value.correct);

  @override
  Widget build(BuildContext context) {
    final l = widget.lesson;
    return Scaffold(
      backgroundColor: const Color(0xFF0B0F1A),
      appBar: AppBar(backgroundColor: const Color(0xFF0B0F1A), title: Text(app.t(l.title))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
            children: [
              Text(l.icon, style: const TextStyle(fontSize: 48)),
              Text(app.t(l.summary), style: const TextStyle(color: Colors.white70, fontSize: 15)),
              const SizedBox(height: 14),
              for (final p in l.parts) ...[
                Text(app.t(p.heading), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(app.t(p.body), style: const TextStyle(fontSize: 15.5, height: 1.5)),
                const SizedBox(height: 16),
              ],
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0x221155B5),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0x661155B5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(app.tr('À retenir', 'Key points'), style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF82B1FF))),
                    const SizedBox(height: 6),
                    for (final k in l.keyPoints) Bullet(app.t(k), icon: Icons.check, color: const Color(0xFF82B1FF)),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(app.tr('Vérifie tes connaissances', 'Check yourself'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              for (var i = 0; i < l.checks.length; i++) _check(i, l.checks[i]),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: _allRight
                    ? () {
                        app.completeLesson(l.id);
                        setState(() {});
                      }
                    : null,
                icon: Icon(app.lessonDone(l.id) ? Icons.verified : Icons.check),
                label: Text(
                  app.lessonDone(l.id)
                      ? app.tr('Leçon terminée', 'Lesson finished')
                      : (_allRight ? app.tr('Valider la leçon (+25 XP)', 'Complete the lesson (+25 XP)') : app.tr('Réponds juste aux questions', 'Answer the questions correctly')),
                ),
              ),
              const SizedBox(height: 12),
              if (l.topic != null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => CodePage(practice: true, topic: l.topic)),
                  ),
                  icon: const Icon(Icons.quiz_outlined),
                  label: Text('${app.tr('S\'entraîner au code', 'Practise the code')} : ${app.t(l.topic!.label)}'),
                ),
              if (l.drive != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: () => l.drive == MissionKind.trip
                      ? startTrip(context, corridors.firstWhere((c) => c.country == app.country), 0)
                      : startDrive(context, Mission(l.drive!, city: app.city)),
                  icon: const Icon(Icons.directions_car),
                  label: Text('${app.tr('Mettre en pratique', 'Put into practice')} : ${app.t(l.drive!.label)}'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _check(int i, Check c) {
    final picked = _picked[i];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFF131A2B), borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(app.t(c.q), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 8),
          for (var a = 0; a < c.answers.length; a++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  backgroundColor: picked == a ? (a == c.correct ? const Color(0x3300E676) : const Color(0x33FF5252)) : null,
                  side: BorderSide(
                    color: picked == a ? (a == c.correct ? const Color(0xFF00E676) : const Color(0xFFFF5252)) : Colors.white24,
                  ),
                ),
                onPressed: () {
                  Sound.instance.clip(a == c.correct ? SoundClip.correctAnswer : SoundClip.wrongAnswer);
                  setState(() => _picked[i] = a);
                },
                child: Text(app.t(c.answers[a]), style: const TextStyle(color: Colors.white)),
              ),
            ),
          if (picked != null)
            Text(
              '${picked == c.correct ? '✅' : '❌'} ${app.t(c.why)}',
              style: TextStyle(color: picked == c.correct ? const Color(0xFF69F0AE) : const Color(0xFFFF8A80)),
            ),
        ],
      ),
    );
  }
}
