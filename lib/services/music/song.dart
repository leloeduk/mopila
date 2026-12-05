import '../../app_state.dart';

/// Kinds of songs the player sorts their music into.
enum SongCategory {
  religious('🙏', L('Chants religieux', 'Religious songs')),
  rumba('🎸', L("Rumba d'antan", 'Classic rumba')),
  modern('🎶', L('Musique actuelle', 'Today\'s music')),
  other('📻', L('Autres', 'Other'));

  const SongCategory(this.icon, this.label);
  final String icon;
  final L label;

  static SongCategory byName(String? n) => values.firstWhere((c) => c.name == n, orElse: () => other);
}

/// A song the player added from their own phone or computer.
class Song {
  Song(this.id, this.title, this.category, {this.path});
  final String id;
  String title;
  SongCategory category;

  /// Local file (phones). On the web, the file lives in the browser storage.
  final String? path;

  Map<String, Object?> toJson() => {'id': id, 'title': title, 'cat': category.name, 'path': path};

  static Song fromJson(Map<String, Object?> j) =>
      Song(j['id'] as String, j['title'] as String? ?? '?', SongCategory.byName(j['cat'] as String?), path: j['path'] as String?);
}

/// "Papa Wemba - Maria Valencia.mp3" → "Papa Wemba - Maria Valencia".
String songTitle(String fileName) {
  final dot = fileName.lastIndexOf('.');
  return (dot > 0 ? fileName.substring(0, dot) : fileName).replaceAll('_', ' ').trim();
}
