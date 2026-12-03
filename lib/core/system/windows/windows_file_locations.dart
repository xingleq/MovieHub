import 'dart:io';

import 'package:flutter/services.dart';

import '../platform_services.dart';

class WindowsFileLocations implements FileLocations {
  static const _channel = MethodChannel('moviehub/session');

  @override
  Future<List<FileLocation>> roots() async {
    final home = Platform.environment['USERPROFILE'];
    List<String> drives;
    try {
      drives =
          await _channel.invokeListMethod<String>('localDrives') ?? const [];
    } on MissingPluginException {
      drives = const [];
    }
    return [
      if (home != null && home.isNotEmpty) (label: '用户文件夹', path: home),
      for (final drive in drives) (label: drive, path: drive),
    ];
  }
}
