import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/game_library_controller.dart';
import '../../core/games/local_game.dart';
import '../../theme/app_tokens.dart';
import '../games/game_card.dart';
import '../games/rawg_attribution.dart';
import '../widgets/jelly_button.dart';
import '../widgets/message_banner.dart';
import '../widgets/section_header.dart';

enum _GameFilter { all, recent, favorites }

class GamesPage extends StatefulWidget {
  const GamesPage({
    super.key,
    required this.games,
    required this.onManage,
    required this.onPlay,
    required this.onDetails,
  });

  final GameLibraryController games;
  final VoidCallback onManage;
  final ValueChanged<LocalGame> onPlay;
  final ValueChanged<LocalGame> onDetails;

  @override
  State<GamesPage> createState() => _GamesPageState();
}

class _GamesPageState extends State<GamesPage> {
  var _filter = _GameFilter.all;
  String? _featuredId;

  @override
  Widget build(BuildContext context) {
    final controller = widget.games;
    final tokens = AppTokens.of(context);
    final visible = controller.visibleGames;
    final recent =
        visible.where((game) => game.record.lastPlayedAt != null).toList()
          ..sort(
            (a, b) => b.record.lastPlayedAt!.compareTo(a.record.lastPlayedAt!),
          );
    final items = switch (_filter) {
      _GameFilter.all => [
        ...recent,
        ...visible.where((game) => game.record.lastPlayedAt == null),
      ],
      _GameFilter.recent => recent,
      _GameFilter.favorites =>
        visible.where((game) => game.record.favorite).toList(),
    };
    final featured =
        items.where((game) => game.id == _featuredId).firstOrNull ??
        items.firstOrNull;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          sliver: SliverList.list(
            children: [
              const SectionHeader(title: '游戏'),
              if (controller.error case final String error)
                MessageBanner(
                  icon: Icons.error_outline,
                  message: error,
                  onClose: controller.clearError,
                ),
              if (controller.notice case final String notice)
                MessageBanner(
                  icon: Icons.schedule,
                  message: notice,
                  onClose: controller.clearNotice,
                ),
              if (controller.scanning) const LinearProgressIndicator(),
              if (controller.activeGame case final LocalGame active)
                TextButton(
                  onPressed: () => unawaited(controller.activateGame()),
                  child: Text('返回正在运行的游戏 · ${active.title}'),
                ),
              const SizedBox(height: AppSpacing.md),
              if (featured != null)
                _FeaturedGame(
                  game: featured,
                  onPlay: () => widget.onPlay(featured),
                  onDetails: () => widget.onDetails(featured),
                )
              else
                Text(
                  visible.isEmpty
                      ? '还没有可用游戏。请在家长设置中添加游戏目录、确认启动程序并允许家庭游玩。'
                      : '这个列表暂时没有游戏。',
                  style: TextStyle(color: tokens.textSecondary),
                ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final (filter, title) in const [
                    (_GameFilter.all, '全部游戏'),
                    (_GameFilter.recent, '最近玩'),
                    (_GameFilter.favorites, '收藏游戏'),
                  ])
                    ChoiceChip(
                      label: Text(title),
                      selected: _filter == filter,
                      onSelected: (_) => setState(() => _filter = filter),
                    ),
                  TextButton(
                    onPressed: widget.onManage,
                    child: const Text('游戏管理'),
                  ),
                  if (items.any(
                        (game) =>
                            game.record.metadata?.source ==
                            GameMetadataSource.rawg,
                      ) ||
                      controller.activeGame?.record.metadata?.source ==
                          GameMetadataSource.rawg)
                    const RawgAttribution(),
                ],
              ),
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              mainAxisExtent: 300,
              crossAxisSpacing: AppSpacing.sm,
              mainAxisSpacing: AppSpacing.sm,
            ),
            itemCount: items.length,
            findChildIndexCallback: (key) {
              if (key is! ValueKey<String>) {
                return null;
              }
              final index = items.indexWhere((game) => game.id == key.value);
              return index < 0 ? null : index;
            },
            itemBuilder: (context, index) {
              final game = items[index];
              return GameCard(
                key: ValueKey(game.id),
                game: game,
                onPlay: () => widget.onPlay(game),
                onDetails: () => widget.onDetails(game),
                onFocused: () {
                  if (_featuredId != game.id) {
                    setState(() => _featuredId = game.id);
                  }
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _FeaturedGame extends StatelessWidget {
  const _FeaturedGame({
    required this.game,
    required this.onPlay,
    required this.onDetails,
  });

  final LocalGame game;
  final VoidCallback onPlay;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Stack(
        children: [
          Positioned.fill(child: GameArtwork(game: game, backdrop: true)),
          Positioned.fill(
            child: ColoredBox(color: tokens.scrim.withValues(alpha: 0.66)),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  game.title,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: tokens.brickHighlight,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (game.canLaunch)
                      JellyButton(
                        icon: Icons.play_arrow_rounded,
                        label: '开始游戏',
                        onPressed: onPlay,
                      ),
                    JellyButton(
                      icon: Icons.info_outline,
                      label: '游戏详情',
                      onPressed: onDetails,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum GameDetailsAction { play, favorite }

class GameDetailsDialog extends StatelessWidget {
  const GameDetailsDialog({super.key, required this.game});

  final LocalGame game;

  @override
  Widget build(BuildContext context) {
    final metadata = game.record.metadata;
    final tags = [
      if (metadata?.year case final int year) '$year',
      if (metadata case GameMetadata(
        :final platforms,
      ) when platforms.isNotEmpty)
        platforms,
    ];
    return AlertDialog(
      title: Text(game.title),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (tags.isNotEmpty) Text(tags.join(' · ')),
              if (metadata case GameMetadata(
                :final description,
              ) when description.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(description),
              ],
              if (!game.canLaunch) const Text('请在游戏管理中确认启动程序。'),
              const SizedBox(height: AppSpacing.md),
              AspectRatio(
                aspectRatio: 16 / 9,
                child: GameArtwork(game: game, backdrop: true),
              ),
              if (metadata?.source == GameMetadataSource.rawg)
                const RawgAttribution(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, GameDetailsAction.favorite),
          child: Text(game.record.favorite ? '取消收藏' : '收藏游戏'),
        ),
        if (game.canLaunch)
          JellyButton(
            icon: Icons.play_arrow_rounded,
            label: '开始游戏',
            onPressed: () => Navigator.pop(context, GameDetailsAction.play),
          ),
      ],
    );
  }
}
