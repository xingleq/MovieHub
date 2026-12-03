import 'dart:convert';
import 'dart:io';

import '../tmdb/tmdb_client.dart';
import 'local_game.dart';

class IgdbClient {
  ({String id, String secret, String token, DateTime expires})? _authorization;

  Future<List<GameMetadata>> search({
    required String title,
    required String clientId,
    required String clientSecret,
    String proxy = '',
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..findProxy = (uri) => TmdbClient.findProxy(uri, proxy);
    try {
      final auth = _authorization;
      if (auth == null ||
          auth.id != clientId ||
          auth.secret != clientSecret ||
          !auth.expires.isAfter(DateTime.now())) {
        final response =
            await _post(
                  client,
                  Uri.https('id.twitch.tv', '/oauth2/token'),
                  Uri(
                    queryParameters: {
                      'client_id': clientId,
                      'client_secret': clientSecret,
                      'grant_type': 'client_credentials',
                    },
                  ).query,
                  contentType: ContentType(
                    'application',
                    'x-www-form-urlencoded',
                  ),
                )
                as Map<String, Object?>;
        _authorization = (
          id: clientId,
          secret: clientSecret,
          token: response['access_token'] as String,
          expires: DateTime.now().add(
            Duration(seconds: (response['expires_in'] as int) - 60),
          ),
        );
      }
      final results =
          await _post(
                client,
                Uri.https('api.igdb.com', '/v4/games'),
                'search ${jsonEncode(title.trim())}; '
                'fields name,summary,first_release_date,platforms.name,'
                'cover.image_id,artworks.image_id,screenshots.image_id; limit 15;',
                clientId: clientId,
                token: _authorization!.token,
              )
              as List<Object?>;
      return [
        for (final item in results.whereType<Map<String, Object?>>())
          _metadata(item),
      ];
    } finally {
      client.close(force: true);
    }
  }

  static Future<Object?> _post(
    HttpClient client,
    Uri uri,
    String body, {
    ContentType? contentType,
    String? clientId,
    String? token,
  }) async {
    final request = await client
        .postUrl(uri)
        .timeout(const Duration(seconds: 12));
    request.headers.contentType = contentType ?? ContentType.text;
    if (clientId != null) {
      request.headers.set('Client-ID', clientId);
    }
    if (token != null) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    request.write(body);
    final response = await request.close().timeout(const Duration(seconds: 15));
    if (response.statusCode != HttpStatus.ok) {
      throw FormatException('IGDB 服务返回 HTTP ${response.statusCode}，请检查凭据或网络。');
    }
    return jsonDecode(
      await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15)),
    );
  }

  static GameMetadata _metadata(Map<String, Object?> json) {
    final date = json['first_release_date'] as int?;
    final artwork =
        _firstObject(json['artworks']) ?? _firstObject(json['screenshots']);
    final platforms = json['platforms'] as List<Object?>? ?? const [];
    return GameMetadata(
      id: json['id'] as int,
      title: json['name'] as String,
      description: json['summary'] as String? ?? '',
      platforms: [
        for (final platform in platforms.whereType<Map<String, Object?>>())
          if (platform['name'] case final String name) name,
      ].join('、'),
      year: date == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(date * 1000, isUtc: true).year,
      coverUrl: _image(json['cover'], 'cover_big'),
      backdropUrl: _image(artwork, '1080p'),
    );
  }

  static Object? _firstObject(Object? value) =>
      value is List<Object?> ? value.firstOrNull : null;

  static String? _image(Object? value, String size) {
    final id = value is Map<String, Object?> ? value['image_id'] : null;
    return id is String && RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(id)
        ? 'https://images.igdb.com/igdb/image/upload/t_$size/$id.jpg'
        : null;
  }
}
