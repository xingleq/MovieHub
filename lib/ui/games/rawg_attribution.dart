import 'package:flutter/material.dart';

import '../../core/system/platform_services.dart';
import '../../theme/app_tokens.dart';

class RawgAttribution extends StatelessWidget {
  const RawgAttribution({super.key, this.onDarkBackdrop = false});

  final bool onDarkBackdrop;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: onDarkBackdrop
            ? tokens.brickHighlight.withValues(alpha: 0.86)
            : tokens.textSecondary,
        backgroundColor: onDarkBackdrop
            ? Colors.black.withValues(alpha: 0.32)
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm + 2,
          vertical: AppSpacing.xs,
        ),
        minimumSize: const Size(0, 32),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      onPressed: () async {
        try {
          await PlatformServices.instance.webLinks.openHttps(
            Uri.https('rawg.io'),
          );
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.maybeOf(
              context,
            )?.showSnackBar(const SnackBar(content: Text('无法打开 RAWG 网页。')));
          }
        }
      },
      child: const Text('游戏资料来源 · RAWG'),
    );
  }
}
