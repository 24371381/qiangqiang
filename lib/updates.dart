import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

const _releases = 'https://github.com/24371381/qiangqiang/releases';
final latestPage = Uri.parse('$_releases/latest');
final _manifest = Uri.parse('$_releases/latest/download/latest.json');
const _maxSize = 512 * 1024 * 1024;

List<int> _parts(String version) {
  if (!RegExp(r'^(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})$')
      .hasMatch(version)) {
    throw const FormatException('Expected a stable version');
  }
  return version.split('.').map(int.parse).toList();
}

String _hash(String value) {
  if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(value)) {
    throw const FormatException('Bad digest');
  }
  return value;
}

class Asset {
  Asset(this.uri, Map json)
    : size = json['size'],
      digest = _hash(json['sha256']) {
    if (size <= 0 || size > _maxSize) {
      throw const FormatException('Invalid asset size');
    }
  }
  final Uri uri;
  final int size;
  final String digest;
  String get mb => (size / 1048576).toStringAsFixed(1);
  Future<bool> matches(File file) async =>
      await file.exists() &&
      await file.length() == size &&
      await fileHash(file) == digest;
}

Future<String> fileHash(File file) async =>
    (await sha256.bind(file.openRead()).first).toString();

class Patch {
  const Patch(this.base, this.asset);
  final String base;
  final Asset asset;
}

class Release {
  Release._(this.version, this.code, this.notes, this.apk, this.patches);
  final String version, notes;
  final int code;
  final Asset apk;
  final Map<String, Patch> patches;
  Uri get page => Uri.parse('$_releases/tag/v$version');
  bool newerThan(String installed, int installedCode) {
    if (code <= installedCode) return false;
    final a = _parts(version), b = _parts(installed);
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  // Verify the exact published bytes before parsing any release details.
  static Future<Release> signed(String text) async {
    final envelope = jsonDecode(text);
    final bytes = base64Decode(envelope['payload']);
    final signature = base64Decode(envelope['signature']);
    if (await UpdateController.channel.invokeMethod<bool>('verify', {
          'payload': bytes,
          'signature': signature,
        }) !=
        true) {
      throw const FormatException('Untrusted manifest');
    }
    return Release.parse(utf8.decode(bytes));
  }

  @visibleForTesting
  factory Release.parse(String payload) {
    final Map data = jsonDecode(payload);
    if (data['schema'] != 1 ||
        data['package'] != 'app.qiangqiang.fit' ||
        data['channel'] != 'stable') {
      throw const FormatException('Not a stable Qiangqiang release');
    }
    final String v = data['version'];
    _parts(v);
    final int code = data['versionCode'];
    if (code < 1) throw const FormatException('Bad version code');
    // Construct every URL locally. A manifest cannot point to another origin.
    final root = '$_releases/download/v$v/qiangqiang-';
    final apk = Asset(Uri.parse('$root$v.apk'), data['apk']);
    final patches = <String, Patch>{};
    for (final p in data['patches'] as List) {
      final String from = p['from'];
      _parts(from);
      final asset = Asset(Uri.parse('$root$from-to-$v.bsdiff'), p);
      if (asset.size < apk.size) {
        patches[from] = Patch(_hash(p['baseSha256']), asset);
      }
    }
    return Release._(v, code, data['notes'], apk, patches);
  }
}

final _dio = Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 15),
    headers: {'User-Agent': 'Qiangqiang-Android'},
    responseType: ResponseType.stream,
    followRedirects: false,
  ),
);

Future<ResponseBody> _stream(Uri url, CancelToken token) async {
  var uri = url;
  for (var i = 0; i < 5; i++) {
    final response = await _dio.getUri<ResponseBody>(
      uri,
      cancelToken: token,
      options: Options(
        validateStatus: (s) =>
            s == 200 || const [301, 302, 303, 307, 308].contains(s),
      ),
    );
    if (response.statusCode == 200) return response.data!;
    await response.data!.stream.listen(null).cancel();
    final location = response.headers.value('location');
    if (location == null) break;
    uri = uri.resolve(location);
    if (uri.scheme != 'https' ||
        uri.port != 443 ||
        uri.userInfo.isNotEmpty ||
        !const {
          'github.com',
          'release-assets.githubusercontent.com',
          'objects.githubusercontent.com',
        }.contains(uri.host)) {
      throw const FormatException('Unexpected redirect');
    }
  }
  throw const HttpException('Excess redirects');
}

