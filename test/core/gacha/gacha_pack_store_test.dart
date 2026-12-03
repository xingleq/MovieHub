import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviehub/core/gacha/gacha_catalog.dart';
import 'package:moviehub/core/gacha/gacha_pack_store.dart';
import 'package:moviehub/core/gacha/gacha_store.dart';

void main() {
  late Directory directory;
  late GachaPackStore packs;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('moviehub-card-pack-');
    packs = GachaPackStore(storageDirectory: directory);
  });

  tearDown(() => directory.delete(recursive: true));

  test('导入更新保留旧收藏与已移出卡池的卡片', () async {
    final legacy = localGachaCatalog.first;
    final draws = GachaStore(storageDirectory: directory);
    addTearDown(draws.dispose);
    draws.recordDraw(legacy, DateTime.now(), consumeBonusDraw: false);

    final initial = _zip(directory, legacyGachaPackId, 1, [
      _card(legacy.id, legacy.name),
      _card('archived', '旧卡'),
    ]);
    final imported = await packs.importZip(initial);
    final restored = imported.catalog.firstWhere(
      (card) => card.id == legacy.id,
    );
    expect(await File(restored.imagePath!).readAsBytes(), [1, 2, 3]);
    expect(draws.load().ownedCounts[restored.id], 1);

    final update = _zip(directory, legacyGachaPackId, 2, [
      _card(legacy.id, '新版滚球兽'),
    ]);
    await packs.importZip(update);
    final reloaded = await GachaPackStore(storageDirectory: directory).load();
    expect(reloaded.drawPool.single.name, '新版滚球兽');
    expect(reloaded.drawPool.single.id, legacy.id);
    expect(
      reloaded.catalog.any((card) => card.id == 'digimon.archived'),
      isTrue,
    );
    expect(draws.load().ownedCounts[legacy.id], 1);
  });

  test('卡包独立标识共存，损坏的更新保留上一版', () async {
    await packs.importZip(_zip(directory, 'first', 1, [_card('same', '甲')]));
    await packs.importZip(_zip(directory, 'second', 1, [_card('same', '乙')]));
    final badUpdate = _zip(directory, 'first', 2, [
      _card('same', '未导入', image: 'images/missing.png'),
    ]);
    await expectLater(packs.importZip(badUpdate), throwsFormatException);

    final reloaded = await packs.load();
    expect(reloaded.installed.map((pack) => pack.version), [1, 1]);
    expect(reloaded.installed.map((pack) => pack.cards.single.id), [
      'first.same',
      'second.same',
    ]);
    expect(reloaded.drawPool.any((card) => card.name == '未导入'), isFalse);
  });
}

Map<String, Object> _card(
  String id,
  String name, {
  String image = 'images/card.png',
}) => {
  'id': id,
  'name': name,
  'rarity': 'A',
  'attack': 100,
  'defense': 80,
  'skillName': '技能',
  'skillDescription': '技能描述',
  'image': image,
};

String _zip(
  Directory directory,
  String packId,
  int version,
  List<Map<String, Object>> cards,
) {
  final manifest = jsonEncode({
    'schemaVersion': 1,
    'packId': packId,
    'packVersion': version,
    'name': '卡包 $packId',
    'cards': cards,
  });
  final archive = Archive()
    ..addFile(ArchiveFile.string('cardpack.json', manifest))
    ..addFile(ArchiveFile.bytes('images/card.png', [1, 2, 3]));
  final zip = File('${directory.path}/$packId-$version.zip');
  zip.writeAsBytesSync(ZipEncoder().encode(archive));
  return zip.path;
}
