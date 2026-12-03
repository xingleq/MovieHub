import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import 'local_game.dart';

class GameListing {
  const GameListing(this.games, {this.unreadable = false});

  final List<GameInstallation> games;
  final bool unreadable;
}

class GameScanner {
  const GameScanner();

  Future<GameListing> scan(String root) => Isolate.run(() => scanSync(root));

  static GameListing scanSync(String root) {
    if (root.isEmpty) {
      return const GameListing([]);
    }

    final games = <GameInstallation>[];
    var unreadable = false;
    try {
      final directory = Directory(p.normalize(p.absolute(root)));
      for (final folder
          in directory.listSync(followLinks: false).whereType<Directory>()) {
        try {
          final game = _scanFolder(folder);
          if (game != null) {
            games.add(game);
          }
        } on FileSystemException {
          unreadable = true;
        }
      }
    } on FileSystemException {
      unreadable = true;
    }
    games.sort((a, b) => a.id.compareTo(b.id));
    return GameListing(games, unreadable: unreadable);
  }

  static GameInstallation? _scanFolder(Directory folder) {
    final executables = <String>[];
    final art = <String, String>{};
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
          } else if (directory == folder &&
              const {'.jpg', '.jpeg', '.png', '.webp'}.contains(extension)) {
            art[p.basenameWithoutExtension(entity.path).toLowerCase()] =
                entity.path;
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
      id: name.toLowerCase(),
      folder: folder.path,
      name: name,
      executables: List.unmodifiable(executables),
      cover: art['cover'] ?? art['poster'],
      backdrop: art['background'] ?? art['backdrop'],
    );
  }

  Future<String> checkedExecutable(LocalGame game, String root) async {
    if (!game.canLaunch) {
      throw const FormatException('请先在游戏管理中确认启动程序。');
    }
    final library = await Directory(root).resolveSymbolicLinks();
    final folder = await Directory(
      game.installation.folder,
    ).resolveSymbolicLinks();
    final executable = await File(
      p.join(folder, game.record.executable!),
    ).resolveSymbolicLinks();
    if (!_isWithin(library, folder) ||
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
