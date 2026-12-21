import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qiangqiang/journal.dart';
import 'package:qiangqiang/main.dart';
import 'package:qiangqiang/update_ui.dart';
import 'package:qiangqiang/updates.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const base = [1, 2, 3], apk = [4, 5, 6, 7, 8], patch = [8, 9];
Map<String, dynamic> asset(List<int> bytes) => {
  'size': bytes.length,
  'sha256': sha256.convert(bytes).toString(),
};
Map<String, dynamic> data(String v) => {
  'schema': 1,
  'package': 'app.qiangqiang.fit',
  'channel': 'stable',
  'version': v,
  'versionCode': 3,
  'notes': '增加训练计时器',
  'apk': asset(apk),
  'patches': [
    {
      'from': '1.1.0',
      'baseSha256': sha256.convert(base).toString(),
      ...asset(patch),
    },
  ],
};
Release release(String v) => Release.parse(jsonEncode(data(v)));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const info = MethodChannel('dev.fluttercommunity.plus/package_info');
  late Map<String, Object?> prefs;
  late Directory dir;
  late DateTime today;
  late int requests;
  late List<String> files;
  late bool wifi, signature, corruptPatch, corruptApk, badMerge;
  Future<Release> fetch() async {
    requests++;
    return release('1.2.0');
  }

  Future<ResponseBody> download(Uri uri, CancelToken token) async {
    files.add(uri.pathSegments.last);
    return ResponseBody.fromBytes(
      uri.path.endsWith('apk')
          ? (corruptApk ? [0] : apk)
          : (corruptPatch ? [0] : patch),
      200,
    );
  }

  UpdateController controller() =>
      UpdateController(fetch: fetch, download: download, now: () => today);
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('qq-updates-');
    final source = File('${dir.path}/old.apk');
    await source.writeAsBytes(base);
    prefs = {
      'automatic': true,
      'wifiOnly': false,
      'dir': dir.path,
      'installed': source.path,
    };
    today = DateTime(2026, 12, 21);
    wifi = signature = true;
    corruptPatch = corruptApk = badMerge = false;
    requests = 0;
    files = [];
    messenger.setMockMethodCallHandler(
      info,
      (call) async => {'version': '1.1.0', 'buildNumber': '2'},
    );
    messenger.setMockMethodCallHandler(UpdateController.channel, (call) async {
      if (call.method == 'read') return prefs;
      if (call.method == 'verify') return signature;
      if (call.method == 'wifi') return wifi;
      if (call.method == 'install') return true;
      if (call.method == 'merge') {
        await File('${dir.path}/incoming.apk')
            .writeAsBytes(badMerge ? base : apk);
        return null;
      }
      prefs[call.method] = call.arguments;
      return null;
    });
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(info, null);
    messenger.setMockMethodCallHandler(UpdateController.channel, null);
    await dir.delete(recursive: true);
  });
  test('稳定版本按数字比较，同版、低版本和不可覆盖安装的构建不提示', () {
    expect(release('1.10.0').newerThan('1.9.9', 2), isTrue);
    expect(release('1.1.0').newerThan('1.1.0', 2), isFalse);
    expect(release('1.0.5').newerThan('1.1.0', 2), isFalse);
    expect(release('1.2.0').newerThan('1.1.0', 3), isFalse);
  });
  test('先验证签名，再解析版本、稳定通道、包名和摘要', () async {
    final envelope = jsonEncode({
      'payload': base64Encode(utf8.encode(jsonEncode(data('1.3.0')))),
      'signature': 'AQ==',
    });
    expect((await Release.signed(envelope)).version, '1.3.0');
    signature = false;
    await expectLater(Release.signed(envelope), throwsFormatException);
    for (final invalid in [
      data('1.2.0-beta'),
      data('../../x'),
      data('1.2.0')..['package'] = 'other',
      data('1.2.0')..['channel'] = 'beta',
      data('1.2.0')..['apk'] = {'size': 1, 'sha256': 'bad'},
    ]) {
      expect(() => Release.parse(jsonEncode(invalid)), throwsFormatException);
    }
  });
  test('每日一次，重新打开或跳过均不重复提醒，手动检查可绕过开关', () async {
    final c = controller();
    await c.skip((await c.check())!);
    expect(await controller().check(), isNull);
    expect(requests, 1);
    today = DateTime(2026, 12, 22);
    expect(await controller().check(), isNull);
    expect(requests, 2);
    await c.setAutomatic(false);
    today = DateTime(2026, 12, 23);
    expect(await controller().check(), isNull);
    expect(requests, 2);
    expect((await controller().check(manual: true))?.version, '1.2.0');
  });
  test('网络异常静默，手动可重试，并发只发一次', () async {
    final c = UpdateController(
      fetch: () async {
        if (requests++ == 0) throw TimeoutException('offline');
        return release('1.1.0');
      },
    );
    await Future.wait([c.check(), c.check()]);
    expect(c.result, UpdateResult.failed);
    expect(requests, 1);
    await c.check();
    expect(requests, 1);
    await c.check(manual: true);
    expect(c.result, UpdateResult.current);
  });
  test('合并通过后复用缓存，安装前再次校验发现篡改', () async {
    final c = controller();
    await c.check();
    await c.prepare();
    expect(c.ready, isTrue);
    expect(await c.install(), isTrue);
    await c.prepare();
    expect(files, ['qiangqiang-1.1.0-to-1.2.0.bsdiff']);
    await File('${dir.path}/ready/update.apk').writeAsBytes(base);
    await expectLater(c.install(), throwsFormatException);
  });
  for (final scenario in ['补丁损坏', '合并错误', '旧包不同', '完整包损坏']) {
    test('$scenario 时自动回退并校验完整包', () async {
      corruptPatch = scenario == '补丁损坏' || scenario == '完整包损坏';
      corruptApk = scenario == '完整包损坏';
      badMerge = scenario == '合并错误';
      if (scenario == '旧包不同') {
        await File('${dir.path}/old.apk').writeAsBytes(apk);
      }
      final c = controller();
      await c.check();
      await c.prepare();
      expect(files.last, 'qiangqiang-1.2.0.apk');
      expect(c.fallback, isTrue);
      expect(c.ready, !corruptApk);
      expect(await File('${dir.path}/ready/update.apk').exists(), !corruptApk);
    });
  }
  test('非 Wi-Fi 不自动下载，手动仍可下载', () async {
    wifi = false;
    final c = controller();
    await c.check();
    await c.prepare(auto: true);
    expect(files, isEmpty);
    expect(c.transfer, Transfer.idle);
    await c.prepare();
    expect(c.ready, isTrue);
  });
  testWidgets('前台启动提示，跳过后设置页仍可手动检查', (t) async {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    t.view.physicalSize = const Size(360, 750);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final j = await Journal.open(
      factory: databaseFactoryFfiNoIsolate,
      file: inMemoryDatabasePath,
    );
    addTearDown(j.close);
    final c = controller();
    await t.pumpWidget(
      UpdateScope(
        controller: c,
        child: QiangApp(journal: j, now: () => today),
      ),
    );
    await t.pumpAndSettle();
    expect(c.result, UpdateResult.available);
    expect(find.text('发现新版本  v1.2.0'), findsOneWidget);
    expect(find.text('下载更新'), findsOneWidget);
    await t.tap(find.text('跳过此版本'));
    await t.pumpAndSettle();
    expect(prefs['skipped'], '1.2.0');
    await t.tap(find.byTooltip('个人设置'));
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView).last, const Offset(0, -1100));
    await t.pumpAndSettle();
    expect(find.text('v1.1.0'), findsOneWidget);
    await t.ensureVisible(find.text('检查更新'));
    await t.pumpAndSettle();
    await t.tap(find.text('检查更新'));
    await t.pumpAndSettle();
    expect(find.text('下载更新'), findsOneWidget);
    expect(requests, 2);
  });
}
