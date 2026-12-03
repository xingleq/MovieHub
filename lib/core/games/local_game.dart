class GameInstallation {
  const GameInstallation({
    required this.id,
    required this.folder,
    required this.name,
    required this.executables,
    this.cover,
    this.backdrop,
  });

  final String id;
  final String folder;
  final String name;
  final List<String> executables;
  final String? cover;
  final String? backdrop;
}

class GameMetadata {
  const GameMetadata({
    required this.id,
    required this.title,
    this.description = '',
    this.platforms = '',
    this.year,
    this.coverUrl,
    this.backdropUrl,
  });

  factory GameMetadata.fromJson(Map<String, Object?> json) => GameMetadata(
    id: json['id'] as int,
    title: json['title'] as String,
    description: json['description'] as String? ?? '',
    platforms: json['platforms'] as String? ?? '',
    year: json['year'] as int?,
    coverUrl: json['coverUrl'] as String?,
    backdropUrl: json['backdropUrl'] as String?,
  );

  final int id;
  final String title;
  final String description;
  final String platforms;
  final int? year;
  final String? coverUrl;
  final String? backdropUrl;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'platforms': platforms,
    'year': year,
    'coverUrl': coverUrl,
    'backdropUrl': backdropUrl,
  };
}

class GameRecord {
  const GameRecord({
    this.executable,
    this.familyAllowed = false,
    this.favorite = false,
    this.lastPlayedAt,
    this.metadata,
  });

  final String? executable;
  final bool familyAllowed;
  final bool favorite;
  final DateTime? lastPlayedAt;
  final GameMetadata? metadata;
}

class LocalGame {
  const LocalGame(this.installation, [this.record = const GameRecord()]);

  final GameInstallation installation;
  final GameRecord record;

  String get id => installation.id;
  String get title => record.metadata?.title ?? installation.name;
  bool get canLaunch => installation.executables.contains(record.executable);
  bool get visibleToFamily => canLaunch && record.familyAllowed;
}
