import 'package:flutter/material.dart';

import '../../core/system/platform_services.dart';

class RawgAttribution extends StatelessWidget {
  const RawgAttribution({super.key});

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () async {
      try {
        await PlatformServices.instance.webLinks.openHttps(
          Uri.https('rawg.io'),
        );
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.maybeOf(
            context,
          )?.showSnackBar(const SnackBar(content: Text('无法打开 RAWG 网页。')));
        }
      }
    },
    child: const Text('游戏资料来源 · RAWG'),
  );
}
