class GameInstallation {
  const GameInstallation({
    required this.id,
    required this.directoryId,
    required this.folder,
    required this.name,
    required this.executables,
    this.cover,
    this.backdrop,
    this.metadata,
  });

  final String id;
  final String directoryId;
  final String folder;
  final String name;
  final List<String> executables;
  final String? cover;
  final String? backdrop;
  final GameMetadata? metadata;
}

/// Older sources identify saved metadata only. New matches use RAWG or local
/// `game.json` files inside each game folder.
enum GameMetadataSource {
  igdb('IGDB'),
  theGamesDb('TheGamesDB'),
  rawg('RAWG'),
  local('本地资料');

  const GameMetadataSource(this.label);

  final String label;
}

class GameMetadata {
  const GameMetadata({
    required this.id,
    required this.title,
    this.source = GameMetadataSource.rawg,
    this.description = '',
    this.platforms = '',
    this.year,
    this.coverUrl,
    this.backdropUrl,
  });

  factory GameMetadata.fromJson(Map<String, Object?> json) => GameMetadata(
    id: json['id'] as int,
    title: json['title'] as String,
    source: GameMetadataSource.values.firstWhere(
      (source) => source.name == json['source'],
      orElse: () => GameMetadataSource.igdb,
    ),
    description: json['description'] as String? ?? '',
    platforms: json['platforms'] as String? ?? '',
    year: json['year'] as int?,
    coverUrl: json['coverUrl'] as String?,
    backdropUrl: json['backdropUrl'] as String?,
  );

  final int id;
  final String title;
  final GameMetadataSource source;
  final String description;
  final String platforms;
  final int? year;
  final String? coverUrl;
  final String? backdropUrl;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'source': source.name,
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
  GameMetadata? get metadata => installation.metadata ?? record.metadata;
  String get title {
    final localTitle = installation.metadata?.title.trim();
    if (localTitle != null && localTitle.isNotEmpty) {
      return localTitle;
    }
    final remoteTitle = record.metadata?.title.trim();
    if (remoteTitle != null && remoteTitle.isNotEmpty) {
      return remoteTitle;
    }
    return installation.name;
  }

  bool get canLaunch => installation.executables.contains(record.executable);
  bool get visibleToFamily => canLaunch && record.familyAllowed;
}
