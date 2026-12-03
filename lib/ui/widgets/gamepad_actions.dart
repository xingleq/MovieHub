import 'package:flutter/widgets.dart';

class GamepadPrimaryIntent extends Intent {
  const GamepadPrimaryIntent();
}

class GamepadDetailsIntent extends Intent {
  const GamepadDetailsIntent();
}

class GamepadBackIntent extends Intent {
  const GamepadBackIntent();
}

class GamepadSubmitIntent extends Intent {
  const GamepadSubmitIntent();
}

class GamepadCaretIntent extends Intent {
  const GamepadCaretIntent(this.offset);

  final int offset;
}
