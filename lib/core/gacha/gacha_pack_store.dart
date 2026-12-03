import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../system/platform_services.dart';
import 'gacha_card.dart';
import 'gacha_catalog.dart';
import 'gacha_pack.dart';

const _maxZipBytes = 512 * 1024 * 1024;
const _maxManifestBytes = 2 * 1024 * 1024;
const _maxImageBytes = 32 * 1024 * 1024;
const _maxArtworkBytes = 1024 * 1024 * 1024;

final _legacyCards = List<GachaCard>.unmodifiable(
  localGachaCatalog.map((card) => card.withImagePath(null)),
);

class GachaPackLibrary {
  GachaPackLibrary._(List<GachaPack> versions, {this.unreadableCount = 0}) {
    final active = <String, GachaPack>{};
    final knownCards = {for (final card in _legacyCards) card.id: card};
    for (final pack in versions) {
      active[pack.id] = pack;
      for (final card in pack.cards) {
        knownCards[card.id] = card;
      }
    }

    installed = List.unmodifiable(active.values);
    drawPool = List.unmodifiable([
      if (!active.containsKey(legacyGachaPackId)) ..._legacyCards,
      for (final pack in installed) ...pack.cards,
    ]);
    catalog = List.unmodifiable(knownCards.values);
  }

  GachaPackLibrary.builtIn() : this._(const []);

  late final List<GachaPack> installed;
  late final List<GachaCard> drawPool;
  late final List<GachaCard> catalog;
  final int unreadableCount;
}

class GachaPackStore {
  GachaPackStore({Directory? storageDirectory})
    : _storagePath =
          (storageDirectory ?? PlatformServices.instance.paths.appDataDirectory)
              .path;

  final String _storagePath;

  Future<GachaPackLibrary> load() {
    final rootPath = '$_storagePath/gacha-packs';
    return Isolate.run(() => _loadPacks(Directory(rootPath)));
  }

  Future<GachaPackLibrary> importZip(String path) {
    final rootPath = '$_storagePath/gacha-packs';
    return Isolate.run(() => _importZip(Directory(rootPath), File(path)));
  }
}

GachaPackLibrary _loadPacks(Directory root) {
  if (!root.existsSync()) {
    return GachaPackLibrary.builtIn();
  }

  final versions = <GachaPack>[];
  var unreadableCount = 0;
  for (final entity
      in root.listSync(followLinks: false).whereType<Directory>()) {
    final folderName = entity.uri.pathSegments
        .where((part) => part.isNotEmpty)
        .last;
    if (!folderName.startsWith('pack-')) {
      continue;
    }
    try {
      final manifest = File('${entity.path}/$gachaPackManifestFileName');
      if (manifest.lengthSync() > _maxManifestBytes) {
        throw const FormatException('卡包清单过大。');
      }
      final pack = GachaPack.decode(manifest.readAsStringSync());
      if (folderName != _folderName(pack)) {
        throw const FormatException('卡包目录与清单不一致。');
      }
      versions.add(
        GachaPack(
          id: pack.id,
          name: pack.name,
          version: pack.version,
          cards: List.unmodifiable([
            for (final (index, card) in pack.cards.indexed)
              if (card.imagePath case final String image)
                card.withImagePath(
                  '${entity.path}/${_imageFileName(index, image)}',
                )
              else
                card,
          ]),
        ),
      );
    } on FormatException {
      unreadableCount++;
    } on FileSystemException {
      unreadableCount++;
    }
  }
  versions.sort((a, b) {
    final byId = a.id.compareTo(b.id);
    return byId != 0 ? byId : a.version.compareTo(b.version);
  });
  return GachaPackLibrary._(versions, unreadableCount: unreadableCount);
}

