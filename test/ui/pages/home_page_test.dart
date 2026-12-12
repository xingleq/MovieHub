import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviehub/app/home_shelf.dart';
import 'package:moviehub/app/library_controller.dart';
import 'package:moviehub/app/library_scope.dart';
import 'package:moviehub/app/settings_controller.dart';
import 'package:moviehub/core/media/media_item.dart';
import 'package:moviehub/core/games/local_game.dart';
import 'package:moviehub/core/media/media_library_store.dart';
import 'package:moviehub/core/media/sources/media_source.dart';
import 'package:moviehub/theme/app_assets.dart';
import 'package:moviehub/theme/app_theme.dart';
import 'package:moviehub/ui/pages/home_page.dart';
import 'package:moviehub/ui/widgets/gamepad_actions.dart';

class _MemoryLibraryStore implements MediaLibraryStorage {
  _MemoryLibraryStore(this.snapshot);

  MediaLibrarySnapshot snapshot;

  @override
  Future<MediaLibrarySnapshot> load() async => snapshot;

  @override
  Future<void> save(MediaLibrarySnapshot snapshot) async {
    this.snapshot = snapshot;
  }

  @override
  Future<void> saveRoots(List<String> roots) async {}

  @override
  Future<void> upsertItems(Iterable<MediaItem> items) async {}
}

