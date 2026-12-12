import 'dart:async';
import 'dart:math' as math;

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
                            game.metadata?.source == GameMetadataSource.rawg,
                      ) ||
                      controller.activeGame?.metadata?.source ==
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
    final metadata = game.metadata;
    final tags = [
      if (metadata?.year case final int year) '$year',
      if (metadata case GameMetadata(:final platforms)
          when platforms.isNotEmpty)
        platforms,
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final wide = maxWidth >= 900;
        final large = maxWidth >= 1400;
        final heroHeight = large ? 360.0 : 320.0;
        final coverHeight = large ? 264.0 : 228.0;
        final coverWidth = coverHeight * 2 / 3;
        final artworkWidth = wide
            ? math.min(maxWidth, math.max(heroHeight * 16 / 9, maxWidth * 0.58))
            : maxWidth;
        final infoMaxWidth = wide
            ? math.min(580.0, math.max(320.0, maxWidth * 0.44))
            : 620.0;

        final infoColumn = AnimatedSwitcher(
          duration: AppDurations.content,
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          layoutBuilder: (currentChild, previousChildren) => Stack(
            alignment: Alignment.centerLeft,
            children: [
              for (final child in previousChildren)
                IgnorePointer(child: ExcludeFocus(child: child)),
              ?currentChild,
            ],
          ),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: Column(
            key: ValueKey<String>('info:${game.id}'),
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                game.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  fontSize: large ? 34 : 28,
                  height: 1.15,
                  color: tokens.brickHighlight,
                  shadows: [Shadow(color: tokens.scrim, blurRadius: 14)],
                ),
              ),
              if (tags.isNotEmpty || game.record.favorite) ...[
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final tag in tags) _FeaturedTag(label: tag),
                    if (game.record.favorite)
                      _FeaturedTag(
                        label: '已收藏',
                        icon: Icons.favorite_rounded,
                        iconColor: tokens.brickRed,
                      ),
                  ],
                ),
              ],
              if (metadata case GameMetadata(:final description)
                  when description.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  description,
                  maxLines: wide ? 4 : 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.brickHighlight.withValues(alpha: 0.90),
                    fontSize: large ? 15 : 14,
                    height: 1.6,
                    shadows: [Shadow(color: tokens.scrim, blurRadius: 8)],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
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
                      backgroundColor: tokens.scrim.withValues(alpha: 0.52),
                      foregroundColor: tokens.brickHighlight,
                      side: BorderSide(
                        color: tokens.brickHighlight.withValues(alpha: 0.55),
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
        );

        final content = wide
            ? SizedBox(
                height: heroHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xxl,
                    vertical: AppSpacing.xl,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: coverWidth,
                        height: coverHeight,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border: Border.all(
                            color: tokens.brickHighlight.withValues(alpha: 0.35),
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: tokens.scrim.withValues(alpha: 0.55),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.lg - 2),
                          child: AnimatedSwitcher(
                            duration: AppDurations.content,
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            layoutBuilder: (currentChild, previousChildren) =>
                                Stack(
                                  fit: StackFit.expand,
                                  children: [...previousChildren, ?currentChild],
                                ),
                            transitionBuilder: (child, animation) =>
                                FadeTransition(
                                  opacity: animation,
                                  child: ScaleTransition(
                                    scale: Tween<double>(
                                      begin: 0.96,
                                      end: 1.0,
                                    ).animate(animation),
                                    child: child,
                                  ),
                                ),
                            child: KeyedSubtree(
                              key: ValueKey<String>('cover:${game.id}'),
                              child: GameArtwork(game: game, cacheWidth: 420),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xl),
                      Flexible(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: infoMaxWidth),
                          child: infoColumn,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 280),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: infoMaxWidth),
                      child: infoColumn,
                    ),
                  ),
                ),
              );

        return Container(
          decoration: BoxDecoration(
            color: tokens.scrim,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: tokens.cardBorder, width: 1.5),
            boxShadow: [
              BoxShadow(
                color: tokens.hardShadow.withValues(alpha: 0.25),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.xl - 1.5),
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: artworkWidth,
                  child: AnimatedSwitcher(
                    duration: AppDurations.backdrop,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (currentChild, previousChildren) => Stack(
                      fit: StackFit.expand,
                      children: [...previousChildren, ?currentChild],
                    ),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween<double>(
                          begin: 1.03,
                          end: 1.0,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: KeyedSubtree(
                      key: ValueKey<String>('backdrop:${game.id}'),
                      child: GameArtwork(game: game, backdrop: true),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: wide
                            ? [
                                tokens.scrim.withValues(alpha: 0.98),
                                tokens.scrim.withValues(alpha: 0.92),
                                tokens.scrim.withValues(alpha: 0.45),
                                tokens.scrim.withValues(alpha: 0.08),
                              ]
                            : [
                                tokens.scrim.withValues(alpha: 0.92),
                                tokens.scrim.withValues(alpha: 0.72),
                                tokens.scrim.withValues(alpha: 0.28),
                              ],
                        stops: wide
                            ? const [0, 0.42, 0.66, 1]
                            : const [0, 0.58, 1],
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          tokens.scrim.withValues(alpha: 0.14),
                          tokens.scrim.withValues(alpha: 0.0),
                          tokens.scrim.withValues(alpha: 0.35),
                        ],
                        stops: const [0, 0.5, 1],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 1.5,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            tokens.brickHighlight.withValues(alpha: 0.0),
                            tokens.brickHighlight.withValues(alpha: 0.32),
                            tokens.brickHighlight.withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                content,
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FeaturedTag extends StatelessWidget {
  const _FeaturedTag({required this.label, this.icon, this.iconColor});

  final String label;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs + 1,
      ),
      decoration: BoxDecoration(
        color: tokens.scrim.withValues(alpha: 0.48),
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.pill)),
        border: Border.all(
          color: tokens.brickHighlight.withValues(alpha: 0.45),
          width: 1.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon case final IconData iconData) ...[
            Icon(iconData, size: 14, color: iconColor ?? tokens.brickHighlight),
            const SizedBox(width: AppSpacing.xs),
          ],
          Text(
            label,
            style: TextStyle(
              color: tokens.brickHighlight,
              fontSize: 13,
              fontWeight: FontWeight.w700,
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
    final tokens = AppTokens.of(context);
    final metadata = game.metadata;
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
