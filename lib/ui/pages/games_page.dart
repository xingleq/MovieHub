import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_section.dart';
import '../../app/game_library_controller.dart';
import '../../core/games/local_game.dart';
import '../../theme/app_assets.dart';
import '../../theme/app_tokens.dart';
import '../games/game_card.dart';
import '../games/rawg_attribution.dart';
import '../widgets/empty_state.dart';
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
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.lg,
            AppSpacing.xl,
            AppSpacing.lg,
          ),
          sliver: SliverList.list(
            children: [
              PageHeader(
                title: '游戏',
                iconAsset: AppAssets.play,
                accentColor: AppSection.games.color,
                subtitle: '共 ${visible.length} 款游戏',
                trailing: OutlinedButton.icon(
                  onPressed: widget.onManage,
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('游戏管理'),
                ),
              ),
              if (controller.error case final String error) ...[
                const SizedBox(height: AppSpacing.md),
                MessageBanner(
                  icon: Icons.error_outline,
                  message: error,
                  onClose: controller.clearError,
                ),
              ],
              if (controller.notice case final String notice) ...[
                const SizedBox(height: AppSpacing.md),
                MessageBanner(
                  icon: Icons.schedule,
                  message: notice,
                  onClose: controller.clearNotice,
                ),
              ],
              if (controller.scanning) ...[
                const SizedBox(height: AppSpacing.md),
                const LinearProgressIndicator(),
              ],
              if (controller.activeGame case final LocalGame active) ...[
                const SizedBox(height: AppSpacing.md),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: () => unawaited(controller.activateGame()),
                    icon: const Icon(Icons.sports_esports_rounded, size: 20),
                    label: Text('返回正在运行的游戏 · ${active.title}'),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              if (featured != null)
                _FeaturedGame(
                  game: featured,
                  onPlay: () => widget.onPlay(featured),
                  onDetails: () => widget.onDetails(featured),
                )
              else
                EmptyState(
                  icon: Icons.sports_esports_outlined,
                  accentColor: AppSection.games.color,
                  title: visible.isEmpty ? '还没有可用游戏' : '这个列表暂时没有游戏',
                  message: visible.isEmpty
                      ? '请在家长设置中添加游戏目录、确认启动程序并允许家庭游玩。'
                      : '切换上方筛选条件看看其他游戏。',
                ),
              const SizedBox(height: AppSpacing.lg),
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
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            0,
            AppSpacing.xl,
            AppSpacing.xxl,
          ),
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
    final metadata = game.record.metadata;
    final tags = [
      if (metadata?.year case final int year) '$year',
      if (metadata case GameMetadata(:final platforms)
          when platforms.isNotEmpty)
        platforms,
    ];
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: tokens.cardBorder, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: tokens.hardShadow.withValues(alpha: 0.25),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xl - 1.5),
        child: Stack(
          children: [
            Positioned.fill(child: GameArtwork(game: game, backdrop: true)),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      tokens.scrim.withValues(alpha: 0.9),
                      tokens.scrim.withValues(alpha: 0.62),
                      tokens.scrim.withValues(alpha: 0.25),
                    ],
                    stops: const [0, 0.55, 1],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      game.title,
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            color: tokens.brickHighlight,
                            shadows: [
                              Shadow(color: tokens.scrim, blurRadius: 12),
                            ],
                          ),
                    ),
                    if (tags.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        tags.join(' · '),
                        style: TextStyle(
                          color: tokens.brickHighlight.withValues(alpha: 0.82),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (metadata case GameMetadata(:final description)
                        when description.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.brickHighlight.withValues(alpha: 0.88),
                          fontSize: 14,
                          height: 1.5,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    Wrap(
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (game.canLaunch)
                          JellyButton(
                            icon: Icons.play_arrow_rounded,
                            label: '开始游戏',
                            tone: JellyTone.sunny,
                            onPressed: onPlay,
                          ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.black.withValues(
                              alpha: 0.42,
                            ),
                            foregroundColor: tokens.brickHighlight,
                            side: BorderSide(
                              color: tokens.brickHighlight.withValues(
                                alpha: 0.55,
                              ),
                              width: 1.5,
                            ),
                          ),
                          onPressed: onDetails,
                          icon: const Icon(Icons.info_outline, size: 20),
                          label: const Text('游戏详情'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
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
    final tokens = AppTokens.of(context);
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
              if (tags.isNotEmpty)
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final tag in tags)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm + 2,
                          vertical: AppSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.surfaceVariant,
                          borderRadius: const BorderRadius.all(
                            Radius.circular(AppRadius.sm),
                          ),
                          border: Border.all(color: tokens.cardBorder),
                        ),
                        child: Text(
                          tag,
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              if (metadata case GameMetadata(
                :final description,
              ) when description.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  description,
                  style: TextStyle(color: tokens.textSecondary, height: 1.6),
                ),
              ],
              if (!game.canLaunch) ...[
                const SizedBox(height: AppSpacing.md),
                const MessageBanner(
                  icon: Icons.info_outline,
                  message: '请在游戏管理中确认启动程序。',
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              ClipRRect(
                borderRadius: const BorderRadius.all(
                  Radius.circular(AppRadius.md),
                ),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: GameArtwork(game: game, backdrop: true),
                ),
              ),
              if (metadata?.source == GameMetadataSource.rawg) ...[
                const SizedBox(height: AppSpacing.xs),
                const RawgAttribution(),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
        OutlinedButton.icon(
          onPressed: () => Navigator.pop(context, GameDetailsAction.favorite),
          icon: Icon(
            game.record.favorite
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            size: 18,
            color: game.record.favorite ? tokens.brickRed : null,
          ),
          label: Text(game.record.favorite ? '取消收藏' : '收藏游戏'),
        ),
        if (game.canLaunch)
          JellyButton(
            icon: Icons.play_arrow_rounded,
            label: '开始游戏',
            tone: JellyTone.sunny,
            onPressed: () => Navigator.pop(context, GameDetailsAction.play),
          ),
      ],
    );
  }
}
