import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../exam/categories.dart';
import '../exam/question_bank.dart';
import '../exam/road_signs.dart';
import 'common.dart';
import '../services/sound/sound.dart';

/// The highway-code test: an exam (40 questions, 35 to pass, no feedback
/// until the end) or practice by topic with the answer explained.
class CodePage extends StatefulWidget {
  const CodePage({super.key, this.practice = false, this.topic, this.category = LicenceCategory.b, this.series});
  final bool practice;

  /// Licence category whose course is used.
  final LicenceCategory category;

  /// A series of 10 (its index in [LicenceCategory.series]); null for the
  /// 40-question mock exam.
  final int? series;

  /// Practice: start straight away on this topic (from a course lesson).
  final Topic? topic;

  @override
  State<CodePage> createState() => _CodePageState();
}

class _CodePageState extends State<CodePage> {
  static const examSize = 40, examPass = 35, secondsPerQuestion = 30;

  bool get _isSeries => widget.series != null;
  int get passMark => _isSeries ? LicenceCategory.seriesPass : examPass;

  List<Question> _qs = [];
  final List<int?> _answers = [];
  int _i = 0;
  int? _picked;
  bool _revealed = false, _done = false, _started = false;
  Topic? _topic;
  Timer? _timer;
  int _left = secondsPerQuestion;
  final _rng = math.Random();

  /// Shuffled answer order per question.
  final List<List<int>> _order = [];

