import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../tmdb/tmdb_client.dart';
import 'local_game.dart';

Future<Map<String, Object?>> getGameMetadataJson(
  Uri uri, {
  required GameMetadataSource source,
  required String proxy,
}) async {
  const timeout = Duration(seconds: 12);
  final label = source.label;
  final client = HttpClient()
    ..connectionTimeout = timeout
    ..findProxy = (uri) => TmdbClient.findProxy(uri, proxy);
  try {
    final request = await client.getUrl(uri).timeout(timeout);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(timeout);
    if (response.statusCode != HttpStatus.ok) {
      throw gameMetadataRequestError(source, response.statusCode);
    }
    final body = await response.transform(utf8.decoder).join().timeout(timeout);
    try {
      if (jsonDecode(body) case final Map<String, Object?> result) {
        return result;
      }
    } on FormatException {
      // The response may echo the request URL, including its API key.
    }
    throw FormatException('$label 返回的数据无法读取。');
  } on TimeoutException {
    throw FormatException('连接 $label 超时，请检查网络或代理。');
  } on IOException {
    throw FormatException('无法连接 $label，请检查网络或代理。');
  } finally {
    client.close(force: true);
  }
}

FormatException gameMetadataRequestError(GameMetadataSource source, int code) {
  final label = source.label;
  return switch (code) {
    401 || 403 => FormatException('$label 拒绝访问（$code），请检查 API Key 和账号额度。'),
    429 => FormatException('$label 请求达到限制，请稍后重试或检查账号额度。'),
    502 || 503 || 504 => FormatException('$label 服务暂时不可用（$code），请稍后重试。'),
    _ => FormatException('$label 请求失败（$code）。'),
  };
}
