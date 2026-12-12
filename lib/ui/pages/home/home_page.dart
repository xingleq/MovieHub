import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../app/home_shelf.dart';
import '../../../app/library_scope.dart';
import '../../../core/games/local_game.dart';
import '../../../core/images/image_cache_store.dart';
import '../../../core/media/media_item.dart';
import '../../../core/tmdb/tmdb_client.dart';
import '../../../theme/app_assets.dart';
import '../../../theme/app_tokens.dart';
import '../../games/game_card.dart';
import '../../games/rawg_attribution.dart';
import '../../widgets/cached_tmdb_image.dart';
import '../../widgets/message_banner.dart';
import '../../widgets/poster_placeholder.dart';
import 'widgets/lego_button.dart';
import 'widgets/movie_card.dart';

/// Responsive Apple-TV-like home surface. TMDB imagery stays photographic;
/// the block treatment is limited to controls, frames and focus feedback.
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.onOpenItem,
    required this.onPlayItem,
    required this.onGoToSettings,
    this.games = const [],
    this.scanningGames = false,
    this.hasGameRoot = false,
    this.onPlayGame,
    this.onOpenGame,
    this.gameMessage,
    this.gameMessageIsError = false,
    this.onCloseGameMessage,
  });

  final ValueChanged<MediaItem> onOpenItem;
  final ValueChanged<MediaItem> onPlayItem;
  final VoidCallback onGoToSettings;
  final List<LocalGame> games;
  final bool scanningGames;
  final bool hasGameRoot;
  final ValueChanged<LocalGame>? onPlayGame;
  final ValueChanged<LocalGame>? onOpenGame;
  final String? gameMessage;
  final bool gameMessageIsError;
  final VoidCallback? onCloseGameMessage;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _shelfController = ScrollController();
  Object? _focusedIdentity;
  String? _prefetchSignature;

  @override
  void dispose() {
    _shelfController.dispose();
    super.dispose();
  }

  void _handleShelfScroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_shelfController.hasClients) {
      return;
    }
    final delta = event.scrollDelta.dy != 0
        ? event.scrollDelta.dy
        : event.scrollDelta.dx;
    if (delta == 0) {
      return;
    }
    final position = _shelfController.position;
    final target = (position.pixels + delta * 1.15).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target != position.pixels) {
      _shelfController.jumpTo(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = LibraryScope.of(context);
    final media = controller.homeShelfItems;
    final candidates = buildHomeShelf(media, widget.games);
    if (candidates.isEmpty) {
      if (controller.loading || widget.scanningGames) {
        return const Center(
          child: CircularProgressIndicator(semanticsLabel: '正在读取本地库'),
        );
      }
      return _EmptyHome(
        message: widget.hasGameRoot
            ? '请在「本地库 → 管理游戏」确认启动程序并允许家庭游玩。'
            : controller.roots.isNotEmpty
            ? '影视目录已添加，请在「本地库」重新扫描。'
            : '在「本地库」添加影视目录或游戏目录，就可以从这里开始。',
        onGoToSettings: widget.onGoToSettings,
      );
    }

    _prefetchBackdrops(media);
    final selected = candidates
        .where((item) => item.identity == _focusedIdentity)
        .firstOrNull;
    final featured = selected ?? candidates.first;

    return LayoutBuilder(
      builder: (context, constraints) {
        final mediaSize = MediaQuery.sizeOf(context);
        final availableWidth = math.min(constraints.maxWidth, mediaSize.width);
        final availableHeight = math.min(
          constraints.maxHeight,
          mediaSize.height,
        );
        final compact = availableWidth < 1500;
        final short = availableHeight < 850;
        final horizontalPadding = compact ? 44.0 : 72.0;
        final shelfHeight = short ? 380.0 : 420.0;
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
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
                      begin: 1.035,
                      end: 1.0,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(
                  key: ValueKey<String>('home-backdrop:${featured.identity}'),
                  child: switch (featured.media) {
                    final MediaItem item => _TmdbBackdrop(item: item),
                    null => GameArtwork(game: featured.game!, backdrop: true),
                  },
                ),
              ),
            ),
            Positioned.fill(child: _BackdropScrim(compact: compact)),
            if (selected != null)
              Positioned(
                left: horizontalPadding,
                top: short ? 116 : 150,
                width: compact
                    ? math.min(520, constraints.maxWidth * 0.48)
                    : math.min(640, constraints.maxWidth * 0.42),
                child: AnimatedSwitcher(
                  duration: AppDurations.content,
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (currentChild, previousChildren) => Stack(
                    alignment: Alignment.topLeft,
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
                  child: KeyedSubtree(
                    key: ValueKey<String>('home-info:${selected.identity}'),
                    child: _buildInformation(selected, short),
                  ),
                ),
              ),
            if (controller.error != null || widget.gameMessage != null)
              Positioned(
                left: horizontalPadding,
                right: horizontalPadding,
                top: 92,
                child: MessageBanner(
                  icon: controller.error != null || widget.gameMessageIsError
                      ? Icons.error_outline
                      : Icons.schedule,
                  message: controller.error ?? widget.gameMessage!,
                  onClose: controller.error != null
                      ? controller.clearError
                      : widget.onCloseGameMessage,
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: shelfHeight,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppTokens.of(context).scrim.withValues(alpha: 0.0),
                      AppTokens.of(context).scrim.withValues(alpha: 0.62),
                      AppTokens.of(context).scrim.withValues(alpha: 0.94),
                    ],
                    stops: const [0, 0.34, 1],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        AppSpacing.sm,
                        horizontalPadding,
                        AppSpacing.sm,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 4,
                            height: 14,
                            decoration: BoxDecoration(
                              color: AppTokens.of(context).accent,
                              borderRadius: const BorderRadius.all(
                                Radius.circular(AppRadius.sm),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            '最近常玩与观看',
                            style: TextStyle(
                              color: AppTokens.of(
                                context,
                              ).brickHighlight.withValues(alpha: 0.92),
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              shadows: [
                                Shadow(
                                  color: AppTokens.of(context).scrim,
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            '共 ${candidates.length} 项',
                            style: TextStyle(
                              color: AppTokens.of(
                                context,
                              ).brickHighlight.withValues(alpha: 0.64),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          if (candidates.any(
                            (entry) =>
                                entry.game?.metadata?.source ==
                                GameMetadataSource.rawg,
                          ))
                            const RawgAttribution(onDarkBackdrop: true),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Listener(
                        onPointerSignal: _handleShelfScroll,
                        child: FocusTraversalGroup(
                          policy: ReadingOrderTraversalPolicy(),
                          child: ListView.separated(
                            controller: _shelfController,
                            clipBehavior: Clip.none,
                            padding: EdgeInsets.fromLTRB(
                              horizontalPadding - 15,
                              AppSpacing.xs,
                              horizontalPadding,
                              24,
                            ),
                            scrollDirection: Axis.horizontal,
                            itemCount: candidates.length,
                            findItemIndexCallback: (key) {
                              if (key is! ValueKey<Object>) {
                                return null;
                              }
                              final index = candidates.indexWhere(
                                (item) => item.identity == key.value,
                              );
                              return index < 0 ? null : index;
                            },
                            separatorBuilder: (context, index) =>
                                const SizedBox(width: AppSpacing.md),
                            itemBuilder: (context, index) {
                              final entry = candidates[index];
                              return _buildCard(entry, autofocus: index == 0);
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCard(HomeShelfEntry entry, {required bool autofocus}) {
    void onFocused() {
      if (_focusedIdentity != entry.identity) {
        setState(() => _focusedIdentity = entry.identity);
      }
    }

    final key = ValueKey<Object>(entry.identity);
    if (entry.media case final MediaItem item) {
      return MovieCard(
        key: key,
        item: item,
        autofocus: autofocus,
        onFocused: onFocused,
        onPlay: () => widget.onPlayItem(item),
        onOpenDetails: () => widget.onOpenItem(item),
      );
    }
    final game = entry.game!;
    return GameCard(
      key: key,
      game: game,
      autofocus: autofocus,
      onFocused: onFocused,
      onPlay: () => widget.onPlayGame?.call(game),
      onDetails: () => widget.onOpenGame?.call(game),
    );
  }

  Widget _buildInformation(HomeShelfEntry entry, bool compact) {
    if (entry.media case final MediaItem item) {
      return _MovieInformation(
        item: item,
        compact: compact,
        onPlay: () => widget.onPlayItem(item),
        onDetails: () => widget.onOpenItem(item),
      );
    }
    final game = entry.game!;
    final tokens = AppTokens.of(context);
    final metadata = game.metadata;
    final tags = <String>[
      '游戏',
      if (metadata?.year case final int year) '$year',
      if (metadata case GameMetadata(:final platforms)
          when platforms.isNotEmpty)
        platforms,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          game.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.headlineLarge?.copyWith(
            color: tokens.brickHighlight,
            fontSize: compact ? 40 : 48,
            height: 1.1,
            fontWeight: FontWeight.w700,
            shadows: [
              Shadow(color: tokens.scrim, blurRadius: 16),
              const Shadow(color: Colors.black87, blurRadius: 8),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [for (final tag in tags) _InfoTag(label: tag)],
        ),
        if (metadata case GameMetadata(:final description)
            when description.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            description,
            maxLines: compact ? 2 : 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: tokens.brickHighlight.withValues(alpha: 0.92),
              fontSize: compact ? 15 : 16,
              height: 1.6,
              shadows: [Shadow(color: tokens.scrim, blurRadius: 10)],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: LegoButton(
                label: '开始游戏',
                iconAsset: AppAssets.play,
                onPressed: () => widget.onPlayGame?.call(game),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              flex: 2,
              child: LegoButton(
                label: '详情',
                iconAsset: AppAssets.details,
                onPressed: () => widget.onOpenGame?.call(game),
                primary: false,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _prefetchBackdrops(List<MediaItem> candidates) {
    final urls = candidates
        .map((item) => item.backdropPath)
        .whereType<String>()
        .where((path) => path.isNotEmpty)
        .map(TmdbClient.backdropUrl)
        .toSet()
        .toList(growable: false);
    final signature = urls.join('|');
    if (signature == _prefetchSignature || urls.isEmpty) {
      return;
    }
    _prefetchSignature = signature;

    // Give the initially visible background first use of the connection, then
    // warm the remaining shelf artwork for focus/hover switches.
    unawaited(
      ImageCacheStore.instance.resolve(urls.first).then((_) {
        for (final url in urls.skip(1)) {
          unawaited(ImageCacheStore.instance.resolve(url));
        }
      }),
    );
  }
}

class _TmdbBackdrop extends StatelessWidget {
  const _TmdbBackdrop({required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    final path = item.backdropPath;
    return SizedBox.expand(
      child: CachedTmdbImage(
        url: path == null || path.isEmpty ? null : TmdbClient.backdropUrl(path),
        fit: BoxFit.cover,
        alignment: Alignment.center,
        placeholder: const BackdropPlaceholder(),
        retainPreviousImage: true,
      ),
    );
  }
}

class _BackdropScrim extends StatelessWidget {
  const _BackdropScrim({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, 0.46, 1],
              colors: [
                tokens.scrim.withValues(alpha: 0.10),
                tokens.scrim.withValues(alpha: 0.22),
                tokens.scrim.withValues(alpha: 0.85),
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              stops: compact ? const [0, 0.55, 1] : const [0, 0.48, 0.82],
              colors: [
                tokens.scrim.withValues(alpha: 0.72),
                tokens.scrim.withValues(alpha: 0.18),
                tokens.scrim.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MovieInformation extends StatelessWidget {
  const _MovieInformation({
    required this.item,
    required this.compact,
    required this.onPlay,
    required this.onDetails,
  });

  final MediaItem item;
  final bool compact;
  final VoidCallback onPlay;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final title = item.tmdbTitle ?? item.seriesTitle ?? item.title;
    final tags = <String>[
      if (item.releaseDate != null && item.releaseDate!.length >= 4)
        item.releaseDate!.substring(0, 4),
      if (item.tmdbMediaType == 'tv') '剧集' else '电影',
      ...?item.genres?.take(2),
      if (item.episodeLabel case final String label) label,
    ];
    final hasProgress = item.playbackProgress > 0;
    final remainingMinutes = item.playbackDurationMs > item.playbackPositionMs
        ? ((item.playbackDurationMs - item.playbackPositionMs) / 60000).ceil()
        : null;
    final progressParts = <String>[
      if (item.episodeLabel != null) item.episodeLabel!,
      if (remainingMinutes != null) '$remainingMinutes 分钟剩余',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.headlineLarge?.copyWith(
            color: tokens.brickHighlight,
            fontFamily: AppFonts.pixelChinese,
            fontSize: compact ? 40 : 52,
            height: 1.1,
            fontWeight: FontWeight.w700,
            shadows: [
              Shadow(color: tokens.scrim, blurRadius: 16),
              Shadow(color: Colors.black87, blurRadius: 8),
            ],
          ),
        ),
        if (item.tmdbTitle != null && item.title != item.tmdbTitle) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: tokens.brickHighlight.withValues(alpha: 0.82),
              fontSize: compact ? 15 : 18,
              shadows: [Shadow(color: tokens.scrim, blurRadius: 8)],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [for (final tag in tags) _InfoTag(label: tag)],
        ),
        if (item.overview case final String overview
            when overview.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(
            overview,
            maxLines: compact ? 2 : 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: tokens.brickHighlight.withValues(alpha: 0.94),
              fontSize: compact ? 15 : 17,
              height: 1.6,
              shadows: [Shadow(color: tokens.scrim, blurRadius: 10)],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: LegoButton(
                label: hasProgress ? '继续播放' : '开始播放',
                subtitle: progressParts.isEmpty
                    ? null
                    : progressParts.join(' · '),
                iconAsset: AppAssets.play,
                onPressed: onPlay,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              flex: 2,
              child: LegoButton(
                label: '详情',
                iconAsset: AppAssets.details,
                onPressed: onDetails,
                primary: false,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _InfoTag extends StatelessWidget {
  const _InfoTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs + 2,
      ),
      decoration: BoxDecoration(
        color: tokens.scrim.withValues(alpha: 0.45),
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.pill)),
        border: Border.all(
          color: tokens.brickHighlight.withValues(alpha: 0.65),
          width: 2,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: tokens.brickHighlight,
          fontSize: 14,
          fontWeight: FontWeight.w700,
          shadows: [Shadow(color: tokens.scrim, blurRadius: 4)],
        ),
      ),
    );
  }
}

class _EmptyHome extends StatelessWidget {
  const _EmptyHome({required this.message, required this.onGoToSettings});

  final String message;
  final VoidCallback onGoToSettings;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        const BackdropPlaceholder(),
        ColoredBox(color: tokens.background.withValues(alpha: 0.55)),
        Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Container(
              margin: const EdgeInsets.all(AppSpacing.xl),
              padding: const EdgeInsets.all(AppSpacing.xxl),
              decoration: BoxDecoration(
                color: tokens.surface.withValues(alpha: 0.94),
                borderRadius: const BorderRadius.all(
                  Radius.circular(AppRadius.xl),
                ),
                border: Border.all(color: tokens.cardBorder, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: tokens.hardShadow.withValues(alpha: 0.25),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: tokens.accent.withValues(alpha: 0.14),
                      borderRadius: const BorderRadius.all(
                        Radius.circular(AppRadius.lg),
                      ),
                    ),
                    child: Icon(
                      Icons.video_library_rounded,
                      size: 40,
                      color: tokens.accent,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    '欢迎来到 MovieHub',
                    style: Theme.of(context).textTheme.headlineMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: tokens.textSecondary, height: 1.6),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  SizedBox(
                    width: 220,
                    child: LegoButton(
                      label: '前往设置',
                      iconAsset: AppAssets.settings,
                      onPressed: onGoToSettings,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ),
      ],
    );
  }
}
