import 'package:flutter/material.dart';

import '../../../../core/media/media_item.dart';
import '../../../../core/tmdb/tmdb_client.dart';
import '../../../../theme/app_tokens.dart';
import '../../../widgets/cached_tmdb_image.dart';
import '../../../widgets/gamepad_actions.dart';
import '../../../widgets/poster_play_button.dart';
import 'focus_scale.dart';

class MovieCard extends StatefulWidget {
  const MovieCard({
    super.key,
    required this.item,
    required this.onFocused,
    required this.onPlay,
    required this.onOpenDetails,
    this.autofocus = false,
  });

  static const double posterWidth = 180;
  static const double posterHeight = 270;

  final MediaItem item;
  final VoidCallback onFocused;
  final VoidCallback onPlay;
  final VoidCallback onOpenDetails;
  final bool autofocus;

  @override
  State<MovieCard> createState() => _MovieCardState();
}

class _MovieCardState extends State<MovieCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return SizedBox(
      width: 200,
      height: 300,
      child: Actions(
        actions: {
          GamepadPrimaryIntent: CallbackAction<GamepadPrimaryIntent>(
            onInvoke: (_) {
              widget.onPlay();
              return null;
            },
          ),
          GamepadDetailsIntent: CallbackAction<GamepadDetailsIntent>(
            onInvoke: (_) {
              widget.onOpenDetails();
              return null;
            },
          ),
        },
        child: FocusScale(
          autofocus: widget.autofocus,
          focusOnHover: true,
          onActivate: widget.onOpenDetails,
          onHighlightChanged: (highlighted) {
            if (highlighted) {
              widget.onFocused();
            }
          },
          builder: (context, status) {
            final highlighted = status.highlighted;
            return Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.topCenter,
              children: [
                Positioned(
                  top: 0,
                  child: MouseRegion(
                    onEnter: (_) => setState(() => _hovering = true),
                    onExit: (_) => setState(() => _hovering = false),
                    child: GestureDetector(
                      onTap: widget.onOpenDetails,
                      child: AnimatedContainer(
                        key: ValueKey(
                          'home-poster:${widget.item.sourceId}:${widget.item.path}',
                        ),
                        duration: AppDurations.hover,
                        curve: Curves.easeOutCubic,
                        width: MovieCard.posterWidth,
                        height: MovieCard.posterHeight,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: tokens.scrim.withValues(alpha: 0.35),
                          borderRadius: const BorderRadius.all(
                            Radius.circular(AppRadius.lg),
                          ),
                          border: Border.all(
                            color: highlighted
                                ? tokens.accent
                                : tokens.brickHighlight.withValues(alpha: 0.28),
                            width: highlighted ? 3.0 : 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: highlighted
                                  ? tokens.accent.withValues(alpha: 0.58)
                                  : tokens.scrim.withValues(alpha: 0.42),
                              blurRadius: highlighted ? 28 : 14,
                              spreadRadius: highlighted ? 1.5 : 0,
                              offset: Offset(0, highlighted ? 10 : 6),
                            ),
                            if (highlighted)
                              BoxShadow(
                                color: tokens.brickHighlight.withValues(
                                  alpha: 0.16,
                                ),
                                blurRadius: 12,
                                offset: const Offset(0, -1),
                              ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: const BorderRadius.all(
                            Radius.circular(AppRadius.md),
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              AnimatedScale(
                                scale: highlighted ? 1.04 : 1.0,
                                duration: AppDurations.content,
                                curve: Curves.easeOutCubic,
                                child: CachedTmdbImage(
                                  url:
                                      widget.item.posterPath == null ||
                                          widget.item.posterPath!.isEmpty
                                      ? null
                                      : TmdbClient.posterUrl(
                                          widget.item.posterPath!,
                                        ),
                                  cacheWidth: 360,
                                ),
                              ),
                              Positioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                height: 56,
                                child: IgnorePointer(
                                  child: AnimatedOpacity(
                                    opacity: highlighted ? 1.0 : 0.0,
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
                              if (widget.item.playbackProgress > 0)
                                Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Padding(
                                    padding: const EdgeInsets.all(5),
                                    child: ClipRRect(
                                      borderRadius: const BorderRadius.all(
                                        Radius.circular(AppRadius.sm),
                                      ),
                                      child: LinearProgressIndicator(
                                        value: widget.item.playbackProgress,
                                        minHeight: 6,
                                        color: tokens.accent,
                                        backgroundColor: tokens.brickHighlight
                                            .withValues(alpha: 0.72),
                                      ),
                                    ),
                                  ),
                                ),
                              AnimatedSwitcher(
                                duration: AppDurations.hover,
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                child: _hovering
                                    ? Container(
                                        key: const ValueKey('hover-play'),
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              tokens.scrim.withValues(
                                                alpha: 0.28,
                                              ),
                                              tokens.scrim.withValues(
                                                alpha: 0.64,
                                              ),
                                            ],
                                          ),
                                        ),
                                        child: Center(
                                          child: PosterPlayButton(
                                            key: ValueKey(
                                              'home-play:${widget.item.sourceId}:${widget.item.path}',
                                            ),
                                            onPressed: widget.onPlay,
                                          ),
                                        ),
                                      )
                                    : const SizedBox.shrink(
                                        key: ValueKey('idle'),
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 276,
                  left: 6,
                  right: 6,
                  child: AnimatedOpacity(
                    opacity: highlighted ? 1 : 0.88,
                    duration: AppDurations.hover,
                    child: Text(
                      widget.item.tmdbTitle ??
                          widget.item.seriesTitle ??
                          widget.item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: tokens.brickHighlight,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        shadows: [Shadow(color: tokens.scrim, blurRadius: 10)],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
