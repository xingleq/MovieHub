import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviehub/app/game_library_controller.dart';
import 'package:moviehub/core/games/local_game.dart';
import 'package:moviehub/core/games/rawg_client.dart';
import 'package:moviehub/core/system/platform_services.dart';
import 'package:moviehub/ui/games/game_settings_controls.dart';

class _RecordingClient extends RawgClient {
  final response = Completer<List<GameMetadata>>();
  ({String title, String key, String proxy})? request;

  @override
  Future<List<GameMetadata>> search({
    required String title,
    required String apiKey,
    String proxy = '',
  }) {
    request = (title: title, key: apiKey, proxy: proxy);
    return response.future;
  }
}

void main() {
  testWidgets('没有本地游戏时可以测试输入的密钥且不写入设置', (tester) async {
    final client = _RecordingClient();
    final games = GameLibraryController(
      launcher: const UnsupportedGameLauncher(),
      rawgClient: client,
    );
    addTearDown(games.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RawgApiKeyDialog(games: games, proxy: '127.0.0.1:7890'),
        ),
      ),
    );

    await tester.tap(find.text('测试连接'));
    await tester.pump();
    expect(find.text('请输入 RAWG API Key。'), findsOneWidget);
    expect(client.request, isNull);

    await tester.enterText(find.byType(TextField), ' example-key ');
    await tester.tap(find.text('测试连接'));
    await tester.pump();
    expect(find.text('正在查询 Super Mario Odyssey…'), findsOneWidget);
    expect(client.request, (
      title: 'Super Mario Odyssey',
      key: 'example-key',
      proxy: '127.0.0.1:7890',
    ));
    client.response.complete(const [
      GameMetadata(
        id: 115789,
        title: 'Super Mario Odyssey',

        platforms: 'Nintendo Switch',
        year: 2017,
      ),
    ]);
    await tester.pumpAndSettle();

    expect(
      find.text('连接成功，找到 Super Mario Odyssey · Nintendo Switch · 2017。'),
      findsOneWidget,
    );
    expect(games.games, isEmpty);
    expect(games.preferences.rawgApiKey, isEmpty);
  });
}
