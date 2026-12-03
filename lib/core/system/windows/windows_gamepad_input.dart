import 'dart:async';

import 'package:flutter/services.dart';

import '../platform_services.dart';

class WindowsGamepadInput implements GamepadInput {
  static const _channel = MethodChannel('moviehub/gamepad');
  static final _buttons = GamepadButton.values.asNameMap();

  late final _presses = StreamController<GamepadButton>.broadcast(
    onListen: () => _channel.setMethodCallHandler(_readButton),
    onCancel: () => _channel.setMethodCallHandler(null),
  );

  @override
  Stream<GamepadButton> get presses => _presses.stream;

  Future<void> _readButton(MethodCall call) async {
    final button = _buttons[call.method];
    if (button != null) {
      _presses.add(button);
    }
  }
}
