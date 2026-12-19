import 'package:material_ui/material_ui.dart';

import '../services/sound/sound.dart';
import 'common.dart';

/// Sound options: master switch, engine, road events, voice alerts, GPS
/// voice and volume, each with a short preview.
Future<void> showSoundSettings(BuildContext context) {
  Sound.instance.unlock();
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF131A2B),
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => const _SoundSheet(),
  );
}

class _SoundSheet extends StatelessWidget {
  const _SoundSheet();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final s = app.sound;
      Widget option(IconData icon, String title, String sub, bool value, void Function(bool) set, VoidCallback preview) =>
          ListTile(
            enabled: s.on,
            leading: Icon(icon, color: s.on && value ? const Color(0xFF2EE6A6) : Colors.white38),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(sub, style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: app.tr('Écouter', 'Preview'),
                  icon: const Icon(Icons.play_circle_outline),
                  onPressed: s.on && value ? preview : null,
                ),
                Switch(value: value, onChanged: s.on ? set : null),
              ],
            ),
          );

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(app.tr('Sons', 'Sound'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    secondary: Icon(s.on ? Icons.volume_up : Icons.volume_off),
                    title: Text(app.tr('Activer le son', 'Sound on'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    value: s.on,
                    onChanged: (v) {
                      app.setSound(on: v);
                      if (!v) Sound.instance.stopEngine();
                      Sound.instance.refreshMusic();
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        const Icon(Icons.volume_down, color: Colors.white54),
                        Expanded(
                          child: Slider(
                            value: s.volume,
                            onChanged: s.on
                                ? (v) {
                                    app.setSound(volume: v);
                                    Sound.instance.refreshMusic();
                                  }
                                : null,
                            onChangeEnd: (_) => Sound.instance.preview(Sfx.info),
                          ),
                        ),
                        Text('${(s.volume * 100).round()} %', style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
                  const Divider(color: Colors.white12),
                  option(
                    Icons.music_note_rounded,
                    app.tr('Musique', 'Music'),
                    app.tr('Musiques des menus et de la conduite', 'Menu and driving music'),
                    s.music,
                    (v) {
                      app.setSound(music: v);
                      Sound.instance.refreshMusic();
                    },
                    () => Sound.instance.clip(SoundClip.rewardPoints),
                  ),
                  option(
                    Icons.directions_car,
                    app.tr('Moteur', 'Engine'),
                    app.tr('Le bruit du moteur suit ta vitesse', 'Engine noise follows your speed'),
                    s.engine,
                    (v) {
                      app.setSound(engine: v);
                      if (!v) Sound.instance.stopEngine();
                    },
                    () => Sound.instance.preview(Sfx.horn),
                  ),
                  option(
                    Icons.notifications_active,
                    app.tr('Événements de la route', 'Road events'),
                    app.tr('Vitesse dépassée, collision, fautes, clignotant, klaxon, réussite',
                        'Speeding, crash, faults, indicator, horn, success'),
                    s.effects,
                    (v) => app.setSound(effects: v),
                    () => Sound.instance.preview(Sfx.overLimit),
                  ),
                  option(
                    Icons.record_voice_over,
                    app.tr('Voix de l\'inspecteur', 'Examiner voice'),
                    app.tr('Lit les alertes : fautes, vitesse, arrivée', 'Reads alerts aloud: faults, speed, arrival'),
                    s.voice,
                    (v) => app.setSound(voice: v),
                    Sound.instance.previewVoice,
                  ),
                  option(
                    Icons.navigation,
                    app.tr('Voix du GPS', 'GPS voice'),
                    app.tr('« Dans 50 mètres, tournez à droite »', '"In 50 metres, turn right"'),
                    s.gps,
                    (v) => app.setSound(gps: v),
                    Sound.instance.previewVoice,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
