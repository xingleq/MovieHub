import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moviehub/app/game_library_controller.dart';
import 'package:moviehub/core/games/game_directory.dart';
import 'package:moviehub/core/games/game_library_store.dart';
import 'package:moviehub/core/system/platform_services.dart';
import 'package:path/path.dart' as p;

class _RecordingLauncher implements GameLauncher {
  final _exits = StreamController<GameExit>.broadcast(sync: true);
  String? launchId;
  String? runningId;
  String? executable;
  int? playMilliseconds;
  int? saveMilliseconds;

  @override
  Stream<GameExit> get exits => _exits.stream;

  @override
  Future<bool> activate() async => runningId != null;

  @override
  Future<String?> activeLaunchId() async => runningId;

  @override
  Future<void> launch({
    required String id,
    required String executable,
    required int? playMilliseconds,
    required int saveMilliseconds,
    GameCountdownColors? colors,
  }) async {
    launchId = id;
    runningId = id;
    this.executable = executable;
    this.playMilliseconds = playMilliseconds;
    this.saveMilliseconds = saveMilliseconds;
  }

  void exit() {
    runningId = null;
    _exits.add(GameExit(launchId!, 1800000, forced: false));
  }

  void crashWithoutEvent() {
    runningId = null;
  }

  Future<void> dispose() => _exits.close();
}