Future<Release> latestRelease() async {
  final token = CancelToken();
  Future<Release> read() async {
    final response = await _stream(_manifest, token);
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (bytes.length + chunk.length > 128 * 1024) {
        throw const FormatException('Oversized metadata');
      }
      bytes.add(chunk);
    }
    return Release.signed(utf8.decode(bytes.takeBytes()));
  }

  try {
    return await read().timeout(const Duration(seconds: 15));
  } finally {
    token.cancel();
  }
}

enum UpdateResult { idle, checking, current, available, failed }

enum Transfer { idle, patch, merge, full, verify, ready, failed }

typedef Download = Future<ResponseBody> Function(Uri, CancelToken);

class UpdateController extends ChangeNotifier {
  UpdateController({
    this.fetch = latestRelease,
    this.download = _stream,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;
  static const channel = MethodChannel('qiangqiang/updates');
  final Future<Release> Function() fetch;
  final Download download;
  final DateTime Function() now;
  String? version;
  int _code = 0;
  bool automatic = true, wifiOnly = false;
  String? _lastAttempt, _skipped;
  late String _dir, _source;
  File get _ready => File('$_dir/ready/update.apk');
  Release? available;
  UpdateResult result = UpdateResult.idle;
  Transfer transfer = Transfer.idle;
  bool fallback = false;
  double progress = 0;
  CancelToken? _token;
  bool get busy => _token != null;
  bool get checking => result == UpdateResult.checking;
  bool get shouldPrompt =>
      automatic && available != null && available!.version != _skipped;
  bool get ready => transfer == Transfer.ready;
  String get status => switch (transfer) {
    Transfer.idle => '',
    Transfer.patch => '下载增量包',
    Transfer.merge => '正在合并安装包',
    Transfer.full => fallback ? '增量不可用，改下完整包' : '下载完整包',
    Transfer.verify => '正在校验安装包',
    Transfer.ready => '安装包已校验，可安装',
    Transfer.failed => '更新失败，请检查网络和可用空间',
  };

  Future<void>? _initializing;
  Future<void> initialize() => _initializing ??= _load();
  Future<void> _load() async {
    try {
      final info = (await channel.invokeMapMethod<String, dynamic>('read'))!;
      final installed = await PackageInfo.fromPlatform();
      _parts(installed.version);
      _code = int.parse(installed.buildNumber);
      automatic = info['automatic'];
      wifiOnly = info['wifiOnly'];
      _lastAttempt = info['lastAttempt'];
      _skipped = info['skipped'];
      _dir = info['dir'];
      _source = info['installed'];
      version = installed.version;
      notifyListeners();
    } catch (_) {
      _initializing = null;
      result = UpdateResult.failed;
      notifyListeners();
    }
  }

  Future<void> setAutomatic(bool on) async {
    await channel.invokeMethod<void>('automatic', on);
    automatic = on;
    notifyListeners();
  }

  Future<void> setWifiOnly(bool on) async {
    await channel.invokeMethod<void>('wifiOnly', on);
    wifiOnly = on;
    notifyListeners();
  }

  Future<void> skip(Release release) async {
    await channel.invokeMethod<void>('skipped', release.version);
    _skipped = release.version;
    cancel();
    notifyListeners();
  }

  Future<Release?> check({bool manual = false}) async {
    await initialize();
    final day = now().toIso8601String().substring(0, 10);
    if (version == null ||
        checking ||
        busy ||
        (!manual && (!automatic || day == _lastAttempt))) {
      return null;
    }
    _lastAttempt = day;
    result = UpdateResult.checking;
    notifyListeners();
    try {
      await channel.invokeMethod<void>('lastAttempt', day);
      final release = await fetch();
      final newer = release.newerThan(version!, _code);
      if (available?.apk.digest != release.apk.digest || !newer) {
        transfer = Transfer.idle;
      }
      available = newer ? release : null;
      result = newer ? UpdateResult.available : UpdateResult.current;
      if (!newer && await _ready.exists()) await _ready.delete();
      if (!manual && shouldPrompt && wifiOnly) unawaited(prepare(auto: true));
      return manual || shouldPrompt ? available : null;
    } catch (_) {
      result = UpdateResult.failed;
      return null;
    } finally {
      notifyListeners();
    }
  }

  void _phase(Transfer value) {
    transfer = value;
    progress = 0;
    notifyListeners();
  }

  void cancel() => _token?.cancel();
  Future<void> _checkWifi(CancelToken token) async {
    if (!automatic ||
        !wifiOnly ||
        await channel.invokeMethod<bool>('wifi') != true) {
      token.cancel('Wi-Fi unavailable');
      throw const HttpException('Wi-Fi unavailable');
    }
  }

  Future<void> _save(
    Asset asset,
    File dest,
    CancelToken token,
    bool auto,
  ) async {
    if (token.isCancelled) throw const HttpException('Cancelled');
    if (auto) await _checkWifi(token);
    final response = await download(asset.uri, token);
    final file = await dest.open(mode: FileMode.write);
    final clock = Stopwatch()..start();
    var received = 0;
    try {
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 18),
      )) {
        received += chunk.length;
        if (received > asset.size || token.isCancelled) {
          throw const FormatException('Invalid size');
        }
        await file.writeFrom(chunk);
        if (clock.elapsedMilliseconds >= 200 || received == asset.size) {
          if (auto) await _checkWifi(token);
          progress = received / asset.size;
          notifyListeners();
          clock.reset();
        }
      }
    } finally {
      await file.close();
    }
    if (!await asset.matches(dest)) {
      throw const FormatException('Digest mismatch');
    }
  }

  Future<void> prepare({bool auto = false}) async {
    final release = available;
    if (release == null || busy || checking) return;
    final token = _token = CancelToken();
    final patch = File('$_dir/patch.bin'),
        incoming = File('$_dir/incoming.apk');
    fallback = false;
    _phase(Transfer.verify);
    try {
      await _ready.parent.create(recursive: true);
      if (await release.apk.matches(_ready)) {
        _phase(Transfer.ready);
        return;
      }
      if (await _ready.exists()) await _ready.delete();
      final delta = release.patches[version];
      var merged = false;
      if (delta != null) {
        try {
          if (await fileHash(File(_source)) != delta.base) {
            throw const FormatException('Different base');
          }
          _phase(Transfer.patch);
          await _save(delta.asset, patch, token, auto);
          if (token.isCancelled) return;
          _phase(Transfer.merge);
          await channel.invokeMethod<void>('merge', release.apk.size);
          merged = await release.apk.matches(incoming);
        } catch (_) {
          // Full APK is independently verified against the same signed manifest.
        }
        fallback = !merged;
      }
      if (!merged && !token.isCancelled) {
        _phase(Transfer.full);
        await _save(release.apk, incoming, token, auto);
      }
      if (!token.isCancelled) {
        await incoming.rename(_ready.path);
        _phase(Transfer.ready);
      }
    } catch (_) {
      _phase(Transfer.failed);
    } finally {
      for (final file in [patch, incoming]) {
        try {
          if (await file.exists()) await file.delete();
        } on FileSystemException {
          /* Evicted by Android. */
        }
      }
      if (token.isCancelled) transfer = Transfer.idle;
      _token = null;
      notifyListeners();
    }
  }

  Future<bool> install() async {
    if (!ready || busy || checking || !await available!.apk.matches(_ready)) {
      _phase(Transfer.failed);
      throw const FormatException('APK changed');
    }
    return await channel.invokeMethod<bool>('install') == true;
  }
}
