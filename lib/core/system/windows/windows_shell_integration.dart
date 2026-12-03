import 'dart:io';

import '../platform_services.dart';

class WindowsShellIntegration implements ShellIntegration, WebLinks {
  @override
  bool get canRevealInFileManager => true;

  @override
  Future<void> revealInFileManager(String path) async {
    await Process.start('explorer.exe', ['/select,', path]);
  }

  @override
  Future<void> openHttps(Uri uri) async {
    if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      throw const FormatException('网页地址无效。');
    }
    await Process.start('explorer.exe', [uri.toString()]);
  }
}
