import 'package:material_ui/material_ui.dart';

import '../services/music/music.dart';
import '../services/sound/sound.dart';
import 'common.dart';

MusicPlayer get _m => MusicPlayer.instance;

/// "Ma musique" page (from the home screen).
class MusicPage extends StatelessWidget {
  const MusicPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF0B0F1A),
    appBar: AppBar(backgroundColor: const Color(0xFF0B0F1A), title: Text(app.tr('Ma musique', 'My music'))),
    body: Center(
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: const MusicPanel()),
    ),
  );
}

/// The car radio as a bottom sheet, opened from the driving screen.
Future<void> showMusicSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  backgroundColor: const Color(0xFF131A2B),
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => SizedBox(
    height: MediaQuery.sizeOf(context).height * 0.8,
    child: const MusicPanel(),
  ),
);

/// Player controls, categories and the song list.
class MusicPanel extends StatefulWidget {
  const MusicPanel({super.key});

  @override
  State<MusicPanel> createState() => _MusicPanelState();
}

class _MusicPanelState extends State<MusicPanel> {
  @override
  void initState() {
    super.initState();
    _m.load();
  }

  Future<void> _add() async {
    final cat = await showDialog<SongCategory>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(app.tr('Quel genre de chansons ?', 'What kind of songs?')),
        children: [
          for (final c in SongCategory.values)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(c),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('${c.icon}  ${app.t(c.label)}', style: const TextStyle(fontSize: 16)),
              ),
            ),
        ],
      ),
    );
    if (cat == null) return;
    final n = await _m.add(cat);
    if (!mounted || n == 0) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(app.tr('$n chanson(s) ajoutée(s)', '$n song(s) added'))),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _m,
    builder: (context, _) {
      final q = _m.queue;
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          const _GameMusic(),
          const SizedBox(height: 12),
          _NowPlaying(),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ChoiceChip(label: Text(app.tr('Tout', 'All')), selected: _m.filter == null, onSelected: (_) => _m.setFilter(null)),
              for (final c in SongCategory.values)
                ChoiceChip(
                  label: Text('${c.icon} ${app.t(c.label)}'),
                  selected: _m.filter == c,
                  onSelected: (_) => _m.setFilter(c),
                ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: _add,
            icon: const Icon(Icons.library_add),
            label: Text(app.tr('Ajouter mes chansons', 'Add my songs')),
          ),
          const SizedBox(height: 6),
          Text(
            app.tr(
              'Choisis des fichiers audio sur ton téléphone ou ton ordinateur : chants religieux, rumba d\'antan, '
                  'tes artistes préférés… Ils restent sur ton appareil et ne sont envoyés nulle part.',
              'Pick audio files from your phone or computer: religious songs, classic rumba, your favourite artists… '
                  'They stay on your device and are never uploaded.',
            ),
            style: const TextStyle(color: Colors.white54, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          if (!_m.loaded)
            const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
          else if (q.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                app.tr('Aucune chanson ici pour l\'instant.', 'No songs here yet.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60),
              ),
            )
          else
            for (final s in q) _SongRow(s),
        ],
      );
    },
  );
}

/// The game's own music (the Mopila pack): on or off. The player's songs
/// below replace it while they play.
class _GameMusic extends StatelessWidget {
  const _GameMusic();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final s = app.sound;
      final on = s.on && s.music;
      return Container(
        decoration: BoxDecoration(color: const Color(0xFF131A2B), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)),
        child: SwitchListTile(
          secondary: Icon(on ? Icons.music_note_rounded : Icons.music_off_rounded, color: on ? const Color(0xFFFBDE4A) : Colors.white54),
          title: Text(app.tr('Musique Mopila', 'Mopila music'), style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(
            app.tr('La musique du jeu. Tes chansons ci-dessous la remplacent.', 'The game\'s music. Your songs below replace it.'),
            style: const TextStyle(fontSize: 12.5),
          ),
          value: on,
          onChanged: (v) {
            app.setSound(music: v, on: v ? true : null);
            Sound.instance.refreshMusic();
          },
        ),
      );
    },
  );
}

class _NowPlaying extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = _m.current;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(colors: [Color(0xFF3A1C71), Color(0xFF1155B5)]),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Text(s?.category.icon ?? '🎵', style: const TextStyle(fontSize: 34)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s?.title ?? app.tr('Rien en lecture', 'Nothing playing'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    if (s != null) Text(app.t(s.category.label), style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                  ],
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: app.tr('Aléatoire', 'Shuffle'),
                icon: Icon(Icons.shuffle, color: _m.shuffle ? const Color(0xFFFFC107) : Colors.white54),
                onPressed: _m.toggleShuffle,
              ),
              IconButton(iconSize: 32, icon: const Icon(Icons.skip_previous), onPressed: _m.previous),
              IconButton.filled(
                iconSize: 40,
                icon: Icon(_m.playing ? Icons.pause : Icons.play_arrow),
                onPressed: _m.queue.isEmpty ? null : _m.toggle,
              ),
              IconButton(iconSize: 32, icon: const Icon(Icons.skip_next), onPressed: _m.next),
              IconButton(
                tooltip: app.tr('Arrêter', 'Stop'),
                icon: const Icon(Icons.stop, color: Colors.white54),
                onPressed: _m.stop,
              ),
            ],
          ),
          Row(
            children: [
              const Icon(Icons.volume_down, color: Colors.white54, size: 20),
              Expanded(child: Slider(value: _m.volume, onChanged: _m.setVolume)),
              const Icon(Icons.volume_up, color: Colors.white54, size: 20),
            ],
          ),
        ],
      ),
    );
  }
}

class _SongRow extends StatelessWidget {
  const _SongRow(this.s);
  final Song s;

  @override
  Widget build(BuildContext context) {
    final now = identical(s, _m.current);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: now ? const Color(0xFF1B3A66) : const Color(0xFF131A2B),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        onTap: () => _m.play(s),
        leading: Icon(now && _m.playing ? Icons.graphic_eq : Icons.music_note, color: now ? const Color(0xFF2EE6A6) : Colors.white54),
        title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${s.category.icon} ${app.t(s.category.label)}', style: const TextStyle(fontSize: 12)),
        trailing: PopupMenuButton<Object>(
          icon: const Icon(Icons.more_vert),
          onSelected: (v) {
            if (v is SongCategory) {
              _m.recategorize(s, v);
            } else {
              _m.remove(s);
            }
          },
          itemBuilder: (_) => [
            for (final c in SongCategory.values)
              if (c != s.category) PopupMenuItem(value: c, child: Text('${c.icon} ${app.tr('Ranger dans', 'Move to')} ${app.t(c.label)}')),
            PopupMenuItem(value: 'delete', child: Text('🗑️ ${app.tr('Retirer', 'Remove')}')),
          ],
        ),
      ),
    );
  }
}