void main() {
  test('同一首页按最后一次游戏或观看时间排序', () {
    final old = DateTime(2026, 12, 3, 10);
    final movie = _mediaItem().copyWith(lastPlayedAt: old);
    const installation = GameInstallation(
      id: 'mario',
      directoryId: '',
      folder: 'D:/Games/Mario',
      name: '马里奥',
      executables: ['Mario.exe'],
    );
    final game = LocalGame(
      installation,
      GameRecord(
        executable: 'Mario.exe',
        lastPlayedAt: old.add(const Duration(minutes: 5)),
      ),
    );

    expect(buildHomeShelf([movie], [game]).map((entry) => entry.identity), [
      game.id,
      movie.identity,
    ]);
    final watchedAgain = movie.copyWith(
      lastPlayedAt: old.add(const Duration(minutes: 10)),
    );
    expect(
      buildHomeShelf([watchedAgain], [game]).map((entry) => entry.identity),
      [movie.identity, game.id],
    );
  });

  testWidgets('首页卡片点击进详情，悬停播放按钮单独触发播放', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1366, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final item = _mediaItem();
    final settings = SettingsController();
    final library = LibraryController(
      settings: settings,
      store: _MemoryLibraryStore(
        MediaLibrarySnapshot(roots: const ['D:/Movies'], items: [item]),
      ),
    );
    addTearDown(() {
      library.dispose();
      settings.dispose();
    });
    await library.load();
    var detailOpens = 0;
    var plays = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildDarkTheme(),
        home: LibraryScope(
          controller: library,
          child: HomePage(
            onOpenItem: (_) => detailOpens++,
            onPlayItem: (_) => plays++,
            onGoToSettings: () {},
          ),
        ),
      ),
    );

    await tester.pump();
    final focusedContext = FocusManager.instance.primaryFocus!.context!;
    Actions.maybeInvoke(focusedContext, const GamepadPrimaryIntent());
    Actions.maybeInvoke(focusedContext, const GamepadDetailsIntent());
    expect(plays, 1);
    expect(detailOpens, 1);
    plays = 0;
    detailOpens = 0;

    final poster = find.byKey(
      ValueKey('home-poster:${item.sourceId}:${item.path}'),
    );
    final playButton = find.byKey(
      ValueKey('home-play:${item.sourceId}:${item.path}'),
    );
    expect(poster, findsOneWidget);
    expect(tester.getSize(poster).width, 180);
    expect(_assetImage(AppAssets.defaultPoster), findsOneWidget);
    expect(_assetImage(AppAssets.defaultBackdrop), findsOneWidget);

    await tester.tap(poster);
    expect(detailOpens, 1);
    expect(plays, 0);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(poster));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(playButton, findsOneWidget);
    expect(find.byTooltip('收藏'), findsNothing);

    await tester.tap(playButton);
    expect(detailOpens, 1);
    expect(plays, 1);

    await tester.binding.setSurfaceSize(const Size(1920, 1080));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('媒体库为空时首页使用默认背景', (tester) async {
    final settings = SettingsController();
    final library = LibraryController(
      settings: settings,
      store: _MemoryLibraryStore(
        const MediaLibrarySnapshot(roots: [], items: []),
      ),
    );
    addTearDown(() {
      library.dispose();
      settings.dispose();
    });
    await library.load();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildDarkTheme(),
        home: LibraryScope(
          controller: library,
          child: HomePage(
            onOpenItem: (_) {},
            onPlayItem: (_) {},
            onGoToSettings: () {},
          ),
        ),
      ),
    );

    expect(_assetImage(AppAssets.defaultBackdrop), findsOneWidget);
    expect(find.text('欢迎来到 MovieHub'), findsOneWidget);
  });

  testWidgets('鼠标移到其他游戏卡片时同步转移焦点，不会保留第一张卡片的选中框', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final settings = SettingsController();
    final library = LibraryController(
      settings: settings,
      store: _MemoryLibraryStore(
        const MediaLibrarySnapshot(roots: [], items: []),
      ),
    );
    addTearDown(() {
      library.dispose();
      settings.dispose();
    });
    await library.load();

    const firstGame = LocalGame(
      GameInstallation(
        id: 'odyssey',
        directoryId: '',
        folder: 'D:/Games/Odyssey',
        name: '超级马力欧 奥德赛',
        executables: ['Odyssey.exe'],
      ),
      GameRecord(executable: 'Odyssey.exe', familyAllowed: true),
    );
    const secondGame = LocalGame(
      GameInstallation(
        id: 'kart',
        directoryId: '',
        folder: 'D:/Games/Kart',
        name: '马力欧卡丁车8 豪华版',
        executables: ['Kart.exe'],
      ),
      GameRecord(executable: 'Kart.exe', familyAllowed: true),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildDarkTheme(),
        home: LibraryScope(
          controller: library,
          child: HomePage(
            onOpenItem: (_) {},
            onPlayItem: (_) {},
            onGoToSettings: () {},
            games: const [firstGame, secondGame],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final firstCard = find.byKey(const ValueKey<Object>('odyssey'));
    final secondCard = find.byKey(const ValueKey<Object>('kart'));
    final firstTitle = find.descendant(
      of: firstCard,
      matching: find.text('超级马力欧 奥德赛'),
    );
    final secondTitle = find.descendant(
      of: secondCard,
      matching: find.text('马力欧卡丁车8 豪华版'),
    );
    expect(Focus.of(tester.element(firstTitle)).hasFocus, isTrue);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(secondCard));
    await tester.pumpAndSettle();

    expect(Focus.of(tester.element(firstTitle)).hasFocus, isFalse);
    expect(Focus.of(tester.element(secondTitle)).hasFocus, isTrue);
  });
}

Finder _assetImage(String assetName) {
  return find.byWidgetPredicate(
    (widget) =>
        widget is Image &&
        widget.image is AssetImage &&
        (widget.image as AssetImage).assetName == assetName,
  );
}

MediaItem _mediaItem() {
  final now = DateTime(2026, 7, 20);
  return MediaItem(
    path: 'D:/Movies/test.mp4',
    sourceId: localMediaSourceId,
    title: '测试电影',
    extension: 'mp4',
    sizeBytes: 1024,
    modifiedAt: now,
    addedAt: now,
    favorite: false,
    following: false,
    seriesTitle: null,
    seasonNumber: null,
    episodeNumber: null,
    tmdbId: null,
    tmdbTitle: null,
    overview: null,
    posterPath: null,
    backdropPath: null,
    releaseDate: null,
    voteAverage: null,
    tmdbMediaType: null,
    genreIds: null,
    genres: null,
    directors: null,
    cast: null,
    runtimeMinutes: null,
    playbackPositionMs: 0,
    playbackDurationMs: 0,
    lastPlayedAt: null,
  );
}
