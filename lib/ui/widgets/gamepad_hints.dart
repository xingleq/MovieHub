import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';

class GamepadHintActivity extends ValueNotifier<bool> {
  GamepadHintActivity() : super(false);

  Timer? _timer;
  var _connected = false;

  bool get connected => _connected;

  void setConnected(bool connected, {bool showWhenConnected = true}) {
    if (_connected == connected) {
      return;
    }
    _connected = connected;
    _timer?.cancel();
    _timer = null;
    if (!connected) {
      value = false;
    } else if (showWhenConnected) {
      value = true;
    }
  }

  void show({bool temporary = false}) {
    _timer?.cancel();
    _timer = null;
    value = true;
    if (temporary || !_connected) {
      _timer = Timer(const Duration(seconds: 5), hide);
    }
  }

  void hide() {
    _timer?.cancel();
    _timer = null;
    value = false;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

class GamepadHints extends StatelessWidget {
  const GamepadHints({
    super.key,
    required this.activity,
    required this.message,
  });

  final ValueListenable<bool> activity;
  final String message;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: activity,
    builder: (context, visible, child) =>
        visible && ModalRoute.isCurrentOf(context) != false
        ? child!
        : const SizedBox.shrink(),
    child: IgnorePointer(
      child: Builder(
        builder: (context) {
          final tokens = AppTokens.of(context);
          return DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.surface.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: tokens.cardBorder),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              child: Text(
                message,
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: tokens.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
