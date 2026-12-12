import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviehub/app/game_library_controller.dart';
import 'package:moviehub/app/library_controller.dart';
import 'package:moviehub/app/library_scope.dart';
import 'package:moviehub/app/settings_controller.dart';
import 'package:moviehub/app/settings_scope.dart';
import 'package:moviehub/core/games/game_library_store.dart';
import 'package:moviehub/core/media/media_item.dart';
import 'package:moviehub/core/media/media_library_store.dart';
import 'package:moviehub/core/system/platform_services.dart';
import 'package:moviehub/theme/app_theme.dart';
import 'package:moviehub/ui/pages/settings_page.dart';
import 'package:moviehub/ui/widgets/settings_action_row.dart';

class _MemoryLibraryStore implements MediaLibraryStorage {
  @override
  Future<MediaLibrarySnapshot> load() async => MediaLibrarySnapshot.empty;

  @override
  Future<void> save(MediaLibrarySnapshot snapshot) async {}

  @override
  Future<void> saveRoots(List<String> roots) async {}

  @override
  Future<void> upsertItems(Iterable<MediaItem> items) async {}
}

void main() {
  testWidgets('宽窄屏均逐行排列目录，方向键可以切换焦点并设置不限时间', (tester) async {
    final directory = Directory.systemTemp.createTempSync('moviehub-settings-');
    final gameStore = GameLibraryStore(storageDirectory: directory);
    final games = GameLibraryController(
      store: gameStore,
      launcher: const UnsupportedGameLauncher(),
    );
    final settings = SettingsController();
    final library = LibraryController(
      settings: settings,
      store: _MemoryLibraryStore(),
    );
    addTearDown(() {
      library.dispose();
      settings.dispose();
      games.dispose();
      directory.deleteSync(recursive: true);
    });
    await library.load();

    Future<void> pumpAt(Size size) async {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildDarkTheme(),
          home: Scaffold(
            body: LibraryScope(
              controller: library,
              child: SettingsScope(
                controller: settings,
                child: ListenableBuilder(
                  listenable: games,
                  builder: (context, _) => SettingsPage(games: games),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    addTearDown(() => tester.binding.setSurfaceSize(null));
    final films = find.widgetWithText(SettingsActionRow, '影视目录');
    final gamesDirectory = find.widgetWithText(SettingsActionRow, '游戏目录');
    for (final size in [const Size(1440, 900), const Size(760, 600)]) {
      await pumpAt(size);
      expect(find.byType(TabBar), findsNothing);
      expect(find.text('内容目录'), findsOneWidget);
      expect(find.text('游戏管理'), findsNothing);
      expect(tester.getTopLeft(films).dx, tester.getTopLeft(gamesDirectory).dx);
      expect(
        tester.getBottomLeft(films).dy,
        lessThanOrEqualTo(tester.getTopLeft(gamesDirectory).dy),
      );
      expect(tester.getSize(films).width, tester.getSize(gamesDirectory).width);
    }

    expect(tester.widget<SettingsActionRow>(films).autofocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('添加影视目录'), findsOneWidget);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pop();
    await tester.pumpAndSettle();

    await tester.tap(gamesDirectory);
    await tester.pumpAndSettle();
    expect(find.text('添加游戏目录'), findsOneWidget);
    navigator.pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('播放与时长'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('按轮计时'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(gameStore.loadPreferences().unlimitedPlay, isTrue);
    expect(find.text('每轮游玩时长'), findsNothing);
    await tester.tap(find.text('游戏时长限制'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('按轮计时'));
    await tester.pumpAndSettle();
    expect(gameStore.loadPreferences().unlimitedPlay, isFalse);
    expect(find.text('每轮游玩时长'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
