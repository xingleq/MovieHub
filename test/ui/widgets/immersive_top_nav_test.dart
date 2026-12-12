import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviehub/app/app_section.dart';
import 'package:moviehub/app/library_search.dart';
import 'package:moviehub/core/games/local_game.dart';
import 'package:moviehub/core/media/media_group.dart';
import 'package:moviehub/core/media/media_item.dart';
import 'package:moviehub/theme/app_theme.dart';
import 'package:moviehub/theme/app_tokens.dart';
import 'package:moviehub/ui/widgets/gamepad_actions.dart';
import 'package:moviehub/ui/widgets/immersive_top_nav.dart';

void main() {
  const installation = GameInstallation(
    id: 'mario',
    directoryId: '',
    folder: 'D:/Games/马力欧',
    name: '马力欧',
    executables: ['Mario.exe'],
  );
  const game = LocalGame(
    installation,
    GameRecord(
      executable: 'Mario.exe',
      familyAllowed: true,
      metadata: GameMetadata(id: 1, title: 'Super Mario'),
    ),
  );
  final film = MediaGroup(
    key: 'film',
    episodes: [
      MediaItem.fromJson({
        'path': 'D:/Movies/马力欧.mp4',
        'title': '马力欧电影',
        'extension': 'mp4',
        'sizeBytes': 120,
        'modifiedAt': '2026-01-01',
        'addedAt': '2026-01-01',
      }),
    ],
  );

  test('统一搜索匹配原始游戏目录名，并排除不可游玩的安装', () {
    final results = searchLibrary(
      ' 马力欧 ',
      groups: [film],
      games: const [
        LocalGame(installation, GameRecord(executable: 'Mario.exe')),
        LocalGame(installation, GameRecord(familyAllowed: true)),
        game,
      ],
    );
    expect(results, hasLength(2));
    expect(results.whereType<GameSearchResult>().single.game, same(game));
    expect(results.whereType<MediaSearchResult>().single.group, same(film));
  });

  testWidgets('手柄提交后聚焦首条结果，按确认键打开游戏结果', (tester) async {
    LibrarySearchResult? opened;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildDarkTheme(),
        home: Scaffold(
          body: ImmersiveTopNav(
            selected: AppSection.home,
            onSelected: (_) {},
            searchResults: [
              const GameSearchResult(game),
              MediaSearchResult(film),
            ],
            onSearch: (_) {},
            onOpenResult: (result) => opened = result,
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('搜索（Ctrl+K）'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '马力欧');
    final input = FocusManager.instance.primaryFocus!.context!;
    Actions.invoke(input, const GamepadSubmitIntent());
    await tester.pumpAndSettle();

    expect(find.text('马力欧电影'), findsOneWidget);
    final gameResult = tester.widget<ListTile>(
      find.widgetWithText(ListTile, 'Super Mario'),
    );
    expect(gameResult.focusNode?.hasPrimaryFocus, isTrue);
    Actions.invoke(
      FocusManager.instance.primaryFocus!.context!,
      const ActivateIntent(),
    );
    await tester.pumpAndSettle();
    expect(opened, isA<GameSearchResult>());
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('顶部导航只显示传入的栏目', (tester) async {
    AppSection? selected;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildDarkTheme(),
        home: Scaffold(
          body: ImmersiveTopNav(
            selected: AppSection.home,
            sections: const [
              AppSection.home,
              AppSection.movies,
              AppSection.settings,
            ],
            onSelected: (section) => selected = section,
            searchResults: const [],
            onSearch: (_) {},
            onOpenResult: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('首页'), findsOneWidget);
    expect(find.text('抽卡'), findsNothing);
    expect(find.text('电视剧'), findsNothing);
    await tester.tap(find.text('电影'));
    expect(selected, AppSection.movies);
  });

  testWidgets('搜索会将导航展开为输入框，确认后展示结果浮层', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    String? query;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildDarkTheme(),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: ImmersiveTopNav(
              selected: AppSection.home,
              onSelected: (_) {},
              searchResults: const [],
              onSearch: (value) => query = value,
              onOpenResult: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('首页'), findsOneWidget);
    final wordmark = tester.widget<Text>(
      find.byKey(const ValueKey('moviehub-wordmark')),
    );
    final wordmarkSpan = wordmark.textSpan! as TextSpan;
    final letterSpans = wordmarkSpan.children!.cast<TextSpan>();
    expect(letterSpans.map((span) => span.text).join(), 'MOVIEHUB');
    expect(letterSpans.map((span) => span.style!.color), [
      AppSection.home.color,
      AppSection.anime.color,
      AppSection.movies.color,
      AppSection.tv.color,
      AppSection.gacha.color,
      AppSection.favorites.color,
      AppSection.settings.color,
      AppSection.home.color,
    ]);
    final animationButton = tester.widget<TextButton>(
      find.widgetWithText(TextButton, '动画'),
    );
    final focusedOverlay = animationButton.style!.overlayColor!.resolve({
      WidgetState.focused,
    });
    expect(
      focusedOverlay,
      AppTokens.dark.brickHighlight.withValues(alpha: 0.1),
    );

    await tester.tap(find.byTooltip('搜索（Ctrl+K）'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('确认'), findsOneWidget);
    expect(find.text('首页'), findsNothing);

    await tester.enterText(find.byType(TextField), '哈利波特');
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();

    expect(query, '哈利波特');
    expect(find.text('没有找到匹配内容'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('首页'), findsOneWidget);
    expect(query, '');
  });

  testWidgets('顶部导航栏按栏目数量动态伸缩，宽屏下完整展示全部栏目含设置', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    AppSection? selected;

    Widget buildNav(List<AppSection> sections) => MaterialApp(
      theme: buildDarkTheme(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: ImmersiveTopNav(
            selected: AppSection.home,
            sections: sections,
            onSelected: (section) => selected = section,
            searchResults: const [],
            onSearch: (_) {},
            onOpenResult: (_) {},
          ),
        ),
      ),
    );

    await tester.pumpWidget(buildNav(AppSection.values));
    await tester.pumpAndSettle();

    final fullNavRect = tester.getRect(find.byType(ImmersiveTopNav));
    final settingsRect = tester.getRect(find.text('设置'));
    expect(settingsRect.right, lessThanOrEqualTo(fullNavRect.right));
    await tester.tap(find.text('设置'));
    expect(selected, AppSection.settings);

    await tester.pumpWidget(
      buildNav(const [AppSection.home, AppSection.movies, AppSection.settings]),
    );
    await tester.pumpAndSettle();

    final compactNavRect = tester.getRect(find.byType(ImmersiveTopNav));
    expect(compactNavRect.width, lessThan(fullNavRect.width));
  });
}
