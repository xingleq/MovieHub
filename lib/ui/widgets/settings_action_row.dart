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
    return ListTile(
      autofocus: autofocus,
      enabled: onPressed != null,
      onTap: onPressed,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.md)),
      ),
      focusColor: tokens.accent.withValues(alpha: 0.26),
      hoverColor: tokens.accent.withValues(alpha: 0.12),
      leading: Icon(icon),
      title: Text(title),
      subtitle: detail == null
          ? null
          : Text(detail!, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right),
    );
  }
}
