import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import 'block_asset.dart';

/// Unified top-level page header with a colored brick icon badge, title,
/// optional subtitle/count and trailing controls.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    required this.iconAsset,
    required this.accentColor,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String iconAsset;
  final Color accentColor;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final iconColor = AppTokens.contrastOn(accentColor);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: accentColor,
            borderRadius: const BorderRadius.all(Radius.circular(AppRadius.md)),
            border: Border.all(
              color: tokens.brickHighlight.withValues(alpha: 0.45),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: tokens.hardShadow.withValues(alpha: 0.42),
                blurRadius: 0,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: BlockIcon(iconAsset, size: 28, color: iconColor),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineMedium),
              if (subtitle case final String text when text.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm + 2,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.surface.withValues(alpha: 0.9),
                    borderRadius: const BorderRadius.all(
                      Radius.circular(AppRadius.pill),
                    ),
                    border: Border.all(color: tokens.cardBorder),
                  ),
                  child: Text(
                    text,
                    style: TextStyle(
                      color: tokens.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.md),
          trailing!,
        ],
      ],
    );
  }
}

/// Section title with an optional trailing widget, used above shelves and
/// catalog grids.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        ?trailing,
      ],
    );
  }
}
