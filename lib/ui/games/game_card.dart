import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/games/local_game.dart';
import '../../theme/app_tokens.dart';
import '../pages/home/widgets/focus_scale.dart';
import '../widgets/cached_tmdb_image.dart';
import '../widgets/gamepad_actions.dart';
import '../widgets/poster_placeholder.dart';

class GameArtwork extends StatelessWidget {
  const GameArtwork({
    super.key,
    required this.game,
    this.backdrop = false,
    this.cacheWidth,
  });

  final LocalGame game;
  final bool backdrop;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    final local = backdrop
        ? game.installation.backdrop
        : game.installation.cover;
    final metadata = game.metadata;
    final url = backdrop ? metadata?.backdropUrl : metadata?.coverUrl;
    final decodeWidth = cacheWidth ?? (backdrop ? 1280 : 360);
    final placeholder = backdrop
        ? const BackdropPlaceholder()
        : ColoredBox(
            color: AppTokens.of(context).surface,
            child: Center(
              child: Icon(
                Icons.sports_esports_outlined,
                size: cacheWidth == null ? 56 : 24,
                color: AppTokens.of(context).accent,
              ),
            ),
          );
    if (local != null) {
      return Image.file(
        File(local),
        fit: BoxFit.cover,
        cacheWidth: decodeWidth,
        errorBuilder: (_, _, _) => placeholder,
      );
    }
    return CachedTmdbImage(
      url: url,
      fit: BoxFit.cover,
      cacheWidth: decodeWidth,
      placeholder: placeholder,
      retainPreviousImage: backdrop,
    );
  }
}

class GameCard extends StatelessWidget {
  const GameCard({
    super.key,
    required this.game,
    required this.onPlay,
    required this.onDetails,
    this.onFocused,
    this.autofocus = false,
  });

  final LocalGame game;
  final VoidCallback onPlay;
  final VoidCallback onDetails;
  final VoidCallback? onFocused;
  final bool autofocus;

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
              onPlay();
              return null;
            },
          ),
          GamepadDetailsIntent: CallbackAction<GamepadDetailsIntent>(
            onInvoke: (_) {
              onDetails();
              return null;
            },
          ),
        },
        child: FocusScale(
          autofocus: autofocus,
          focusOnHover: true,
          onActivate: onPlay,
          onHighlightChanged: (highlighted) {
            if (highlighted) {
              onFocused?.call();
            }
          },
          builder: (context, status) {
            final highlighted = status.highlighted;
            return Align(
              alignment: Alignment.topCenter,
              child: Semantics(
                label: game.title,
                button: true,
                child: SizedBox(
                  width: 180,
                  height: 270,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(
                        color: highlighted ? tokens.accent : tokens.cardBorder,
                        width: highlighted ? 3.5 : 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: highlighted
                              ? tokens.accent.withValues(alpha: 0.5)
                              : Colors.black.withValues(alpha: 0.22),
                          blurRadius: highlighted ? 24 : 12,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            GameArtwork(game: game),
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      Colors.black.withValues(alpha: 0.72),
                                      Colors.black.withValues(alpha: 0.92),
                                    ],
                                    stops: const [0, 0.45, 1],
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    AppSpacing.sm + 2,
                                    AppSpacing.xl,
                                    AppSpacing.sm + 2,
                                    AppSpacing.sm + 2,
                                  ),
                                  child: Text(
                                    game.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: tokens.brickHighlight,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      height: 1.3,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (game.record.favorite)
                              Positioned(
                                top: AppSpacing.sm,
                                left: AppSpacing.sm,
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.55),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.favorite,
                                    size: 14,
                                    color: tokens.brickRed,
                                  ),
                                ),
                              ),
                            Positioned(
                              top: AppSpacing.xs + 2,
                              right: AppSpacing.xs + 2,
                              child: IconButton(
                                tooltip: '游戏详情',
                                style: IconButton.styleFrom(
                                  backgroundColor: Colors.black.withValues(
                                    alpha: 0.58,
                                  ),
                                  foregroundColor: tokens.brickHighlight,
                                  shape: const CircleBorder(),
                                  padding: const EdgeInsets.all(6),
                                  minimumSize: const Size(32, 32),
                                ),
                                icon: const Icon(Icons.info_outline, size: 18),
                                onPressed: onDetails,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
