import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../content/local_languages.dart';
import 'common.dart';
import '../services/sound/sound.dart';

/// "Apprendre dans ta langue": the road explained in Lingala, Kituba,
/// Lari, Vili and Téké.
class LanguagesPage extends StatelessWidget {
  const LanguagesPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(app.tr('Apprendre dans ta langue', 'Learn in your language'))),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              app.tr('Les mots et les règles de la route dans les langues du Congo. Choisis ta langue : '
                  'chaque phrase est donnée avec sa traduction en français.',
                  'Road words and rules in the languages of Congo. Pick yours: every phrase comes with its French translation.'),
              style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
            ),
            const SizedBox(height: 14),
            for (final l in localLanguages)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: const Color(0xFF131A2B),
                  borderRadius: BorderRadius.circular(16),
                  child: ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Colors.white24)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    leading: CircleAvatar(
                      backgroundColor: Duo.green,
                      child: Text(l.name.substring(0, 2), style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
                    ),
                    title: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
                    subtitle: Text(
                      '${l.where}\n${l.words.length} ${app.tr('mots', 'words')} · ${l.rules.length} ${app.tr('règles', 'rules')}'
                      '${app.profile.stat('lang_${l.id}') > 0 ? ' · ✅' : ''}',
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                    ),
                    isThreeLine: true,
                    trailing: const Icon(Icons.chevron_right, color: Colors.white),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LanguagePage(lang: l))),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class LanguagePage extends StatelessWidget {
  const LanguagePage({super.key, required this.lang});
  final LocalLanguage lang;

  @override
  Widget build(BuildContext context) {
    const h = TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Colors.white);
    return Scaffold(
      appBar: AppBar(title: Text(lang.name)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!lang.reviewed)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.amber.withValues(alpha: .6)),
                  ),
                  child: Text(
                    app.tr('Traduction en cours de relecture par des locuteurs natifs : tu parles ${lang.name} ? Aide-nous à l\'améliorer.',
                        'Translation being reviewed by native speakers: do you speak ${lang.name}? Help us improve it.'),
                    style: const TextStyle(color: Colors.amber, fontSize: 12.5),
                  ),
                ),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF0E5A36), Color(0xFF14233B)]),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lang.native, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white)),
                    const SizedBox(height: 4),
                    Text(lang.where, style: const TextStyle(color: Colors.white70)),
                    const SizedBox(height: 10),
                    Text('« ${lang.greeting} »', style: const TextStyle(fontSize: 16, fontStyle: FontStyle.italic, color: Duo.yellow)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(app.tr('Comment apprendre', 'How to learn'), style: h),
              const SizedBox(height: 6),
              Text(lang.howTo, style: const TextStyle(color: Colors.white, height: 1.45)),
              const SizedBox(height: 18),
              Text(app.tr('Les mots de la route', 'Road words'), style: h),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final w in lang.words) _FlipCard(word: w)],
              ),
              const SizedBox(height: 6),
              Text(app.tr('Touche une carte pour voir la traduction.', 'Tap a card to see the translation.'),
                  style: const TextStyle(color: Colors.white60, fontSize: 12)),
              if (lang.rules.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(app.tr('Les règles', 'The rules'), style: h),
                const SizedBox(height: 8),
                for (final r in lang.rules)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xFF131A2B), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white12)),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.icon, style: const TextStyle(fontSize: 24)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r.local, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Colors.white)),
                              const SizedBox(height: 3),
                              Text(r.fr, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              if (lang.words.length >= 4) ...[
                const SizedBox(height: 14),
                WideButton(app.tr('Petit quiz (5 questions)', 'Quick quiz (5 questions)'), Icons.quiz_rounded,
                    () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _QuizPage(lang: lang)))),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FlipCard extends StatefulWidget {
  const _FlipCard({required this.word});
  final Word word;

  @override
  State<_FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<_FlipCard> {
  bool _back = false;

  @override
  Widget build(BuildContext context) {
    final w = widget.word;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() => _back = !_back),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 150,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: _back ? Duo.blue : const Color(0xFF1B2D48),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_back ? w.fr : w.local, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: Colors.white)),
            if (!_back && w.say != null) Text('🔊 ${w.say}', style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
            if (_back) Text(w.local, style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
          ],
        ),
      ),
    );
  }
}

/// Five questions: what does this word mean?
class _QuizPage extends StatefulWidget {
  const _QuizPage({required this.lang});
  final LocalLanguage lang;

  @override
  State<_QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<_QuizPage> {
  final _rng = math.Random();
  late final List<Word> _qs = ([...widget.lang.words]..shuffle(_rng)).take(5).toList();
  int _i = 0, _right = 0;
  int? _picked;
  late List<String> _choices = _make();

  List<String> _make() {
    final w = _qs[_i];
    final others = widget.lang.words.where((x) => x.fr != w.fr).map((x) => x.fr).toList()..shuffle(_rng);
    return [w.fr, ...others.take(3)]..shuffle(_rng);
  }

  void _pick(int k) {
    if (_picked != null) return;
    final ok = _choices[k] == _qs[_i].fr;
    Sound.instance.clip(ok ? SoundClip.correctAnswer : SoundClip.wrongAnswer);
    setState(() {
      _picked = k;
      if (ok) _right++;
    });
  }

  void _next() {
    if (_i + 1 >= _qs.length) {
      setState(() => _i++);
      final app = AppState.instance;
      app.event('lang_${widget.lang.id}');
      app.event('lang_quiz');
      app.addXp(_right * 5, L('Quiz de ${widget.lang.name} : $_right/${_qs.length}', '${widget.lang.name} quiz: $_right/${_qs.length}'));
      return;
    }
    setState(() {
      _i++;
      _picked = null;
      _choices = _make();
    });
  }

  @override
  Widget build(BuildContext context) {
    final done = _i >= _qs.length;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.lang.name} · quiz')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: done
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_right >= 4 ? '🎉' : '💪', style: const TextStyle(fontSize: 56)),
                      Text('$_right / ${_qs.length}', style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: Colors.white)),
                      const SizedBox(height: 16),
                      WideButton(app.tr('Retour', 'Back'), Icons.arrow_back, () => Navigator.pop(context)),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('${_i + 1} / ${_qs.length}', style: const TextStyle(color: Colors.white70)),
                      const SizedBox(height: 8),
                      Text(app.tr('Que veut dire :', 'What does this mean:'), style: const TextStyle(color: Colors.white)),
                      Text('« ${_qs[_i].local} »', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Duo.yellow)),
                      const SizedBox(height: 16),
                      for (var k = 0; k < _choices.length; k++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: _picked == null
                                  ? const Color(0xFF1B2D48)
                                  : (_choices[k] == _qs[_i].fr ? Duo.green : (_picked == k ? Duo.red : const Color(0xFF1B2D48))),
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => _pick(k),
                            child: Text(_choices[k]),
                          ),
                        ),
                      if (_picked != null) WideButton(app.tr('Suivant', 'Next'), Icons.arrow_forward, _next),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
