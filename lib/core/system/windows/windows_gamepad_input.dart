import 'dart:async';

import 'package:flutter/services.dart';

import '../platform_services.dart';

class WindowsGamepadInput implements GamepadInput {
  static const _channel = MethodChannel('moviehub/gamepad');
  static final _buttons = GamepadButton.values.asNameMap();

  var _activeListeners = 0;

  late final _presses = StreamController<GamepadButton>.broadcast(
    onListen: _attach,
    onCancel: _detach,
  );
  late final _connections = StreamController<bool>.broadcast(
    onListen: _attach,
    onCancel: _detach,
  );

  @override
  Stream<GamepadButton> get presses => _presses.stream;

  @override
  Stream<bool> get connections => _connections.stream;

  @override
  Future<bool> isConnected() async {
    try {
      return await _channel.invokeMethod<bool>('isConnected') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  void _attach() {
    if (_activeListeners++ == 0) {
      _channel.setMethodCallHandler(_handleCall);
    }
  }

  void _detach() {
    if (_activeListeners > 0 && --_activeListeners == 0) {
      _channel.setMethodCallHandler(null);
    }
  }

  Future<void> _handleCall(MethodCall call) async {
    if (call.method == 'connectionChanged') {
      _connections.add(call.arguments == true);
      return;
    }
    final button = _buttons[call.method];
    if (button != null) {
      _presses.add(button);
    }
  }
}