void main() {
  test('不限时间持续生效，允许用尽额度后启动，切回时保留原额度', () async {
    final directory = await Directory.systemTemp.createTemp(
      'moviehub-game-limit-',
    );
    final store = GameLibraryStore(storageDirectory: directory);
    final launcher = _RecordingLauncher();
    final now = DateTime(2026, 12, 3, 10);
    final controller = GameLibraryController(
      store: store,
      launcher: launcher,
      now: () => now,
    );
    addTearDown(() async {
      controller.dispose();
      await launcher.dispose();
      await directory.delete(recursive: true);
    });
    final root = p.join(directory.path, 'games');
    await File(p.join(root, 'sample', 'play.exe')).create(recursive: true);
    final preferences = GamePreferences.fromJson({
      'root': root,
      'roundMinutes': 21,
    });
    store.savePreferences(preferences);
    store.setExecutable('sample', 'play.exe');

    await controller.load();
    expect(await controller.launch(controller.games.single), isFalse);
    controller.setFamilyAllowed(controller.games.single, true);
    final game = controller.games.single;
    expect(await controller.launch(game), isTrue);
    expect(launcher.playMilliseconds, 21 * 60 * 1000);
    expect(launcher.saveMilliseconds, 60000);
    launcher.exit();
    expect(store.budgetAt(now).completedRounds, 1);
    expect(await controller.launch(game), isFalse);

    controller.savePreferences(preferences.copyWith(unlimitedPlay: true));
    await controller.load();
    expect(controller.preferences.unlimitedPlay, isTrue);
    expect(await controller.launch(game), isTrue);
    expect(launcher.playMilliseconds, isNull);
    expect(store.budgetAt(now).lease, isNull);
    launcher.exit();
    expect(store.budgetAt(now).completedRounds, 1);

    controller.savePreferences(
      controller.preferences.copyWith(unlimitedPlay: false),
    );
    expect(controller.preferences.roundMinutes, 21);
    expect(await controller.launch(game), isFalse);
  });

  test('多个目录中的同名游戏使用自己的启动文件和家庭权限', () async {
    final directory = await Directory.systemTemp.createTemp(
      'moviehub-game-directories-',
    );
    final store = GameLibraryStore(storageDirectory: directory);
    final launcher = _RecordingLauncher();
    final controller = GameLibraryController(store: store, launcher: launcher);
    addTearDown(() async {
      controller.dispose();
      await launcher.dispose();
      await directory.delete(recursive: true);
    });

    final steam = p.join(directory.path, 'Steam', 'steamapps', 'common');
    final epic = p.join(directory.path, 'Epic');
    final offline = p.join(directory.path, 'OfflineDrive');
    await File(p.join(steam, 'sample', 'play.exe')).create(recursive: true);
    final epicExecutable = File(p.join(epic, 'sample', 'play.exe'));
    await epicExecutable.create(recursive: true);
    store.savePreferences(
      GamePreferences.fromJson({'root': steam, 'unlimitedPlay': true}),
    );
    store.setExecutable('sample', 'play.exe');
    store.setFamilyAllowed('sample', true);
    store.setFavorite('sample', true);

    await controller.load();
    await controller.addDirectory(epic);
    await controller.addDirectory(offline);
    await controller.load();

    expect(controller.preferences.directories, hasLength(3));
    expect(controller.games, hasLength(2));
    expect(controller.unreadableDirectoryIds, {
      controller.preferences.directories.last.id,
    });
    final original = controller.visibleGames.single;
    expect(original.id, 'sample');
    expect(original.record.favorite, isTrue);
    final second = controller.games.singleWhere(
      (game) => game.id != original.id,
    );
    expect(second.visibleToFamily, isFalse);
    expect(second.record.favorite, isFalse);
    controller.setExecutable(second, 'play.exe');
    controller.setFamilyAllowed(
      controller.games.singleWhere((game) => game.id == second.id),
      true,
    );
    expect(await controller.launch(second), isTrue);
    expect(p.equals(launcher.executable!, epicExecutable.path), isTrue);
    launcher.exit();

    final moved = p.join(directory.path, 'MovedSteam');
    await Directory(steam).rename(moved);
    await controller.moveDirectory(GameDirectory.legacyId, moved);
    final movedGame = controller.games.singleWhere(
      (game) => game.id == original.id,
    );
    expect(movedGame.visibleToFamily, isTrue);
    expect(movedGame.record.favorite, isTrue);
    expect(await controller.launch(movedGame), isTrue);
    expect(
      p.equals(launcher.executable!, p.join(moved, 'sample', 'play.exe')),
      isTrue,
    );
    launcher.exit();

    await controller.removeDirectory(GameDirectory.legacyId);
    expect(controller.games.single.id, second.id);
    expect(await File(p.join(moved, 'sample', 'play.exe')).exists(), isTrue);
  });

  test('游戏被强制关闭或重启遗留租约时，核对原生无进程后自动结算并可继续启动', () async {
    final directory = await Directory.systemTemp.createTemp(
      'moviehub-game-orphan-lease-',
    );
    final store = GameLibraryStore(storageDirectory: directory);
    final launcher = _RecordingLauncher();
    var currentTime = DateTime(2026, 12, 3, 10, 0);
    final controller = GameLibraryController(
      store: store,
      launcher: launcher,
      now: () => currentTime,
    );
    addTearDown(() async {
      controller.dispose();
      await launcher.dispose();
      await directory.delete(recursive: true);
    });

    final root = p.join(directory.path, 'games');
    await File(p.join(root, 'mario', 'play.exe')).create(recursive: true);
    store.savePreferences(
      GamePreferences.fromJson({'root': root, 'roundMinutes': 30}),
    );
    store.setExecutable('mario', 'play.exe');
    store.setFamilyAllowed('mario', true);

    await controller.load();
    final game = controller.games.single;
    expect(await controller.launch(game), isTrue);
    expect(controller.playing, isTrue);

    // 模拟游戏 5 分钟后被外部强制关闭且未触发 exited 事件
    currentTime = DateTime(2026, 12, 3, 10, 5);
    launcher.crashWithoutEvent();

    expect(await controller.launch(game), isTrue);
    expect(controller.error, isNull);
    expect(launcher.playMilliseconds, 25 * 60 * 1000);

    // 模拟游戏 10 分钟后进程和应用一起强关，重新打开新控制器时数据库仍残留 lease
    currentTime = DateTime(2026, 12, 3, 10, 15);
    launcher.crashWithoutEvent();

    final reopenedLauncher = _RecordingLauncher();
    final reopenedStore = GameLibraryStore(storageDirectory: directory);
    final reopened = GameLibraryController(
      store: reopenedStore,
      launcher: reopenedLauncher,
      now: () => currentTime,
    );
    addTearDown(() async {
      reopened.dispose();
      await reopenedLauncher.dispose();
    });

    await reopened.load();
    expect(reopenedStore.pendingLease(currentTime), isNull);
    expect(await reopened.launch(reopened.games.single), isTrue);
    expect(reopened.error, isNull);
    expect(reopenedLauncher.playMilliseconds, 15 * 60 * 1000);
  });
}
