class GameDirectory {
  const GameDirectory({required this.id, required this.path});

  factory GameDirectory.fromJson(Map<String, Object?> json) =>
      GameDirectory(id: json['id'] as String, path: json['path'] as String);

  /// The original single directory keeps its unprefixed game record IDs.
  static const legacyId = '';

  final String id;
  final String path;

  Map<String, Object?> toJson() => {'id': id, 'path': path};

  static String gameId(String directoryId, String name) {
    final folderId = name.toLowerCase();
    return directoryId == legacyId ? folderId : '$directoryId|$folderId';
  }
}
