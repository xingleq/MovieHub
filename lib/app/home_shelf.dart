import '../core/games/local_game.dart';
import '../core/media/media_item.dart';

class HomeShelfEntry {
  const HomeShelfEntry.media(MediaItem item) : media = item, game = null;
  const HomeShelfEntry.game(LocalGame item) : game = item, media = null;

  final MediaItem? media;
  final LocalGame? game;

  Object get identity => media?.identity ?? game!.id;
  DateTime? get lastUsedAt => media?.lastPlayedAt ?? game?.record.lastPlayedAt;
}

List<HomeShelfEntry> buildHomeShelf(
  List<MediaItem> media,
  List<LocalGame> games, {
  int limit = 8,
}) {
  final recent = [
    for (final item in media)
      if (item.lastPlayedAt != null) HomeShelfEntry.media(item),
    for (final game in games)
      if (game.record.lastPlayedAt != null) HomeShelfEntry.game(game),
  ]..sort((a, b) => b.lastUsedAt!.compareTo(a.lastUsedAt!));
  final unwatched = media.where((item) => item.lastPlayedAt == null).iterator;
  final unplayed = games
      .where((game) => game.record.lastPlayedAt == null)
      .iterator;
  while (recent.length < limit) {
    final hasMedia = unwatched.moveNext();
    final hasGame = unplayed.moveNext();
    if (!hasMedia && !hasGame) {
      break;
    }
    if (hasMedia) {
      recent.add(HomeShelfEntry.media(unwatched.current));
    }
    if (hasGame) {
      recent.add(HomeShelfEntry.game(unplayed.current));
    }
  }
  return recent.take(limit).toList(growable: false);
}
