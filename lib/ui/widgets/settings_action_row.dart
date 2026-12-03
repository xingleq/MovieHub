import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';

/// A full-width settings action with a single focus stop.
class SettingsActionRow extends StatelessWidget {
  const SettingsActionRow({
    super.key,
    required this.title,
    required this.icon,
    required this.onPressed,
    this.detail,
    this.autofocus = false,
  });

  final String title;
  final IconData icon;
  final VoidCallback? onPressed;
  final String? detail;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final enabled = onPressed != null;
    final iconColor = enabled
        ? tokens.accent
        : tokens.textSecondary.withValues(alpha: 0.45);
    return ListTile(
      autofocus: autofocus,
      enabled: enabled,
      onTap: onPressed,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.md)),
      ),
      focusColor: tokens.accent.withValues(alpha: 0.22),
      hoverColor: tokens.accent.withValues(alpha: 0.10),
      leading: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled
              ? tokens.accent.withValues(alpha: 0.12)
              : tokens.surfaceVariant.withValues(alpha: 0.6),
          borderRadius: const BorderRadius.all(Radius.circular(AppRadius.sm)),
        ),
        child: Icon(icon, size: 20, color: iconColor),
      ),
      title: Text(
        title,
        style: TextStyle(
          color: enabled
              ? tokens.textPrimary
              : tokens.textSecondary.withValues(alpha: 0.6),
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: detail == null
          ? null
          : Text(
              detail!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: enabled
                    ? tokens.textSecondary
                    : tokens.textSecondary.withValues(alpha: 0.45),
              ),
            ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: enabled
            ? tokens.textSecondary
            : tokens.textSecondary.withValues(alpha: 0.35),
      ),
    );
  }
}
