import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';

/// Shared hover play action used by the home shelf and catalog poster cards.
class PosterPlayButton extends StatelessWidget {
  const PosterPlayButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return IconButton(
      tooltip: '播放',
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Colors.black.withValues(alpha: 0.58),
        foregroundColor: tokens.brickHighlight,
        shape: CircleBorder(
          side: BorderSide(
            color: tokens.brickHighlight.withValues(alpha: 0.85),
            width: 2,
          ),
        ),
        padding: const EdgeInsets.all(AppSpacing.sm),
      ),
      iconSize: 38,
      icon: Icon(
        Icons.play_arrow_rounded,
        size: 38,
        color: tokens.brickHighlight,
      ),
    );
  }
}