GachaPackLibrary _importZip(Directory root, File zip) {
  if (zip.lengthSync() > _maxZipBytes) {
    throw const FormatException('卡包 ZIP 不能超过 512 MiB。');
  }
  final input = InputFileStream(zip.path);
  try {
    final directory = ZipDirectory()..read(input);
    final entries = <String, ZipFileHeader>{};
    for (final header in directory.fileHeaders) {
      final name = header.filename.replaceAll(r'\', '/');
      if (entries.containsKey(name)) {
        throw FormatException('ZIP 中有重名文件：$name。');
      }
      entries[name] = header;
    }

    final manifest = _zipEntry(
      entries,
      gachaPackManifestFileName,
      _maxManifestBytes,
    );
    final manifestBytes = _readEntry(manifest);
    final pack = GachaPack.decode(utf8.decode(manifestBytes));
    final installed = _loadPacks(root).installed;
    if (installed.any(
      (other) => other.id == pack.id && other.version >= pack.version,
    )) {
      throw const FormatException('已安装同版或更新的卡包。更新内容后请提高 packVersion。');
    }

    final artwork = <({int index, String path, ZipFile entry})>[];
    var artworkBytes = 0;
    for (final (index, card) in pack.cards.indexed) {
      if (card.imagePath case final String path) {
        final entry = _zipEntry(entries, path, _maxImageBytes);
        artworkBytes += entry.uncompressedSize;
        if (artworkBytes > _maxArtworkBytes) {
          throw const FormatException('卡包解压后图片不能超过 1 GiB。');
        }
        artwork.add((index: index, path: path, entry: entry));
      }
    }

    root.createSync(recursive: true);
    final staging = root.createTempSync('import-');
    try {
      for (final image in artwork) {
        final name = _imageFileName(image.index, image.path);
        File('${staging.path}/$name').writeAsBytesSync(_readEntry(image.entry));
      }
      File(
        '${staging.path}/$gachaPackManifestFileName',
      ).writeAsBytesSync(manifestBytes, flush: true);
      // Only a fully written version has a directory name that load() reads.
      staging.renameSync('${root.path}/${_folderName(pack)}');
    } finally {
      if (staging.existsSync()) {
        staging.deleteSync(recursive: true);
      }
    }
    return _loadPacks(root);
  } finally {
    input.closeSync();
  }
}

String _folderName(GachaPack pack) => 'pack-${pack.id}-v${pack.version}';

// Use generated filenames on disk. ZIP paths are only used to look up entries.
String _imageFileName(int index, String path) =>
    'image-$index${path.substring(path.lastIndexOf('.')).toLowerCase()}';

ZipFile _zipEntry(
  Map<String, ZipFileHeader> entries,
  String name,
  int maxSize,
) {
  final header = entries[name];
  final entry = header?.file;
  if (header == null || entry == null) {
    throw FormatException('卡包缺少 $name。');
  }
  final unixFileType = (header.externalFileAttributes >> 16) & 0xf000;
  if (unixFileType == 0xa000 || (header.generalPurposeBitFlag & 1) != 0) {
    throw FormatException('卡包不支持链接或加密文件：$name。');
  }
  if (header.compressionMethod != ZipFile.zipCompressionStore &&
      header.compressionMethod != ZipFile.zipCompressionDeflate) {
    throw FormatException('ZIP 压缩方式不受支持：$name。');
  }
  if (entry.uncompressedSize <= 0 || entry.uncompressedSize > maxSize) {
    throw FormatException('卡包文件过大或为空：$name。');
  }
  return entry;
}

Uint8List _readEntry(ZipFile entry) {
  final input = entry.getStream(decompress: false);
  final position = input.position;
  final output = _ZipEntryOutput(entry.uncompressedSize);
  try {
    final sink = entry.compressionMethod == CompressionType.deflate
        ? ZLibCodec(raw: true).decoder.startChunkedConversion(output)
        : output;
    while (!input.isEOS) {
      sink.add(input.readBytes(8192).toUint8List());
    }
    sink.close();
  } finally {
    input.setPosition(position);
  }
  if (output.length != entry.uncompressedSize ||
      getCrc32(output.bytes) != entry.crc32) {
    throw FormatException('卡包文件已损坏：${entry.filename}。');
  }
  return output.bytes;
}

class _ZipEntryOutput implements Sink<List<int>> {
  _ZipEntryOutput(int limit) : bytes = Uint8List(limit);

  final Uint8List bytes;
  int length = 0;

  @override
  void add(List<int> chunk) {
    final end = length + chunk.length;
    if (end > bytes.length) {
      throw const FormatException('ZIP 解压后的大小与清单不符。');
    }
    bytes.setRange(length, end, chunk);
    length = end;
  }

  @override
  void close() {}
}
