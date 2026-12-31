import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qiangqiang/photo_album.dart';
import 'package:qiangqiang/photos.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('保存、重新读取、修改日期、删除和取消只处理私有副本', () async {
    final dir = await Directory.systemTemp.createTemp('qq-photos-');
    addTearDown(() => dir.delete(recursive: true));
    final root = Directory('${dir.path}/photos');
    final album = PhotoAlbum(directory: root);
    final source = await File('${dir.path}/original.png')
        .writeAsBytes([1, 2, 3]);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var serial = 0;
    messenger.setMockMethodCallHandler(PhotoAlbum.channel, (call) async {
      expect(call.method, 'pick');
      final result = <String>[];
      for (final time in [200, 300, 100]) {
        final copy = await source.copy(
          '${dir.path}/${time}_${serial++}_800x1200_id.img',
        );
        result.add(copy.path);
      }
      return result;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(PhotoAlbum.channel, null),
    );
    var now = DateTime(2027, 1, 1, 3, 59);
    await album.addPhotos(() => now, (items) async {
      expect(items.first.date, DateTime(2026, 12, 31));
      return items.first.date;
    });
    now = DateTime(2027, 1, 1, 4);
    await album.addPhotos(() => now, (items) async {
      expect(items.first.date, DateTime(2027));
      return null;
    });
    expect(album.photos.map((p) => p.taken), [300, 200, 100]);
    await album.redate(album.photos.last, DateTime(2027));
    final reopened = PhotoAlbum(directory: root);
    await reopened.load();
    expect(reopened.photos.map((p) => p.taken), [100, 300, 200]);
    expect(reopened.photos.first.date, DateTime(2027));
    expect(await reopened.photos.first.file.readAsBytes(), [1, 2, 3]);
    await reopened.remove(reopened.photos.first);
    await album.load();
    expect(album.photos.length, 2);
    expect(await source.exists(), isTrue);
    expect(dir.listSync().length, 2);
  });

  Future<Finder> viewer(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(400, 800);
    addTearDown(t.view.reset);
    final album = PhotoAlbum();
    for (final day in [3, 2, 1]) {
      album.photos.add(
        BodyPhoto.parse(File('2026-12-0${day}_100_200_400x800_id.img')),
      );
    }
    await t.pumpWidget(
      MaterialApp(home: Scaffold(body: PhotoPanel(album, DateTime.now))),
    );
    await t.tap(find.text('2026-12-03'));
    await t.pumpAndSettle();
    return find.byKey(const ValueKey('photo-gestures'));
  }

  testWidgets('双击放大后先移动照片，越过边缘再切换，支持返回上一张', (t) async {
    final area = await viewer(t);
    expect(find.text('1 / 3'), findsOneWidget);
    await t.tap(area);
    await t.pump(const Duration(milliseconds: 90));
    await t.tap(area);
    await t.pumpAndSettle();
    await t.drag(area, const Offset(-185, 0));
    await t.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
    await t.drag(area, const Offset(-280, 0));
    await t.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    await t.drag(area, const Offset(190, 0));
    await t.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
  });

  testWidgets('双指缩放时不换页，缩回原尺寸后可侧滑翻页', (t) async {
    final area = await viewer(t);
    final center = t.getCenter(area);
    final a = await t.startGesture(center - const Offset(30, 0));
    final b = await t.startGesture(center + const Offset(30, 0));
    await t.pump();
    for (final dx in <double>[65, 100, 140]) {
      await a.moveTo(center - Offset(dx, 0));
      await b.moveTo(center + Offset(dx, 0));
      await t.pump();
    }
    double maxZoom() => t
        .widgetList<Transform>(
          find.descendant(of: area, matching: find.byType(Transform)),
        )
        .map((w) => w.transform.getMaxScaleOnAxis())
        .reduce((a, b) => a > b ? a : b);
    expect(maxZoom(), greaterThan(1));
    await a.moveTo(center - const Offset(10, 0));
    await b.moveTo(center + const Offset(10, 0));
    await t.pump();
    expect(maxZoom(), 1);
    await a.up();
    await b.up();
    await t.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
    await t.drag(area, const Offset(-200, 0));
    await t.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
  });
}