  @override
  void initState() {
    super.initState();
    if (widget.practice && widget.topic != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _start(topic: widget.topic);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start({Topic? topic}) {
    _topic = topic;
    final all = widget.category.pool;
    var pool = topic == null ? [...all] : all.where((q) => q.topic == topic).toList();
    pool.shuffle(_rng);
    if (_isSeries) {
      pool = [...widget.category.series[widget.series!]];
    } else if (widget.practice) {
      // Practice by topic: short rounds of 10 questions.
      pool = pool.take(LicenceCategory.seriesSize).toList();
    } else {
      // The category's own questions first, then the general ones.
      final own = [...widget.category.specific]..shuffle(_rng);
      pool = [...own.take(examSize ~/ 2), ...pool.where((q) => !own.take(examSize ~/ 2).contains(q))];
      // Draw 40, repeating the bank if needed, covering every topic.
      while (pool.length < examSize) {
        pool = [...pool, ...([...all]..shuffle(_rng))];
      }
      pool = pool.take(examSize).toList();
    }
    setState(() {
      _qs = pool;
      _answers
        ..clear()
        ..addAll(List.filled(pool.length, null));
      _order
        ..clear()
        ..addAll(pool.map((q) => List.generate(q.answers.length, (i) => i)..shuffle(_rng)));
      _i = 0;
      _picked = null;
      _revealed = false;
      _done = false;
      _started = true;
    });
    _resetTimer();
  }

  void _resetTimer() {
    _timer?.cancel();
    if (widget.practice) return;
    _left = secondsPerQuestion;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) _next();
    });
  }

  void _pick(int a) {
    if (_revealed) return;
    setState(() => _picked = a);
    if (widget.practice) {
      setState(() {
        _answers[_i] = a;
        _revealed = true;
      });
      app.event('code_answered');
      if (a == _qs[_i].correct) {
        Sound.instance.clip(SoundClip.correctAnswer);
        app.event('code_correct');
        app.addXp(2);
      } else {
        Sound.instance.clip(SoundClip.wrongAnswer);
      }
    }
  }

  void _next() {
    _answers[_i] = _picked ?? _answers[_i];
    if (_i + 1 >= _qs.length) {
      _timer?.cancel();
      setState(() => _done = true);
      final right = _correctCount;
      if (!widget.practice) {
        final answered = _answers.where((a) => a != null).length;
        if (answered > 0) app.event('code_answered', answered);
        if (right > 0) {
          app.event('code_correct', right);
          app.addXp(right * 4, L('$right bonnes réponses', '$right correct answers'));
        }
        if (_isSeries) {
          widget.category.record(app, widget.series!, right);
        } else if (widget.category == LicenceCategory.b) {
          app.event('code_exam');
          app.record(Stage.code, success: right >= passMark, score: right, perfect: right == _qs.length);
        } else {
          // Mock exams of the other categories: best score kept.
          final k = 'exam_${widget.category.name}';
          if (right > app.profile.stat(k)) app.profile.stats[k] = right;
          app.save();
        }
      } else {
        app.event('practice_done');
      }
      return;
    }
    setState(() {
      _i++;
      _picked = null;
      _revealed = false;
    });
    _resetTimer();
  }

  int get _correctCount {
    var n = 0;
    for (var k = 0; k < _qs.length; k++) {
      if (_answers[k] == _qs[k].correct) n++;
    }
    return n;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: Text(widget.practice
            ? app.tr('Révision du code', 'Code practice')
            : _isSeries
                ? '${app.tr('Code', 'Code')} ${widget.category.letter} · ${app.tr('Série', 'Series')} ${widget.series! + 1}'
                : '${app.tr('Examen du code', 'Code exam')} ${widget.category.letter}'),
        actions: const [Padding(padding: EdgeInsets.only(right: 8), child: LangSwitch())],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: !_started ? _intro() : (_done ? _results() : _question()),
          ),
        ),
      ),
    ),
  );

  Widget _intro() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      if (!widget.practice) ...[
        Text(_isSeries ? '${app.tr('Série', 'Series')} ${widget.series! + 1} · ${app.tr('permis', 'licence')} ${widget.category.letter}' : app.tr('Examen blanc', 'Mock exam'),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (_isSeries)
          Bullet(app.tr('${LicenceCategory.seriesSize} questions, toujours les mêmes pour cette série.', '${LicenceCategory.seriesSize} questions, always the same for this series.'))
        else
          Bullet(app.tr('$examSize questions tirées au hasard, tous thèmes confondus.', '$examSize random questions from every topic.')),
        Bullet(app.tr('$secondsPerQuestion secondes par question.', '$secondsPerQuestion seconds per question.')),
        Bullet(app.tr('Réussite à partir de $passMark bonnes réponses.', 'Pass with at least $passMark correct answers.')),
        Bullet(app.tr('La correction s\'affiche à la fin.', 'Answers are shown at the end.')),
        const SizedBox(height: 16),
        WideButton(_isSeries ? app.tr('Commencer la série', 'Start the series') : app.tr('Commencer l\'examen', 'Start the exam'), Icons.play_arrow, () => _start()),
      ] else ...[
        Text(app.tr('Choisis un thème', 'Pick a topic'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        WideButton(app.tr('Tous les thèmes', 'All topics'), Icons.all_inclusive, () => _start()),
        for (final t in Topic.values)
          WideButton(
            '${app.t(t.label)} (${questionBank.where((q) => q.topic == t).length})',
            Icons.topic,
            () => _start(topic: t),
            tonal: true,
          ),
      ],
    ],
  );

  Widget _question() {
    final q = _qs[_i];
    final order = _order[_i];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Text(
              '${app.tr('Question', 'Question')} ${_i + 1}/${_qs.length}',
              style: const TextStyle(color: Colors.white70),
            ),
            const Spacer(),
            if (!widget.practice)
              Chip(
                avatar: const Icon(Icons.timer, size: 18),
                label: Text('$_left s'),
                backgroundColor: _left <= 5 ? Colors.red.withValues(alpha: 0.4) : null,
              ),
            if (widget.practice) Text(app.t(q.topic.label), style: const TextStyle(color: Colors.white54)),
          ],
        ),
        LinearProgressIndicator(value: (_i + 1) / _qs.length),
        const SizedBox(height: 16),
        if (q.sign != null) Center(child: SignView(q.sign!, size: 130)),
        if (q.sign != null) const SizedBox(height: 16),
        Text(app.t(q.q), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, height: 1.3)),
        const SizedBox(height: 14),
        for (final (k, a) in order.indexed) _answer(String.fromCharCode(65 + k), a, q),
        if (_revealed) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: (_picked == q.correct ? Colors.green : Colors.red).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(app.t(q.why), style: const TextStyle(height: 1.35)),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: (widget.practice ? _revealed : _picked != null) ? _next : null,
          icon: const Icon(Icons.arrow_forward),
          label: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(_i + 1 >= _qs.length ? app.tr('Terminer', 'Finish') : app.tr('Valider', 'Next')),
          ),
        ),
      ],
    );
  }

  Widget _answer(String letter, int a, Question q) {
    final picked = _picked == a;
    Color? border;
    Color? fill;
    if (_revealed) {
      if (a == q.correct) {
        border = Colors.greenAccent;
        fill = Colors.green.withValues(alpha: 0.18);
      } else if (picked) {
        border = Colors.redAccent;
        fill = Colors.red.withValues(alpha: 0.18);
      }
    } else if (picked) {
      border = brandBlue;
      fill = brandBlue.withValues(alpha: 0.25);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Material(
        color: fill ?? Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _pick(a),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: border ?? Colors.white24, width: border != null ? 2 : 1),
            ),
            child: Row(
              children: [
                CircleAvatar(radius: 14, child: Text(letter, style: const TextStyle(fontSize: 13))),
                const SizedBox(width: 12),
                Expanded(child: Text(app.t(q.answers[a]), style: const TextStyle(fontSize: 16))),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _results() {
    final right = _correctCount;
    final ok = widget.practice ? right == _qs.length : right >= passMark;
    final wrong = [for (var k = 0; k < _qs.length; k++) if (_answers[k] != _qs[k].correct) k];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Icon(ok ? Icons.emoji_events : Icons.replay, size: 64, color: ok ? Colors.amber : Colors.white54),
        Text(
          '$right / ${_qs.length}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w900),
        ),
        Text(
          widget.practice
              ? app.tr('bonnes réponses', 'correct answers')
              : (ok
                  ? (_isSeries
                      ? app.tr('Série réussie ! La suivante est débloquée.', 'Series passed! The next one is unlocked.')
                      : widget.category == LicenceCategory.b
                          ? app.tr('Code réussi ! Le plateau est débloqué.', 'Code passed! The yard test is unlocked.')
                          : app.tr('Examen blanc réussi !', 'Mock exam passed!'))
                  : app.tr('Échec : il faut $passMark bonnes réponses.', 'Failed: you need $passMark correct answers.')),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 17, color: ok ? Colors.greenAccent : Colors.orangeAccent),
        ),
        const SizedBox(height: 16),
        WideButton(app.tr('Recommencer', 'Try again'), Icons.refresh, () => _start(topic: _topic)),
        WideButton(app.tr('Retour', 'Back'), Icons.home, () => Navigator.of(context).pop(), tonal: true),
        if (wrong.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(app.tr('Correction des erreurs', 'Your mistakes'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          for (final k in wrong) _review(_qs[k], _answers[k]),
        ],
      ],
    );
  }

  Widget _review(Question q, int? given) => Card(
    margin: const EdgeInsets.symmetric(vertical: 6),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (q.sign != null) Padding(padding: const EdgeInsets.only(right: 10), child: SignView(q.sign!, size: 52)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(app.t(q.q), style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                if (given != null)
                  Bullet(app.t(q.answers[given]), icon: Icons.close, color: Colors.redAccent)
                else
                  Bullet(app.tr('Pas de réponse', 'No answer'), icon: Icons.timer_off, color: Colors.white54),
                Bullet(app.t(q.answers[q.correct]), icon: Icons.check, color: Colors.greenAccent),
                const SizedBox(height: 4),
                Text(app.t(q.why), style: const TextStyle(color: Colors.white70, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
