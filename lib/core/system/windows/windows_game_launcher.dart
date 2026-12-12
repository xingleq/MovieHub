import 'dart:async';

import 'package:flutter/services.dart';

import '../platform_services.dart';

class WindowsGameLauncher implements GameLauncher {
  static const _channel = MethodChannel('moviehub/games');

  late final _exits = StreamController<GameExit>.broadcast(
    onListen: () => _channel.setMethodCallHandler(_handleEvent),
    onCancel: () => _channel.setMethodCallHandler(null),
  );

  @override
  Stream<GameExit> get exits => _exits.stream;

  @override
  Future<bool> activate() async =>
      await _channel.invokeMethod<bool>('activate') ?? false;

  @override
  Future<String?> activeLaunchId() =>
      _channel.invokeMethod<String>('activeLaunchId');

  @override
  Future<void> launch({
    required String id,
    required String executable,
    required int? playMilliseconds,
    required int saveMilliseconds,
    GameCountdownColors? colors,
  }) async {
    try {
      await _channel.invokeMethod<void>('launch', {
        'id': id,
        'executable': executable,
        'playMilliseconds': playMilliseconds,
        'saveMilliseconds': saveMilliseconds,
        'backgroundRgb': colors?.backgroundRgb,
        'foregroundRgb': colors?.foregroundRgb,
      });
    } on PlatformException catch (error) {
      final description = switch (error.code) {
        'game_busy' => '请先退出正在运行的游戏。',
        'watchdog_unavailable' => 'Windows 无法启动游戏计时器。',
        'game_start' when error.message == '740' => '这款 EXE 要求管理员权限。',
        'game_start' => 'Windows 无法运行或管理这款游戏（错误码 ${error.message}）。',
        _ => 'Windows 游戏启动参数无效。',
      };
      throw FormatException(description);
    }
  }

  Future<void> _handleEvent(MethodCall call) async {
    final args = call.arguments;
    if (call.method == 'exited' &&
        args is Map &&
        args['id'] is String &&
        args['elapsedMilliseconds'] is int) {
      _exits.add(
        GameExit(
          args['id'] as String,
          args['elapsedMilliseconds'] as int,
          forced: args['forced'] == true,
        ),
      );
    }
  }
}
