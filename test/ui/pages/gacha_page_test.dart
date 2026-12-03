import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moviehub/app/gacha_packs_controller.dart';
import 'package:moviehub/core/gacha/gacha_catalog.dart';
import 'package:moviehub/core/gacha/gacha_store.dart';
import 'package:moviehub/theme/app_theme.dart';
import 'package:moviehub/ui/pages/gacha_page.dart';

class _BuiltInPacks extends GachaPacksController {
  @override
  bool get loading => false;
}

void main() {
  testWidgets('已收集卡片在滚动到对应行时才构建', (tester) async {
    final directory = Directory.systemTemp.createTempSync('moviehub-gacha-');
    final store = GachaStore(storageDirectory: directory);
    final packs = _BuiltInPacks();
    final cards = [...localGachaCatalog]
      ..sort((a, b) {
        final rarity = b.rarity.index.compareTo(a.rarity.index);
        return rarity == 0 ? a.name.compareTo(b.name) : rarity;
      });
    final now = DateTime(2026);
    for (final (index, card) in cards.indexed) {
      store.recordDraw(
        card,
        now.add(Duration(days: index)),
        consumeBonusDraw: false,
      );
    }

    addTearDown(() {
      packs.dispose();
      store.dispose();
      directory.deleteSync(recursive: true);
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: buildDarkTheme(),
        home: Scaffold(
          body: GachaPage(packs: packs, store: store),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final lastCard = find.byKey(ValueKey(cards.last.id));
    expect(lastCard, findsNothing);
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(lastCard, findsOneWidget);
    expect(find.byKey(ValueKey(cards.first.id)), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
