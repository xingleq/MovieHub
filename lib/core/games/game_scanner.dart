import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import 'game_directory.dart';
import 'local_game.dart';

class GameListing {
  const GameListing(this.games, {this.unreadableDirectoryIds = const {}});

  final List<GameInstallation> games;
  final Set<String> unreadableDirectoryIds;
}

class GameScanner {
  const GameScanner();

  static const localMetadataFileName = 'game.json';
  static const imageExtensions = {'.jpg', '.jpeg', '.png', '.webp'};

  Future<GameListing> scan(List<GameDirectory> directories) =>
      Isolate.run(() => _scanSync(directories));

  static GameListing _scanSync(List<GameDirectory> directories) {
    final unreadable = <String>{};
    final resolved = <String, (GameDirectory, Directory)>{};
    for (final directory in directories) {
      try {
        final path = Directory(directory.path).resolveSymbolicLinksSync();
        resolved.putIfAbsent(
          p.canonicalize(path),
          () => (directory, Directory(path)),
        );
      } on FileSystemException {
        unreadable.add(directory.id);
      }
    }
    final games = <GameInstallation>[];
    for (final (source, directory) in resolved.values) {
      try {
        for (final folder
            in directory.listSync(followLinks: false).whereType<Directory>()) {
          // A separately configured nested library owns its whole subtree.
          final folderKey = p.canonicalize(folder.path);
          if (resolved.keys.any(
            (root) => root == folderKey || p.isWithin(folderKey, root),
          )) {
            continue;
          }
          try {
            final game = _scanFolder(folder, source.id);
            if (game != null) {
              games.add(game);
            }
          } on FileSystemException {
            unreadable.add(source.id);
          }
        }
      } on FileSystemException {
        unreadable.add(source.id);
      }
    }
    games.sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return byName != 0 ? byName : a.id.compareTo(b.id);
    });
    return GameListing(games, unreadableDirectoryIds: unreadable);
  }

  static GameInstallation? _scanFolder(Directory folder, String directoryId) {
    final executables = <String>[];
    final art = <String, String>{};
    File? metadataFile;
    final directories = [folder];
    while (directories.isNotEmpty) {
      final directory = directories.removeLast();
      for (final entity in directory.listSync(followLinks: false)) {
        if (entity is Directory) {
          directories.add(entity);
        } else if (entity is File) {
          final extension = p.extension(entity.path).toLowerCase();
          if (extension == '.exe') {
            executables.add(p.relative(entity.path, from: folder.path));
          } else if (directory == folder) {
            final baseName = p.basename(entity.path).toLowerCase();
            if (baseName == localMetadataFileName) {
              metadataFile = entity;
            } else if (imageExtensions.contains(extension)) {
              art[p.basenameWithoutExtension(entity.path).toLowerCase()] =
                  entity.path;
            }
          }
        }
      }
    }
    if (executables.isEmpty) {
      return null;
    }
    executables.sort((a, b) {
      final byDepth = p.split(a).length.compareTo(p.split(b).length);
      return byDepth != 0
          ? byDepth
          : a.toLowerCase().compareTo(b.toLowerCase());
    });
    final name = p.basename(folder.path);
    return GameInstallation(
      id: GameDirectory.gameId(directoryId, name),
      directoryId: directoryId,
      folder: folder.path,
      name: name,
      executables: List.unmodifiable(executables),
      cover: art['cover'] ?? art['poster'],
      backdrop: art['background'] ?? art['backdrop'],
      metadata: metadataFile == null
          ? null
          : _readLocalMetadata(metadataFile, name),
    );
  }

  static GameMetadata? _readLocalMetadata(File file, String fallbackTitle) {
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) {
        return null;
      }
      final rawTitle = decoded['title'];
      final title = rawTitle is String && rawTitle.trim().isNotEmpty
          ? rawTitle.trim()
          : fallbackTitle;
      final rawDescription = decoded['description'];
      final description = rawDescription is String ? rawDescription.trim() : '';
      final rawPlatforms = decoded['platforms'];
      final platforms = switch (rawPlatforms) {
        final String value => value.trim(),
        final List values => values
            .whereType<String>()
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .join(' / '),
        _ => '',
      };
      final rawYear = decoded['year'];
      final year = switch (rawYear) {
        final int value when value > 0 => value,
        final String value => int.tryParse(value.trim()),
        _ => null,
      };
      return GameMetadata(
        id: 0,
        title: title,
        source: GameMetadataSource.local,
        description: description,
        platforms: platforms,
        year: year != null && year > 0 ? year : null,
      );
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Writes `game.json` and optional `cover.*` / `background.*` directly into
  /// the game's root folder, then returns the refreshed [GameInstallation].
  Future<GameInstallation> saveLocalMetadata({
    required GameInstallation installation,
    required String title,
    String description = '',
    String platforms = '',
    int? year,
    String? coverSourcePath,
    String? backdropSourcePath,
    bool removeCover = false,
    bool removeBackdrop = false,
  }) async {
    final folder = Directory(installation.folder);
    if (!await folder.exists()) {
      throw const FormatException('游戏目录不存在。');
    }

    if (removeCover) {
      await _deleteRootImages(folder, const {'cover', 'poster'});
    } else if (coverSourcePath != null && coverSourcePath.trim().isNotEmpty) {
      await _installRootImage(
        folder: folder,
        sourcePath: coverSourcePath.trim(),
        targetBaseName: 'cover',
        replaceNames: const {'cover', 'poster'},
      );
    }

    if (removeBackdrop) {
      await _deleteRootImages(folder, const {'background', 'backdrop'});
    } else if (backdropSourcePath != null &&
        backdropSourcePath.trim().isNotEmpty) {
      await _installRootImage(
        folder: folder,
        sourcePath: backdropSourcePath.trim(),
        targetBaseName: 'background',
        replaceNames: const {'background', 'backdrop'},
      );
    }

    final cleanTitle = title.trim();
    final cleanDescription = description.trim();
    final cleanPlatforms = platforms.trim();
    final payload = <String, Object?>{
      'title': cleanTitle.isEmpty ? installation.name : cleanTitle,
      if (year != null && year > 0) 'year': year,
      if (cleanPlatforms.isNotEmpty) 'platforms': cleanPlatforms,
      if (cleanDescription.isNotEmpty) 'description': cleanDescription,
    };
    final jsonFile = File(p.join(folder.path, localMetadataFileName));
    await jsonFile.writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
    );

    return _scanFolder(folder, installation.directoryId) ?? installation;
  }

  static Future<void> _installRootImage({
    required Directory folder,
    required String sourcePath,
    required String targetBaseName,
    required Set<String> replaceNames,
  }) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw const FormatException('所选图片文件不存在。');
    }
    final extension = p.extension(sourcePath).toLowerCase();
    if (!imageExtensions.contains(extension)) {
      throw const FormatException('仅支持 JPG、PNG、WEBP 格式的图片。');
    }
    final destinationPath = p.join(folder.path, '$targetBaseName$extension');
    final sameFile =
        p.normalize(source.absolute.path).toLowerCase() ==
        p.normalize(File(destinationPath).absolute.path).toLowerCase();
    await _deleteRootImages(
      folder,
      replaceNames,
      exceptPath: sameFile ? destinationPath : null,
    );
    if (!sameFile) {
      await source.copy(destinationPath);
    }
  }

  static Future<void> _deleteRootImages(
    Directory folder,
    Set<String> names, {
    String? exceptPath,
  }) async {
    final normalizedExcept = exceptPath == null
        ? null
        : p.normalize(File(exceptPath).absolute.path).toLowerCase();
    await for (final entity in folder.list(followLinks: false)) {
      if (entity is! File) {
        continue;
      }
      final ext = p.extension(entity.path).toLowerCase();
      final base = p.basenameWithoutExtension(entity.path).toLowerCase();
      if (!imageExtensions.contains(ext) || !names.contains(base)) {
        continue;
      }
      if (normalizedExcept != null &&
          p.normalize(entity.absolute.path).toLowerCase() == normalizedExcept) {
        continue;
      }
      await entity.delete();
    }
  }

  Future<String> checkedExecutable(LocalGame game, GameDirectory root) async {
    if (!game.canLaunch) {
      throw const FormatException('请先在游戏管理中确认启动程序。');
    }
    final library = await Directory(root.path).resolveSymbolicLinks();
    final folder = await Directory(
      game.installation.folder,
    ).resolveSymbolicLinks();
    final executable = await File(
      p.join(folder, game.record.executable!),
    ).resolveSymbolicLinks();
    if (game.installation.directoryId != root.id ||
        !_isWithin(library, folder) ||
        !_isWithin(folder, executable) ||
        p.extension(executable).toLowerCase() != '.exe' ||
        !await File(executable).exists()) {
      throw const FormatException('启动程序已移动，或位于游戏目录之外。');
    }
    return executable;
  }

  static bool _isWithin(String parent, String child) => p.isWithin(
    p.normalize(parent).toLowerCase(),
    p.normalize(child).toLowerCase(),
  );
}
