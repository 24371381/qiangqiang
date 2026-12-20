import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qiangqiang/main.dart';
import 'package:qiangqiang/journal.dart';
import 'package:qiangqiang/model.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final today = DateTime(2026, 12, 19);
const preview = bool.fromEnvironment('PREVIEW');
const boundary = ValueKey('preview');

Future<void> loadFont(String name, String file) async {
  final loader = FontLoader(name);
  loader.addFont(
    File(file).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
  );
  await loader.load();
}

Future<Journal> setup(
  WidgetTester t, {
  double width = 390,
  double height = 844,
  LogData? mock,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, height);
  addTearDown(t.view.reset);
  final j = await Journal.open(
    factory: databaseFactoryFfiNoIsolate,
    file: inMemoryDatabasePath,
  );
  addTearDown(j.close);
  if (mock != null) await j.replace(mock);
  await t.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: QiangApp(journal: j, now: () => today),
    ),
  );
  await t.pumpAndSettle();
  return j;
}

Future<void> snap(WidgetTester t, String name) async {
  await t.pumpAndSettle();
  await t.runAsync(() async {
    final render = t.renderObject<RenderRepaintBoundary>(find.byKey(boundary));
    final image = await render.toImage(pixelRatio: 1.5);
    final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    await File('build/$name.png').writeAsBytes(data.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> tap(WidgetTester t, String text) async {
  final f = find.text(text).last;
  if (f.hitTestable().evaluate().isEmpty) {
    await t.ensureVisible(f);
  }
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  sqfliteFfiInit();
  if (preview) {
    setUpAll(() async {
      await loadFont('sans-serif', r'C:\Windows\Fonts\msyh.ttc');
      await loadFont(
        'MaterialIcons',
        'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
      );
    });
  }
  testWidgets('首页快速打卡、撤销、补记、翻月和设置节奏', (t) async {
    final j = await setup(t);
    await tap(t, '训练打卡');
    expect(j.data.days.keys, ['2026-12-19']);
    expect(find.text('今日已打卡'), findsOneWidget);
    await tap(t, '查看记录');
    await tap(t, '撤销打卡');
    await tap(t, '撤销打卡');
    expect(j.data.days, isEmpty);
    for (final d in [18, 17, 16]) {
      await tap(t, '$d');
      await tap(t, '补记训练');
    }
    expect(find.text('今天休息'), findsOneWidget);
    await t.tap(find.byTooltip('上个月'));
    await t.pumpAndSettle();
    expect(find.text('2026年11月'), findsOneWidget);
    await tap(t, '本月');
    await t.tap(find.byTooltip('个人设置'));
    await t.pumpAndSettle();
    await tap(t, '练五休一');
    await tap(t, '保存设置');
    expect(j.data.profile.cycle, 5);
    expect(find.text('今天训练'), findsOneWidget);
  });
  testWidgets('添加动作、保存计划、记录到今天和单独调整完成量', (t) async {
    final j = await setup(t);
    await tap(t, '计划');
    await tap(t, '新建计划');
    await t.enterText(find.byType(TextField).first, '我的训练');
    await tap(t, '添加动作');
    await tap(t, '坐姿划船');
    await t.enterText(find.byType(TextField).at(2), '12.5');
    await tap(t, '确认动作');
    await tap(t, '保存计划');
    expect(j.data.plans.values.single.moves.single.kg, 12.5);
    await tap(t, '记录到今天');
    await tap(t, '调整完成量');
    await tap(t, '坐姿划船');
    await t.enterText(find.byType(TextField).at(2), '15');
    await tap(t, '确认动作');
    await tap(t, '完成调整');
    await tap(t, '确认打卡');
    expect(j.data.days.values.single.routine!.moves.single.kg, 15);
    expect(j.data.plans.values.single.moves.single.kg, 12.5);
  });
  testWidgets('小屏检查与体重编辑，删除和指南展开', (t) async {
    final j = await setup(t, width: 320, height: 660);
    await tap(t, '身体');
    await tap(t, '记录体重');
    await t.enterText(find.byType(TextField), '0');
    await tap(t, '保存体重');
    expect(j.data.weights, isEmpty);
    await t.enterText(find.byType(TextField), '60.3');
    await tap(t, '保存体重');
    expect(j.data.weights.values.single, 60.3);
    await tap(t, '记录体重');
    await tap(t, '删除记录');
    await tap(t, '删除');
    expect(j.data.weights, isEmpty);
    await tap(t, '指南');
    await tap(t, '坐姿划船');
    expect(find.textContaining('调整座位'), findsOneWidget);
    await tap(t, '饮食');
    await tap(t, '恢复');
    await tap(t, '计划');
    await tap(t, '日历');
  });
  if (preview) {
    testWidgets('生成独立示意记录的预览图', (t) async {
      final sample = Routine('背部与核心', [
        const Move('坐姿划船', 15, 10, 3),
        const Move('卷腹', 0, 8, 2),
      ]);
      final data = LogData(
        days: {
          for (final i in [1, 2, 4, 6, 7, 8, 10, 12, 14, 16, 17])
            keyOf(DateTime(2026, 12, i)): const Session(),
        },
        plans: {'x': sample},
        weights: {
          for (final (i, w) in [
            61.2,
            61.5,
            61.3,
            61.8,
            61.6,
            62.0,
            61.9,
          ].indexed)
            keyOf(DateTime(2026, 12, i * 3 + 1)): w,
        },
        profile: const Profile(height: 170, adult: true),
      );
      await setup(t, mock: data);
      await snap(t, 'calendar');
      for (final (label, name) in [
        ('计划', 'plans'),
        ('身体', 'body'),
        ('指南', 'guide'),
      ]) {
        await tap(t, label);
        if (label == '指南') await tap(t, '坐姿划船');
        await snap(t, name);
      }
    });
  }
}
