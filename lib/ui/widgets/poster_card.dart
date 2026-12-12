import 'package:flutter/material.dart';

import '../../core/media/media_group.dart';
import '../../core/tmdb/tmdb_client.dart';
import '../../theme/app_assets.dart';
import '../../theme/app_tokens.dart';
import '../catalog/catalog_options.dart';
import 'cached_tmdb_image.dart';
import 'gamepad_actions.dart';
import 'hoverable.dart';
import 'poster_play_button.dart';
import 'poster_placeholder.dart';

/// Portrait poster card for a wall entry (movie or aggregated series):
/// hover-grow with candy glow, play-on-hover, favorite heart, watched badge,
/// episode-count chip and progress stripes. Never shows file paths.
class PosterCard extends StatelessWidget {
  const PosterCard({
    super.key,
    required this.group,
    required this.onOpenDetail,
    required this.onPlay,
    this.width,
  });

  final MediaGroup group;
  final VoidCallback onOpenDetail;
  final VoidCallback onPlay;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final rep = group.representative;

    final watched = group.isSeries
        ? group.allWatched
        : rep.playbackProgress >= 0.95;

    double? stripeValue;
    if (group.isSeries) {
      if (group.watchedCount > 0 && !group.allWatched) {
        stripeValue = group.watchedCount / group.episodes.length;
      }
    } else if (rep.playbackProgress > 0.01 && rep.playbackProgress < 0.95) {
      stripeValue = rep.playbackProgress;
    }

    final card = Actions(
      actions: {
        GamepadPrimaryIntent: CallbackAction<GamepadPrimaryIntent>(
          onInvoke: (_) {
            onPlay();
            return null;
          },
        ),
        GamepadDetailsIntent: CallbackAction<GamepadDetailsIntent>(
          onInvoke: (_) {
            onOpenDetail();
            return null;
          },
        ),
      },
      child: Hoverable(
        onActivate: onOpenDetail,
        showFocusFrame: false,
        liftOffset: -4.0,
        builder: (context, hovered) {
          return GestureDetector(
            onTap: onOpenDetail,
            onDoubleTap: onPlay,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: 2 / 3,
                  child: AnimatedContainer(
                    duration: AppDurations.hover,
                    curve: Curves.easeOutCubic,
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      borderRadius: const BorderRadius.all(
                        Radius.circular(AppRadius.md),
                      ),
                      border: Border.all(
                        color: hovered ? tokens.accent : tokens.cardBorder,
                        width: hovered ? 3 : 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: hovered
                              ? tokens.accent.withValues(alpha: 0.34)
                              : tokens.hardShadow.withValues(alpha: 0.14),
                          blurRadius: hovered ? 26 : 14,
                          spreadRadius: hovered ? 1 : 0,
                          offset: Offset(0, hovered ? 10 : 5),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(hovered ? 3 : 2),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.all(
                          Radius.circular(AppRadius.sm),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            AnimatedScale(
                              scale: hovered ? 1.05 : 1.0,
                              duration: AppDurations.content,
                              curve: Curves.easeOutCubic,
                              child: _PosterImage(posterPath: rep.posterPath),
                            ),
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              height: 48,
                              child: IgnorePointer(
                                child: AnimatedOpacity(
                                  opacity: hovered ? 1 : 0,
                                  duration: AppDurations.hover,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          tokens.brickHighlight.withValues(
                                            alpha: 0.22,
                                          ),
                                          tokens.brickHighlight.withValues(
                                            alpha: 0.0,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            AnimatedOpacity(
                              opacity: hovered ? 1 : 0,
                              duration: AppDurations.hover,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.black.withValues(alpha: 0.18),
                                      Colors.black.withValues(alpha: 0.65),
                                    ],
                                  ),
                                ),
                                child: Center(
                                  child: PosterPlayButton(onPressed: onPlay),
                                ),
                              ),
                            ),
                            if (rep.voteAverage != null && rep.voteAverage! > 0)
                              Positioned(
                                top: AppSpacing.sm,
                                right: AppSpacing.sm,
                                child: _RatingChip(score: rep.voteAverage!),
                              ),
                            Positioned(
                              top: AppSpacing.sm,
                              left: AppSpacing.sm,
                              child: Column(
                                children: [
                                  if (watched)
                                    _CornerBadge(
                                      child: Icon(
                                        Icons.check,
                                        size: 14,
                                        color: tokens.brickGreen,
                                      ),
                                    ),
                                  if (group.anyFavorite) ...[
                                    if (watched) const SizedBox(height: 4),
                                    _CornerBadge(
                                      child: Icon(
                                        Icons.favorite,
                                        size: 14,
                                        color: tokens.brickRed,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (group.isSeries)
                              Positioned(
                                right: AppSpacing.sm,
                                bottom: AppSpacing.sm + 6,
                                child: _EpisodeCountChip(group: group),
                              ),
                            if (stripeValue != null)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: _ProgressStripe(
                                  progress: stripeValue,
                                  accent: tokens.accent,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  group.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  _metadataLine(group),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: tokens.textSecondary, fontSize: 12),
                ),
              ],
            ),
          );
        },
      ),
    );

    if (width == null) {
      return card;
    }
    return SizedBox(width: width, child: card);
  }

  static String _metadataLine(MediaGroup group) {
    final rep = group.representative;
    final parts = [
      ?releaseYear(rep),
      if (group.isSeries) '全 ${group.episodes.length} 话' else ?rep.episodeLabel,
    ];
    if (parts.isEmpty) {
      return rep.extension.toUpperCase();
    }
    return parts.join(' · ');
  }
}

/// Pink score badge in the poster's top-right corner, per the design spec.
class _RatingChip extends StatelessWidget {
  const _RatingChip({required this.score});

  final double score;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: AppTokens.candyGradient),
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.pill)),
      ),
      child: Text(
        score.toStringAsFixed(1),
        style: const TextStyle(
          fontFamily: AppFonts.pixelLatin,
          fontSize: 11,
          color: Colors.white,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _EpisodeCountChip extends StatelessWidget {
  const _EpisodeCountChip({required this.group});

  final MediaGroup group;

  @override
  Widget build(BuildContext context) {
    final label = group.watchedCount > 0
        ? '${group.watchedCount}/${group.episodes.length}'
        : '${group.episodes.length} 集';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.pill)),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 10,
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _PosterImage extends StatelessWidget {
  const _PosterImage({required this.posterPath});

  final String? posterPath;

  @override
  Widget build(BuildContext context) {
    final path = posterPath;
    if (path == null || path.isEmpty) {
      return const PosterPlaceholder();
    }
    return CachedTmdbImage(url: TmdbClient.posterUrl(path), cacheWidth: 400);
  }
}

class _CornerBadge extends StatelessWidget {
  const _CornerBadge({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        shape: BoxShape.circle,
      ),
      child: child,
    );
  }
}

class _ProgressStripe extends StatelessWidget {
  const _ProgressStripe({required this.progress, required this.accent});

  final double progress;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 4,
      color: Colors.white.withValues(alpha: 0.25),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: progress.clamp(0, 1),
        heightFactor: 1,
        child: ColoredBox(color: accent),
      ),
    );
  }
}
