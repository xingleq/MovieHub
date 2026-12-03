import 'game_metadata_request.dart';
import 'local_game.dart';

class RawgClient {
  RawgClient({Uri? baseUri}) : _baseUri = baseUri ?? Uri.https('api.rawg.io');

  final Uri _baseUri;
  static const _source = GameMetadataSource.rawg;

  Future<List<GameMetadata>> search({
    required String title,
    required String apiKey,
    String proxy = '',
  }) async {
    final response = await getGameMetadataJson(
      _baseUri.replace(
        path: '/api/games',
        queryParameters: {'key': apiKey, 'search': title, 'page_size': '15'},
      ),
      source: _source,
      proxy: proxy,
    );
    final games = response['results'];
    if (games is! List) {
      throw const FormatException('RAWG 返回的游戏列表无法读取。');
    }
    return [
      for (final row in games.whereType<Map<String, Object?>>())
        if (_parse(row) case final GameMetadata game) game,
    ];
  }

  Future<GameMetadata> loadDetails({
    required GameMetadata game,
    required String apiKey,
    String proxy = '',
  }) async {
    try {
      final response = await getGameMetadataJson(
        _baseUri.replace(
          path: '/api/games/${game.id}',
          queryParameters: {'key': apiKey},
        ),
        source: _source,
        proxy: proxy,
      );
      final details = _parse(response);
      if (details != null && details.id == game.id) {
        return GameMetadata(
          id: game.id,
          title: details.title,
          source: _source,
          description: details.description,
          platforms: details.platforms.isEmpty
              ? game.platforms
              : details.platforms,
          year: details.year ?? game.year,
          coverUrl: details.coverUrl ?? game.coverUrl,
          backdropUrl: details.backdropUrl ?? game.backdropUrl,
        );
      }
    } on FormatException {
      // Preserve the result the user already matched if details are unavailable.
    }
    return game;
  }

  static GameMetadata? _parse(Map<String, Object?> row) {
    final id = row['id'];
    final title = row['name'];
    if (id is! int || title is! String || title.trim().isEmpty) {
      return null;
    }
    final platforms = row['platforms'];
    final released = row['released'];
    final artwork = _imageUrl(row['background_image']);
    return GameMetadata(
      id: id,
      title: title.trim(),
      source: _source,
      description: _description(row),
      platforms: [
        if (platforms is List)
          for (final entry in platforms.whereType<Map<String, Object?>>())
            if (entry['platform'] case {'name': final String name}) name,
      ].join('、'),
      year: released is String ? DateTime.tryParse(released)?.year : null,
      coverUrl: artwork,
      backdropUrl: _imageUrl(row['background_image_additional']) ?? artwork,
    );
  }

  static String _description(Map<String, Object?> row) {
    final plain = row['description_raw'];
    if (plain is String && plain.trim().isNotEmpty) {
      return plain.trim();
    }
    final html = row['description'];
    return html is String
        ? html
              .replaceAll(
                RegExp(r'<br\s*/?>|</(?:p|li|h[1-6])>', caseSensitive: false),
                '\n',
              )
              .replaceAll(RegExp(r'<[^>]+>'), '')
              .replaceAll('&amp;', '&')
              .replaceAll('&quot;', '"')
              .replaceAll('&#39;', "'")
              .replaceAll('&nbsp;', ' ')
              .trim()
        : '';
  }

  static String? _imageUrl(Object? value) {
    final uri = value is String ? Uri.tryParse(value) : null;
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        !uri.host.endsWith('.rawg.io')) {
      return null;
    }
    return uri.toString();
  }
}
