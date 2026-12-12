import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../theme/app_tokens.dart';
import 'focus_scale.dart';

class LegoButton extends StatelessWidget {
  const LegoButton({
    super.key,
    required this.label,
    required this.iconAsset,
    required this.onPressed,
    this.subtitle,
    this.primary = true,
    this.autofocus = false,
  });

  final String label;
  final String iconAsset;
  final VoidCallback onPressed;
  final String? subtitle;
  final bool primary;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return FocusScale(
      onActivate: onPressed,
      autofocus: autofocus,
      focusScale: 1.04,
      hoverScale: 1.02,
      liftOffset: -2.0,
      builder: (context, status) {
        final faceColor = primary
            ? tokens.accent
            : isDark
            ? tokens.surfaceVariant.withValues(alpha: 0.94)
            : tokens.surface.withValues(alpha: 0.96);
        final foreground = primary ? tokens.brickHighlight : tokens.textPrimary;
        final lift = status.pressed
            ? 4.0
            : status.highlighted
            ? 0.0
            : 2.0;
        return SizedBox(
          height: subtitle == null ? 54 : 68,
          child: Stack(
            children: [
              Positioned.fill(
                top: 5,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: primary
                        ? tokens.hardShadow
                        : tokens.hardShadow.withValues(alpha: 0.35),
                    borderRadius: const BorderRadius.all(
                      Radius.circular(AppRadius.md),
                    ),
                  ),
                ),
              ),
              AnimatedPositioned(
                duration: AppDurations.hover,
                curve: Curves.easeOutCubic,
                left: 0,
                right: 0,
                top: lift,
                bottom: 5 - lift,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: faceColor,
                    borderRadius: const BorderRadius.all(
                      Radius.circular(AppRadius.md),
                    ),
                    border: Border.all(
                      color: status.focused
                          ? tokens.brickYellow
                          : primary
                          ? tokens.brickHighlight.withValues(alpha: 0.35)
                          : tokens.cardBorder,
                      width: status.focused ? 3 : 1.5,
                    ),
                    boxShadow: status.highlighted
                        ? [
                            BoxShadow(
                              color: tokens.accent.withValues(alpha: 0.36),
                              blurRadius: 18,
                            ),
                          ]
                        : const [],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SvgPicture.asset(
                          iconAsset,
                          width: 24,
                          height: 24,
                          colorFilter: ColorFilter.mode(
                            foreground,
                            BlendMode.srcIn,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Flexible(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: foreground,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (subtitle case final String value)
                                Text(
                                  value,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: foreground.withValues(alpha: 0.8),
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
