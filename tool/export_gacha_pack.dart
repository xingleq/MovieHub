import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';

import '../lib/core/gacha/gacha_catalog.dart';
import '../lib/core/gacha/gacha_pack.dart';

Future<void> main(List<String> args) async {
  final version = args.isEmpty ? 1 : int.tryParse(args.first);
  if (args.length > 1 || version == null || version < 1) {
    stderr.writeln('用法：dart run tool/export_gacha_pack.dart [卡包版本号]');
    exitCode = 64;
    return;
  }

  final projectRoot = File.fromUri(Platform.script).parent.parent;
  final output = Directory('${projectRoot.path}/build/card-packs');
  await output.create(recursive: true);
  final target = '${output.path}/MovieHub-Digimon-v$version.zip';
  final temp = File('$target.tmp');
  final images = <String, File>{};
  final manifest = <String, Object>{
    'schemaVersion': gachaPackSchemaVersion,
    'packId': legacyGachaPackId,
    'packVersion': version,
    'name': legacyGachaPackName,
    'cards': [
      for (final card in localGachaCatalog)
        {
          'id': card.id,
          'name': card.name,
          'rarity': card.rarity.code,
          'attack': card.attack,
          'defense': card.defense,
          'skillName': card.skillName,
          'skillDescription': card.skillDescription,
          if (card.imagePath case final String sourcePath)
            if (File('${projectRoot.path}/$sourcePath') case final file
                when file.existsSync())
              'image': _addImage(images, sourcePath, file),
        },
    ],
  };
  if (images.isEmpty) {
    stderr.writeln('未找到本地卡图。请将图片放回 assets/cards/images/ 后再导出。');
    exitCode = 1;
    return;
  }

  final json = const JsonEncoder.withIndent('  ').convert(manifest);
  GachaPack.decode(json);
  try {
    final encoder = ZipFileEncoder()..create(temp.path);
    try {
      encoder.addArchiveFile(
        ArchiveFile.string(gachaPackManifestFileName, json),
      );
      for (final image in images.entries) {
        await encoder.addFile(image.value, image.key);
      }
    } finally {
      await encoder.close();
    }
    await temp.rename(target);
    stdout.writeln('已导出 ${images.length} 张卡图到 $target');
  } finally {
    if (await temp.exists()) {
      await temp.delete();
    }
  }
}

String _addImage(Map<String, File> images, String sourcePath, File file) {
  final path = sourcePath.substring('assets/cards/'.length);
  images[path] = file;
  return path;
}
