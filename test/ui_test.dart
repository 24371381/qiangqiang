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
final loadField = find.byKey(const ValueKey('move-重量 kg'));
final loadOptions = find.byKey(const ValueKey('load-options'));
const sampleLoads = [54.7, 47.7, 40.9, 34.1, 27.3, 20.5, 13.6, 6.8];

Future<void> openLoads(WidgetTester t) async {
  expect(loadOptions, findsNothing);
  await t.tap(loadField);
  await t.pumpAndSettle();
  expect(loadOptions, findsOneWidget);
}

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
  DateTime Function()? now,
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
      child: QiangApp(journal: j, now: now ?? () => today),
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
  testWidgets('趋势可点选，按相邻自然日比较且不跨缺测日期', (t) async {
    await setup(
      t,
      width: 320,
      height: 660,
      mock: LogData(
        weights: {
          '2026-12-14': 60,
          '2026-12-16': 61.1,
          '2026-12-17': 61.1,
          '2026-12-18': 61.25,
          '2026-12-19': 61,
        },
      ),
    );
    await tap(t, '身体');
    final chart = find.byKey(const ValueKey('weight-trend'));
    await t.ensureVisible(chart);
    await t.pumpAndSettle();
    final rect = t.getRect(chart);
    await t.tapAt(rect.topRight + const Offset(-6, 49));
    await t.pumpAndSettle();
    // The latest measurement card and the selected point show the same day.
    expect(find.text('2026年12月19日'), findsNWidgets(2));
    expect(find.text('较前一天 -0.25 kg'), findsOneWidget);
    for (final label in ['较前一天 +0.15 kg', '与前一天持平', '前一天无记录']) {
      await t.tap(find.byTooltip('上一条测量'));
      await t.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
    }
    await tap(t, '全部记录');
    await tap(t, '近 30 天');
    expect(find.text('前一天无记录'), findsNothing);
  });
  testWidgets('密集趋势仍可选中区间第一天，并读取区间外的前一天', (t) async {
    await setup(
      t,
      mock: LogData(
        weights: {
          for (int n = 0; n <= 45; n++) keyOf(dayOf(today, -n)): 60 + n * .1,
        },
      ),
    );
    await tap(t, '身体');
    final chart = find.byKey(const ValueKey('weight-trend'));
    await t.tapAt(t.getTopLeft(chart) + const Offset(48, 25));
    await t.pumpAndSettle();
    expect(find.text('前一天无记录'), findsOneWidget);
    await tap(t, '全部记录');
    await tap(t, '近 30 天');
    await t.tapAt(t.getTopLeft(chart) + const Offset(48, 25));
    await t.pumpAndSettle();
    expect(find.text('较前一天 -0.1 kg'), findsOneWidget);
  });
  testWidgets('零点后体重默认归前一天，保留旧数据，训练仍按自然日打卡', (t) async {
    var clock = DateTime(2026, 12, 27, 0, 1);
    final j = await setup(
      t,
      now: () => clock,
      mock: LogData(weights: {'2026-12-25': 61.5, '2026-12-27': 62}),
    );
    await tap(t, '训练打卡');
    expect(j.data.days.keys, ['2026-12-27']);
    await tap(t, '身体');
    await tap(t, '记录体重');
    expect(find.text('2026年12月26日'), findsOneWidget);
    await t.enterText(find.byType(TextField), '61.8');
    await tap(t, '保存体重');
    expect(j.data.weights, {
      '2026-12-25': 61.5,
      '2026-12-26': 61.8,
      '2026-12-27': 62,
    });
    await tap(t, '记录体重');
    expect(find.text('61.8'), findsOneWidget);
    await t.tap(find.byTooltip('关闭').last);
    await t.pumpAndSettle();
    clock = DateTime(2026, 12, 27, 4);
    await t.pump(const Duration(hours: 4));
    await tap(t, '记录体重');
    expect(find.text('62'), findsOneWidget);
    expect(find.text('2026年12月27日'), findsWidgets);
    await t.tap(find.byTooltip('关闭').last);
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView).first, const Offset(0, -700));
    await t.pumpAndSettle();
    await tap(t, '2026年12月25日');
    await t.enterText(find.byType(TextField), '61.6');
    await tap(t, '保存体重');
    expect(j.data.weights, {
      '2026-12-25': 61.6,
      '2026-12-26': 61.8,
      '2026-12-27': 62,
    });
  });
  testWidgets('填写期间跨过凌晨四点，保存前确认新日期', (t) async {
    var clock = DateTime(2026, 12, 27, 3, 59);
    final j = await setup(t, now: () => clock);
    await tap(t, '身体');
    await tap(t, '记录体重');
    await t.enterText(find.byType(TextField), '62');
    clock = DateTime(2026, 12, 27, 4);
    await tap(t, '保存体重');
    expect(j.data.weights, isEmpty);
    await tap(t, '记入12月27日');
    expect(j.data.weights, {'2026-12-27': 62});
  });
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
    expect(find.text('还没有动作'), findsOneWidget);
    await tap(t, '新建动作');
    await t.enterText(find.byType(TextField).last, '坐姿划船');
    await tap(t, '保存到动作库');
    expect(j.data.exercises, ['坐姿划船']);
    await t.enterText(find.byKey(const ValueKey('move-重量 kg')), '12.5');
    await tap(t, '确认动作');
    await tap(t, '保存计划');
    expect(j.data.plans.values.single.moves.single.kg, 12.5);
    await tap(t, '记录到今天');
    await tap(t, '调整完成量');
    await tap(t, '坐姿划船');
    await t.enterText(find.byKey(const ValueKey('move-重量 kg')), '15');
    await tap(t, '确认动作');
    await tap(t, '完成调整');
    await tap(t, '确认打卡');
    expect(j.data.days.values.single.routine!.moves.single.kg, 15);
    expect(j.data.plans.values.single.moves.single.kg, 12.5);
  });
  testWidgets('小屏检查、体重编辑删除和空库导航', (t) async {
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
    expect(find.text('指南'), findsNothing);
    await tap(t, '动作');
    expect(find.text('还没有动作'), findsOneWidget);
    await tap(t, '计划');
    expect(find.text('从示例开始'), findsNothing);
    expect(find.text('常用重量'), findsOneWidget);
    await tap(t, '日历');
  });
  testWidgets('动作库新增、拼音检索与常用重量管理，直接补记并填写完成量', (t) async {
    final j = await setup(t, width: 320, height: 660);
    await tap(t, '动作');
    for (final name in ['坐姿划船', '侧平举']) {
      await tap(t, '新建动作');
      await t.enterText(find.byType(TextField).last, name);
      await tap(t, '保存到动作库');
    }
    expect(
      t.getTopLeft(find.text('侧平举')).dy,
      lessThan(t.getTopLeft(find.text('坐姿划船')).dy),
    );
    await t.enterText(find.byType(TextField).first, 'zzhc');
    await t.pumpAndSettle();
    expect(find.text('侧平举'), findsNothing);
    expect(find.text('坐姿划船'), findsOneWidget);
    await tap(t, '计划');
    await tap(t, '常用重量');
    for (final weight in ['5', '20', '12.5']) {
      await t.enterText(find.byType(TextField).last, weight);
      await tap(t, '添加重量');
    }
    await tap(t, '5 kg');
    await t.enterText(find.byType(TextField).last, '7.5');
    await tap(t, '保存重量');
    await tap(t, '完成');
    expect(j.data.presets, [7.5, 12.5, 20]);
    await tap(t, '日历');
    await tap(t, '18');
    await tap(t, '从动作库添加');
    await tap(t, '侧平举');
    await openLoads(t);
    await tap(t, '12.5 kg');
    expect(loadOptions, findsNothing);
    await t.enterText(find.byKey(const ValueKey('move-每组次数')), '8');
    await t.enterText(find.byKey(const ValueKey('move-组数')), '4');
    await tap(t, '确认动作');
    await tap(t, '补记训练');
    final actual = j.data.days['2026-12-18']!.routine!.moves.single;
    expect(
      [actual.name, actual.kg, actual.reps, actual.sets],
      ['侧平举', 12.5, 8, 4],
    );
    expect(j.data.plans, isEmpty);
  });
  testWidgets('套用计划后加练和切换动作，保存时不改计划', (t) async {
    final j = await setup(
      t,
      mock: LogData(
        exercises: ['坐姿划船', '侧平举'],
        plans: {
          'p': Routine('方案甲', [const Move('坐姿划船', 15, 10, 3)]),
        },
      ),
    );
    await tap(t, '18');
    await tap(t, '从计划选择');
    await tap(t, '方案甲');
    await tap(t, '从动作库添加');
    await tap(t, '坐姿划船');
    await tap(t, '换动作');
    await tap(t, '侧平举');
    await openLoads(t);
    await tap(t, '管理');
    await t.enterText(find.byType(TextField).last, '6.25');
    await tap(t, '添加重量');
    await tap(t, '完成');
    await tap(t, '6.25 kg');
    await tap(t, '确认动作');
    await tap(t, '补记训练');
    final moves = j.data.days.values.single.routine!.moves;
    expect(moves.map((m) => m.name), ['坐姿划船', '侧平举']);
    expect(moves.last.kg, 6.25);
    expect(j.data.plans['p']!.moves.single.kg, 15);
  });
  testWidgets('新建计划选择库内动作和常用重量，重命名后阻止误删', (t) async {
    final j = await setup(
      t,
      mock: LogData(exercises: ['卧推', '划船'], presets: [12.5, 25]),
    );
    await tap(t, '计划');
    await tap(t, '新建计划');
    await t.enterText(find.byType(TextField).first, '计划甲');
    await tap(t, '添加动作');
    await tap(t, '卧推');
    await openLoads(t);
    await tap(t, '25 kg');
    await tap(t, '确认动作');
    await tap(t, '保存计划');
    expect(j.data.plans.values.single.moves.single.kg, 25);
    await tap(t, '动作');
    await tap(t, '卧推');
    await t.enterText(find.byType(TextField).last, '划船');
    await tap(t, '保存名称');
    expect(find.text('动作库里已有这个名称'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '哑铃卧推');
    await tap(t, '保存名称');
    expect(j.data.plans.values.single.moves.single.name, '哑铃卧推');
    await t.tap(find.byTooltip('管理哑铃卧推'));
    await t.pumpAndSettle();
    await tap(t, '删除动作');
    expect(find.text('动作正在使用'), findsOneWidget);
    await tap(t, '知道了');
    expect(j.data.exercises.length, 2);
  });
  testWidgets('从降序旧数据打开管理页，修改动作时按升序滚动到末尾的自重', (t) async {
    final j = await setup(
      t,
      width: 320,
      height: 660,
      mock: LogData(
        exercises: ['窄距划船'],
        presets: sampleLoads,
        plans: {
          'p': Routine('计划甲', [const Move('窄距划船', 47.7, 12, 4)]),
        },
      ),
    );
    await tap(t, '计划');
    await tap(t, '常用重量');
    expect(
      t
          .widgetList<InputChip>(find.byType(InputChip))
          .map((chip) => (chip.label as Text).data),
      sampleLoads.reversed.map((kg) => '$kg kg'),
    );
    await tap(t, '完成');
    await t.tap(find.byTooltip('编辑计划'));
    await t.pumpAndSettle();
    await tap(t, '窄距划船');
    expect(find.text('常用重量'), findsNothing);
    expect(find.text('6.8 kg'), findsNothing);
    await openLoads(t);
    t.view.viewInsets = const FakeViewPadding(bottom: 294);
    await t.pumpAndSettle();
    expect(t.getRect(loadOptions).bottom, lessThan(t.getRect(loadField).top));
    expect(
      t.getTopLeft(find.text('6.8 kg')).dy,
      lessThan(t.getTopLeft(find.text('13.6 kg')).dy),
    );
    await t.drag(loadOptions, const Offset(0, -520));
    await t.pumpAndSettle();
    final self = find.descendant(of: loadOptions, matching: find.text('自重'));
    expect(self.hitTestable(), findsOneWidget);
    expect(
      t.getTopLeft(self).dy,
      greaterThan(t.getTopLeft(find.text('54.7 kg')).dy),
    );
    await t.tap(self);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(loadOptions, findsNothing);
    await tap(t, '确认动作');
    await tap(t, '保存计划');
    final m = j.data.plans['p']!.moves.single;
    expect([m.kg, m.reps, m.sets], [0, 12, 4]);
  });
  testWidgets('重量选项随焦点收起，手动输入不受列表限制', (t) async {
    final j = await setup(
      t,
      mock: LogData(exercises: ['划船'], presets: [15, 5]),
    );
    await tap(t, '18');
    await tap(t, '从动作库添加');
    await tap(t, '划船');
    await openLoads(t);
    await t.tap(find.byKey(const ValueKey('move-组数')));
    await t.pumpAndSettle();
    expect(loadOptions, findsNothing);
    await openLoads(t);
    await t.enterText(loadField, '17.25');
    await t.pumpAndSettle();
    expect(loadOptions, findsNothing);
    await tap(t, '确认动作');
    await tap(t, '补记训练');
    expect(j.data.days.values.single.routine!.moves.single.kg, 17.25);
    expect(j.data.presets, [5, 15]);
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
        exercises: [
          '坐姿划船',
          '卷腹',
          '哑铃弯举',
          '哑铃卧推',
          '杠铃卧推',
          '侧平举',
          '上斜卧推',
          '深蹲',
          'TRX 划船',
          '臀桥',
          '腿举',
          '引体向上',
          '坐姿推胸',
        ],
        presets: sampleLoads,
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
        ('动作', 'library'),
        ('身体', 'body'),
      ]) {
        await tap(t, label);
        await snap(t, name);
        if (label == '计划') {
          await tap(t, '常用重量');
          await snap(t, 'presets');
          await tap(t, '完成');
        }
      }
      await tap(t, '日历');
      await tap(t, '18');
      await snap(t, 'day');
      await tap(t, '从动作库添加');
      await t.enterText(find.byType(TextField).last, 'ylwt');
      await t.pumpAndSettle();
      await tap(t, '哑铃卧推');
      await openLoads(t);
      await tap(t, '13.6 kg');
      await snap(t, 'move');
      await openLoads(t);
      await snap(t, 'load-options');
      await t.drag(loadOptions, const Offset(0, -400));
      await t.pumpAndSettle();
      await snap(t, 'load-last');
    });
  }
}
