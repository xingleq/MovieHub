import '../core/games/local_game.dart';
import '../core/media/media_group.dart';

sealed class LibrarySearchResult {
  const LibrarySearchResult();
}

class MediaSearchResult extends LibrarySearchResult {
  const MediaSearchResult(this.group);

  final MediaGroup group;
}

class GameSearchResult extends LibrarySearchResult {
  const GameSearchResult(this.game);

  final LocalGame game;
}

List<LibrarySearchResult> searchLibrary(
  String query, {
  required Iterable<MediaGroup> groups,
  required Iterable<LocalGame> games,
}) {
  final keyword = query.trim().toLowerCase();
  if (keyword.isEmpty) {
    return const [];
  }

  bool matches(String? title) =>
      title?.toLowerCase().contains(keyword) ?? false;

  final matchingMedia = groups
      .where(
        (group) =>
            matches(group.title) ||
            group.episodes.any(
              (item) =>
                  matches(item.title) ||
                  matches(item.tmdbTitle) ||
                  matches(item.seriesTitle) ||
                  matches(item.path),
            ),
      )
      .iterator;
  final matchingGames = games
      .where(
        (game) =>
            game.visibleToFamily &&
            (matches(game.title) || matches(game.installation.name)),
      )
      .iterator;

  final results = <LibrarySearchResult>[];
  // Keep both kinds of matches visible within the eight-result panel.
  while (results.length < 8) {
    final hasGame = matchingGames.moveNext();
    final hasMedia = matchingMedia.moveNext();
    if (!hasGame && !hasMedia) {
      break;
    }
    if (hasGame) {
      results.add(GameSearchResult(matchingGames.current));
    }
    if (hasMedia && results.length < 8) {
      results.add(MediaSearchResult(matchingMedia.current));
    }
  }
  return results;
}
