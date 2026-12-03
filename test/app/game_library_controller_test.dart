import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moviehub/app/game_library_controller.dart';
import 'package:moviehub/core/games/game_library_store.dart';
import 'package:moviehub/core/system/platform_services.dart';
import 'package:path/path.dart' as p;

class _RecordingLauncher implements GameLauncher {
  final _exits = StreamController<GameExit>.broadcast(sync: true);
  String? launchId;
  int? playMilliseconds;
  int? saveMilliseconds;

  @override
  Stream<GameExit> get exits => _exits.stream;

  @override
  Future<bool> activate() async => true;

  @override
  Future<void> launch({
    required String id,
    required String executable,
    required int? playMilliseconds,
    required int saveMilliseconds,
    GameCountdownColors? colors,
  }) async {
    launchId = id;
    this.playMilliseconds = playMilliseconds;
    this.saveMilliseconds = saveMilliseconds;
  }

  void exit() => _exits.add(GameExit(launchId!, 1800000, forced: false));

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
    final preferences = GamePreferences(root: root, roundMinutes: 21);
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
}
