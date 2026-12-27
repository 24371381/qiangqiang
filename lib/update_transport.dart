import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

const repository = '24371381/qiangqiang';
const releasesUrl = 'https://github.com/$repository/releases';
const _api = 'https://api.github.com/repos/$repository/releases';
const _octet = 'application/octet-stream';
const manifestLimit = 128 * 1024;
final directManifest = Uri.parse('$releasesUrl/latest/download/latest.json');
typedef Download = Future<ResponseBody> Function(Uri, CancelToken);

final _dio = Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 15),
    headers: {'User-Agent': 'Qiangqiang-Android'},
    responseType: ResponseType.stream,
    followRedirects: false,
  ),
);

bool allowedUpdateUri(Uri uri) =>
    uri.scheme == 'https' &&
    uri.port == 443 &&
    uri.userInfo.isEmpty &&
    const {
      'github.com',
      'api.github.com',
      'release-assets.githubusercontent.com',
      'objects.githubusercontent.com',
    }.contains(uri.host);

Future<ResponseBody> githubStream(Uri url, CancelToken token) async {
  var uri = url;
  for (var i = 0; i < 5; i++) {
    if (!allowedUpdateUri(uri)) {
      throw const FormatException('Unexpected update host');
    }
    final response = await _dio.getUri<ResponseBody>(
      uri,
      cancelToken: token,
      options: Options(
        headers: {
          if (uri.host == 'api.github.com')
            'Accept': uri.path.endsWith('/latest')
                ? 'application/vnd.github+json'
                : _octet,
        },
        validateStatus: (s) =>
            s == 200 || const [301, 302, 303, 307, 308].contains(s),
      ),
    );
    if (response.statusCode == 200) return response.data!;
    await response.data!.stream.listen(null).cancel();
    final location = response.headers.value('location');
    if (location == null) break;
    uri = uri.resolve(location);
  }
  throw const HttpException('Excess redirects');
}

Future<String> readMetadata(
  Download request,
  Uri uri,
  CancelToken token, {
  int limit = manifestLimit,
}) async {
  final response = await request(uri, token);
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in response.stream) {
    if (bytes.length + chunk.length > limit) {
      throw const FormatException('Oversized metadata');
    }
    bytes.add(chunk);
  }
  return utf8.decode(bytes.takeBytes());
}

/// The API is only an index. Neither its asset URLs nor its version metadata
/// can authorize an update. The caller still verifies the signed envelope.
class ReleaseIndex {
  const ReleaseIndex._(this.tag, this.envelope, this._ids);
  final String tag;
  final String envelope;
  final Map<String, int> _ids;

  Uri? asset(String name) {
    final id = _ids[name];
    return id == null ? null : Uri.parse('$_api/assets/$id');
  }

  static Future<ReleaseIndex> latest(
    Download request,
    CancelToken token,
  ) async {
    final raw = await readMetadata(
      request,
      Uri.parse('$_api/latest'),
      token,
      limit: 384 * 1024,
    );
    final index = jsonDecode(raw);
    if (index is! Map ||
        index['draft'] != false ||
        index['prerelease'] != false ||
        index['tag_name'] is! String ||
        index['assets'] is! List) {
      throw const FormatException('Invalid release index');
    }
    final ids = <String, int>{};
    for (final item in index['assets']) {
      if (item is! Map || item['state'] != 'uploaded') continue;
      final id = item['id'], name = item['name'];
      if (id is int && id > 0 && name is String) ids[name] = id;
    }

    // New releases include the exact signed fields in a hidden release note.
    // Older versions published only a separate latest.json asset.
    const prefix = '<!-- qiangqiang-update-v1 ';
    final body = index['body'] is String
        ? (index['body'] as String).trimRight()
        : '';
    final start = body.lastIndexOf(prefix);
    final String envelope;
    if (start >= 0 && body.endsWith('-->')) {
      envelope = body.substring(start + prefix.length, body.length - 3).trim();
      if (utf8.encode(envelope).length > manifestLimit) {
        throw const FormatException('Oversized envelope');
      }
    } else {
      final id = ids['latest.json'];
      if (id == null) throw const FormatException('Missing manifest');
      envelope = await readMetadata(
        request,
        Uri.parse('$_api/assets/$id'),
        token,
      );
    }
    return ReleaseIndex._(index['tag_name'], envelope, ids);
  }
}
