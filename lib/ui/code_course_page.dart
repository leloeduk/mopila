import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../exam/categories.dart';
import 'code_page.dart';
import 'common.dart';

/// The highway-code course: pick a licence category (A motorbike, B car,
/// C heavy goods, D bus), then pass its series of 10 questions one after
/// the other; the 40-question mock exam closes the course.
class CodeCoursePage extends StatefulWidget {
  const CodeCoursePage({super.key, this.initial = LicenceCategory.b});
  final LicenceCategory initial;

  @override
  State<CodeCoursePage> createState() => _CodeCoursePageState();
}

class _CodeCoursePageState extends State<CodeCoursePage> {
  late LicenceCategory _cat = widget.initial;

  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final c = _cat;
      final series = c.series;
      final done = c.passedCount(app);
      return Scaffold(
        backgroundColor: Duo.bg,
        appBar: AppBar(
          title: Text(app.tr('Code de la route', 'Highway code')),
          actions: const [Padding(padding: EdgeInsets.only(right: 8), child: LangSwitch())],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Text(app.tr('Choisis ton permis', 'Pick your licence'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Duo.sub, letterSpacing: 0.6)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final k in LicenceCategory.values)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: _CategoryChip(cat: k, selected: k == c, onTap: () => setState(() => _cat = k)),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                _Header(cat: c, done: done, total: series.length),
                const SizedBox(height: 14),
                for (var i = 0; i < series.length; i++) ...[
                  if (i % LicenceCategory.stageSize == 0) _StageHeader(cat: c, stage: LicenceCategory.stageOf(i)),
                  _SeriesTile(
                    cat: c,
                    index: i,
                    onTap: c.unlocked(app, i) ? () => _open(CodePage(category: c, series: i)) : null,
                  ),
                ],
                const SizedBox(height: 6),
                _ExamTile(cat: c, onTap: c.examUnlocked(app) ? () => _open(CodePage(category: c)) : null),
                const SizedBox(height: 10),
                WideButton(app.tr('Réviser par thème', 'Practise by topic'), Icons.menu_book_rounded,
                    () => _open(CodePage(practice: true, category: c)), tonal: true),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.cat, required this.selected, required this.onTap});
  final LicenceCategory cat;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? cat.color : Duo.card,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? Colors.white.withValues(alpha: .6) : Duo.line, width: selected ? 2 : 1.2),
        ),
        child: Column(
          children: [
            Text(cat.letter, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: selected ? Colors.white : cat.color)),
            Icon(cat.icon, size: 20, color: selected ? Colors.white : Duo.sub),
            const SizedBox(height: 2),
            Text(app.t(cat.label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: selected ? Colors.white : Duo.sub)),
          ],
        ),
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.cat, required this.done, required this.total});
  final LicenceCategory cat;
  final int done, total;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      gradient: LinearGradient(colors: [cat.color, Color.lerp(cat.color, Duo.bg, 0.55)!]),
    ),
    child: Row(
      children: [
        Container(
          width: 58,
          height: 58,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: Text(cat.letter, style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: cat.color)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${app.tr('Permis', 'Licence')} ${cat.letter} · ${app.t(cat.label)}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white)),
              Text(app.t(cat.about), style: const TextStyle(fontSize: 12.5, color: Colors.white70)),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: total == 0 ? 0 : done / total,
                  minHeight: 8,
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation(Colors.white),
                ),
              ),
              const SizedBox(height: 4),
              Text('$done / $total ${app.tr('séries réussies', 'series passed')}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
            ],
          ),
        ),
      ],
    ),
  );
}

/// "Étape 2 · Apprenti": a stage of the course (a few series), with its
/// progress and its reward.
class _StageHeader extends StatelessWidget {
  const _StageHeader({required this.cat, required this.stage});
  final LicenceCategory cat;
  final int stage;

  @override
  Widget build(BuildContext context) {
    final from = stage * LicenceCategory.stageSize;
    final to = (from + LicenceCategory.stageSize).clamp(0, cat.series.length);
    var done = 0;
    for (var i = from; i < to; i++) {
      if (cat.passed(app, i)) done++;
    }
    final complete = done == to - from;
    final open = cat.unlocked(app, from);
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 12, 2, 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: complete ? Duo.yellow : (open ? cat.color : Duo.line),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              '${app.tr('ÉTAPE', 'STAGE')} ${stage + 1}',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: complete ? Colors.black : Colors.white, letterSpacing: 0.8),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(app.t(LicenceCategory.stageName(stage)),
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Colors.white)),
          ),
          Text(complete ? '🏅' : '$done/${to - from}',
              style: TextStyle(fontWeight: FontWeight.w800, color: complete ? Duo.yellow : Duo.sub, fontSize: complete ? 20 : 13)),
          if (!complete) ...[
            const SizedBox(width: 6),
            Text('+120 XP', style: TextStyle(fontWeight: FontWeight.w800, color: Duo.yellow.withValues(alpha: open ? 1 : .5), fontSize: 12)),
          ],
        ],
      ),
    );
  }
}

class _SeriesTile extends StatelessWidget {
  const _SeriesTile({required this.cat, required this.index, required this.onTap});
  final LicenceCategory cat;
  final int index;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final best = cat.best(app, index);
    final passed = cat.passed(app, index);
    final locked = onTap == null;
    final accent = passed ? Duo.green : (locked ? Duo.line : cat.color);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Opacity(
        opacity: locked ? 0.55 : 1,
        child: ChunkyCard(
          onTap: onTap,
          border: accent,
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: accent.withValues(alpha: locked ? .3 : 1)),
                child: locked
                    ? const Icon(Icons.lock_rounded, color: Colors.white70, size: 22)
                    : passed
                        ? const Icon(Icons.check_rounded, color: Colors.white, size: 26)
                        : Text('${index + 1}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${app.tr('Série', 'Series')} ${index + 1}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                    Text(
                      locked
                          ? app.tr('Réussis la série $index pour débloquer', 'Pass series $index to unlock')
                          : '${LicenceCategory.seriesSize} questions · ${app.tr('réussite', 'pass')} ${LicenceCategory.seriesPass}/${LicenceCategory.seriesSize}',
                      style: const TextStyle(fontSize: 12.5, color: Duo.sub),
                    ),
                  ],
                ),
              ),
              if (best > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: (passed ? Duo.green : Duo.orange).withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('$best/${LicenceCategory.seriesSize}',
                      style: TextStyle(fontWeight: FontWeight.w900, color: passed ? Duo.green : Duo.orange)),
                )
              else if (!locked)
                const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 30),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExamTile extends StatelessWidget {
  const _ExamTile({required this.cat, required this.onTap});
  final LicenceCategory cat;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final locked = onTap == null;
    final passedB = cat == LicenceCategory.b && app.passed[Stage.code]!;
    return Opacity(
      opacity: locked ? 0.55 : 1,
      child: ChunkyCard(
        onTap: onTap,
        color: const Color(0xFF2B2410),
        border: Duo.yellow,
        child: Row(
          children: [
            Icon(locked ? Icons.lock_rounded : (passedB ? Icons.verified : Icons.emoji_events_rounded), color: Duo.yellow, size: 36),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${app.tr('Examen du code', 'Code exam')} ${cat.letter}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Duo.yellow)),
                  Text(
                    locked
                        ? app.tr('Réussis toutes les séries pour passer l\'examen', 'Pass every series to sit the exam')
                        : app.tr('40 questions · 35 bonnes réponses pour réussir', '40 questions · 35 correct to pass'),
                    style: const TextStyle(fontSize: 12.5, color: Duo.sub),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
