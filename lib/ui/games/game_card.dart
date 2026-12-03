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
    final metadata = game.record.metadata;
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
          onActivate: onPlay,
          onHighlightChanged: (highlighted) {
            if (highlighted) {
              onFocused?.call();
            }
          },
          builder: (context, status) => Align(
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
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color: status.highlighted
                          ? tokens.accent
                          : tokens.cardBorder,
                      width: status.highlighted ? 4 : 2,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xs),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          GameArtwork(game: game),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: ColoredBox(
                              color: tokens.scrim.withValues(alpha: 0.88),
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.sm),
                                child: Text(
                                  game.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: tokens.brickHighlight,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: AppSpacing.xs,
                            right: AppSpacing.xs,
                            child: IconButton.filledTonal(
                              tooltip: '游戏详情',
                              icon: const Icon(Icons.info_outline),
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
          ),
        ),
      ),
    );
  }
}
