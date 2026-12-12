import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moviehub/core/games/game_directory.dart';
import 'package:moviehub/core/games/game_library_store.dart';
import 'package:moviehub/core/games/game_scanner.dart';
import 'package:moviehub/core/games/local_game.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory directory;
  late GameLibraryStore store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('moviehub-games-');
    store = GameLibraryStore(storageDirectory: directory);
  });

  tearDown(() async {
    store.dispose();
    await directory.delete(recursive: true);
  });

  test('旧设置升级后保留 RAWG、游戏目录和时限，保存时移除停用凭据', () {
    final old = GamePreferences.fromJson({
      'root': 'games',
      'unlimitedPlay': true,
      'rawgApiKey': 'example-key',
      'igdbClientId': 'example-id',
      'igdbClientSecret': 'example-secret',
      'theGamesDbApiKey': 'example-old-key',
    });
    store.savePreferences(old);
    final loaded = store.loadPreferences();
    expect(loaded.rawgApiKey, 'example-key');
    expect(loaded.directories.single.path, 'games');
    expect(loaded.directories.single.id, GameDirectory.legacyId);
    expect(loaded.unlimitedPlay, isTrue);
    for (final key in [
      'igdbClientId',
      'igdbClientSecret',
      'theGamesDbApiKey',
    ]) {
      expect(loaded.toJson().containsKey(key), isFalse);
    }
  });

  test('旧资料按原来源显示，重新匹配后保存 RAWG 来源', () {
    for (final source in [null, 'theGamesDb', 'rawg']) {
      final match = GameMetadata.fromJson({
        'id': 42,
        'title': 'Game',
        if (source != null) 'source': source,
      });
      store.setMetadata('sample', match);
      final saved = store.loadRecords()['sample']!.metadata!;
      expect(saved.source.name, source ?? 'igdb');
      expect(saved.title, 'Game');
    }
  });

  test('同一个子目录的候选 EXE 归为一款游戏，确认记录随换盘保留', () async {
    final oldRoot = Directory(p.join(directory.path, 'old'));
    final setup = File(p.join(oldRoot.path, '游戏甲', 'Bin', '启动.EXE'));
    await setup.create(recursive: true);
    await File(p.join(oldRoot.path, '游戏甲', 'uninstall.exe')).create();
    await File(p.join(oldRoot.path, '忽略.exe')).create();
    const scanner = GameScanner();
    final oldDirectory = GameDirectory(id: 'test-library', path: oldRoot.path);
    final game = (await scanner.scan([oldDirectory])).games.single;
    expect(game.executables.length, 2);
    final executable = p.join('Bin', '启动.EXE');
    store.setExecutable(game.id, executable);
    store.setFamilyAllowed(game.id, true);
    store.recordLaunch(game.id, DateTime(2026, 12, 3));

    final newRoot = await oldRoot.rename(p.join(directory.path, 'new'));
    final newDirectory = GameDirectory(id: oldDirectory.id, path: newRoot.path);
    final moved = (await scanner.scan([newDirectory])).games.single;
    final entry = LocalGame(moved, store.loadRecords()[moved.id]!);
    expect(entry.visibleToFamily, isTrue);
    expect(
      await scanner.checkedExecutable(entry, newDirectory),
      endsWith(executable),
    );
    expect(entry.record.lastPlayedAt, DateTime(2026, 12, 3));
    store.setExecutable(game.id, 'uninstall.exe');
    expect(store.loadRecords()[moved.id]!.familyAllowed, isFalse);
  });

  test('切游戏、启动失败和重启均不会重置本轮额度', () {
    const preferences = GamePreferences();
    final started = DateTime(2026, 12, 3, 10);
    final first = store.reserve('first', preferences, started);
    expect(first.playMilliseconds, 1800000);
    expect(
      () => store.reserve('concurrent', preferences, started),
      throwsFormatException,
    );
    store.settle(first, 1200000, started.add(const Duration(minutes: 20)));

    final restart = GameLibraryStore(storageDirectory: directory);
    addTearDown(restart.dispose);
    final resumedAt = started.add(const Duration(minutes: 25));
    final failed = restart.reserve('failed', preferences, resumedAt);
    expect(failed.playMilliseconds, 600000);
    restart.cancelReservation(failed);
    final second = restart.reserve('second', preferences, resumedAt);
    expect(second.playMilliseconds, 600000);
    restart.settle(second, 630000, resumedAt.add(const Duration(seconds: 630)));
    expect(
      () => store.reserve(
        'daily-exhausted',
        preferences,
        started.add(const Duration(hours: 1)),
      ),
      throwsFormatException,
    );
    final tomorrow = DateTime(2026, 12, 4, 10);
    expect(
      store.reserve('next-day', preferences, tomorrow).playMilliseconds,
      1800000,
    );
  });

  test('未正常退出的进程保留原截止时间，恢复时按已完成的一轮处理', () {
    const preferences = GamePreferences(dailyRounds: 2);
    final now = DateTime(2026, 12, 3, 11);
    final lease = store.reserve('closing', preferences, now);
    expect(lease.expiresAt, now.add(const Duration(minutes: 31)));
    expect(
      store.budgetAt(now.add(const Duration(minutes: 20))).lease?.id,
      'closing',
    );
    final expired = store.budgetAt(now.add(const Duration(minutes: 32)));
    expect(expired.completedRounds, 1);
    expect(expired.restUntil, now.add(const Duration(minutes: 41)));
    expect(expired.lease, isNull);
  });

  test('扫描并保存游戏目录根目录的 game.json、cover 与 background，且优先于 RAWG', () async {
    final root = Directory(p.join(directory.path, 'games'));
    final gameFolder = Directory(p.join(root.path, 'MarioOdyssey'));
    await File(p.join(gameFolder.path, 'Mario.exe')).create(recursive: true);
    final externalCover = File(p.join(directory.path, 'art_cover.png'));
    final externalBg = File(p.join(directory.path, 'art_bg.webp'));
    await externalCover.writeAsBytes([1, 2, 3]);
    await externalBg.writeAsBytes([4, 5, 6]);

    const scanner = GameScanner();
    final source = GameDirectory(id: 'test-library', path: root.path);
    final initial = (await scanner.scan([source])).games.single;
    final updated = await scanner.saveLocalMetadata(
      installation: initial,
      title: '超级马力欧 奥德赛',
      year: 2017,
      platforms: 'Nintendo Switch',
      description: '3D 箱庭动作冒险游戏。',
      coverSourcePath: externalCover.path,
      backdropSourcePath: externalBg.path,
    );

    expect(updated.cover, endsWith('cover.png'));
    expect(updated.id, initial.id);
    expect(updated.backdrop, endsWith('background.webp'));
    expect(updated.metadata?.source, GameMetadataSource.local);
    expect(updated.metadata?.title, '超级马力欧 奥德赛');
    expect(updated.metadata?.year, 2017);
    expect(updated.metadata?.platforms, 'Nintendo Switch');
    expect(updated.metadata?.description, '3D 箱庭动作冒险游戏。');

    final rescanned = (await scanner.scan([source])).games.single;
    final withRemote = LocalGame(
      rescanned,
      const GameRecord(
        executable: 'Mario.exe',
        familyAllowed: true,
        metadata: GameMetadata(
          id: 99,
          title: 'English Title',
          description: 'English description',
          source: GameMetadataSource.rawg,
        ),
      ),
    );
    expect(withRemote.title, '超级马力欧 奥德赛');
    expect(withRemote.metadata?.source, GameMetadataSource.local);
    expect(withRemote.metadata?.description, '3D 箱庭动作冒险游戏。');
  });
}
