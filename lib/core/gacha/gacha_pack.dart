import 'dart:convert';

import 'gacha_card.dart';
import 'gacha_catalog.dart';

const gachaPackManifestFileName = 'cardpack.json';
const gachaPackSchemaVersion = 1;

final _packIdPattern = RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$');
final _cardIdPattern = RegExp(r'^[a-z0-9][a-z0-9_.-]{0,127}$');
final _imageExtension = RegExp(r'\.(png|webp|jpe?g)$', caseSensitive: false);
final _legacyCardIds = localGachaCatalog.map((card) => card.id).toSet();

class GachaPack {
  const GachaPack({
    required this.id,
    required this.name,
    required this.version,
    required this.cards,
  });

  factory GachaPack.decode(String source) {
    final json = jsonDecode(source);
    if (json is! Map<String, dynamic> ||
        json['schemaVersion'] != gachaPackSchemaVersion) {
      throw const FormatException('cardpack.json 格式或版本不受支持。');
    }

    final id = _requiredText(json, 'packId');
    if (!_packIdPattern.hasMatch(id)) {
      throw const FormatException('卡包 ID 需使用小写字母、数字、下划线或连字符。');
    }
    final name = _requiredText(json, 'name');
    final version = _nonnegativeInteger(json, 'packVersion');
    if (version == 0) {
      throw const FormatException('卡包版本必须为正整数。');
    }
    final entries = json['cards'];
    if (entries is! List || entries.isEmpty) {
      throw const FormatException('卡包至少需要一张卡片。');
    }

    final seenIds = <String>{};
    final cards = <GachaCard>[];
    for (final (index, entry) in entries.indexed) {
      if (entry is! Map<String, dynamic>) {
        throw FormatException('第 ${index + 1} 张卡片格式无效。');
      }
      try {
        final card = _decodeCard(entry, packId: id, series: name);
        if (!seenIds.add(card.id)) {
          throw FormatException('卡片 ID 重复：${card.id}。');
        }
        cards.add(card);
      } on FormatException catch (error) {
        throw FormatException('第 ${index + 1} 张卡片：${error.message}');
      }
    }
    return GachaPack(
      id: id,
      name: name,
      version: version,
      cards: List.unmodifiable(cards),
    );
  }

  final String id;
  final String name;
  final int version;
  final List<GachaCard> cards;
}

GachaCard _decodeCard(
  Map<String, dynamic> json, {
  required String packId,
  required String series,
}) {
  final givenId = _requiredText(json, 'id');
  if (!_cardIdPattern.hasMatch(givenId)) {
    throw const FormatException('卡片 ID 需使用小写字母、数字、点、下划线或连字符。');
  }
  final preservesLegacyId =
      packId == legacyGachaPackId && _legacyCardIds.contains(givenId);
  final id = preservesLegacyId || givenId.startsWith('$packId.')
      ? givenId
      : '$packId.$givenId';

  final rarityCode = _requiredText(json, 'rarity');
  final rarity = GachaRarity.values
      .where((rarity) => rarity.code == rarityCode)
      .firstOrNull;
  if (rarity == null) {
    throw FormatException('无法识别的稀有度：$rarityCode。');
  }

  final image = json['image'];
  if (image != null &&
      (image is! String ||
          !image.startsWith('images/') ||
          image.contains(r'\') ||
          image.contains(':') ||
          image
              .split('/')
              .any((part) => part.isEmpty || part == '.' || part == '..') ||
          !_imageExtension.hasMatch(image))) {
    throw const FormatException('卡图需使用 images/ 下的 PNG、JPEG 或 WebP 相对路径。');
  }
  return GachaCard(
    id: id,
    name: _requiredText(json, 'name'),
    series: series,
    rarity: rarity,
    attack: _nonnegativeInteger(json, 'attack'),
    defense: _nonnegativeInteger(json, 'defense'),
    skillName: _requiredText(json, 'skillName'),
    skillDescription: _requiredText(json, 'skillDescription'),
    imagePath: image as String?,
    weight: rarity.defaultWeight,
  );
}

String _requiredText(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('$key 需要填写文字。');
  }
  return value.trim();
}

int _nonnegativeInteger(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! int || value < 0) {
    throw FormatException('$key 需要填写非负整数。');
  }
  return value;
}
