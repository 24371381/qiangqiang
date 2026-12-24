import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qiangqiang/journal.dart';
import 'package:qiangqiang/library.dart';
import 'package:qiangqiang/model.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final date = DateTime(2026, 12, 23);
  final a = Routine('上肢', [
    const Move('坐姿划船', 15, 10, 3),
    const Move('卧推', 18, 10, 4),
    const Move('卧推', 20, 6, 1),
  ]);
  final b = Routine('背部', [
    const Move('坐姿划船', 30, 6, 3),
    const Move('TRX 划船', 0, 10, 4),
  ]);
  final day = Session(
    routine: Routine('历史', [const Move('旧动作', 10, 10, 1)]),
    note: '保留备注',
  );
  final legacy = {
    'app': 'qiangqiang',
    'version': 1,
    'profile': const Profile(height: 170, cycle: 5),
    'days': {keyOf(date): day},
    'weights': {keyOf(date): 62.5},
    'plans': {'p1': a, 'p2': b},
  };
  late Directory temp;
  late String file;
  Future<Journal> open() =>
      Journal.open(factory: databaseFactoryFfiNoIsolate, file: file);
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('qq-catalog');
    file = '${temp.path}/qq.db';
  });
  tearDown(() async {
    await temp.delete(recursive: true);
  });

  Future<void> createV1(Map<String, Object?> source) async {
    final db = await databaseFactoryFfiNoIsolate.openDatabase(
      file,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, v) async {
          for (final t in ['profile', 'plans', 'weights', 'days']) {
            await db.execute(
              'CREATE TABLE $t (id TEXT PRIMARY KEY, value TEXT NOT NULL)',
            );
            final rows = t == 'profile' ? {'me': source[t]} : source[t] as Map;
            for (final row in rows.entries) {
              await db.insert(t, {
                'id': row.key,
                'value': jsonEncode(row.value),
              });
            }
          }
        },
      ),
    );
    await db.close();
  }

  test('没有计划的旧库升级后动作库仍为空，保留仅在历史中使用的动作', () async {
    await createV1({...legacy, 'plans': {}});
    final j = await open();
    addTearDown(j.close);
    expect(j.data.exercises, isEmpty);
    expect(j.data.presets, isEmpty);
    expect(j.data.days.values.single.routine!.moves.single.name, '旧动作');
  });

  test('旧库中的无效记录触发升级回滚，旧表及原始计划不变', () async {
    await createV1({
      ...legacy,
      'weights': {keyOf(date): -1},
    });
    await expectLater(open(), throwsFormatException);
    final db = await databaseFactoryFfiNoIsolate.openDatabase(file);
    addTearDown(db.close);
    expect(await db.getVersion(), 1);
    expect(
      await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE name IN ('exercises', 'presets')",
      ),
      isEmpty,
    );
    final plans = await db.query('plans', orderBy: 'id');
    expect(plans.map((r) => r['value']), [jsonEncode(a), jsonEncode(b)]);
  });

  test('真实旧库迁移，重复动作只入库一次，原计划和历史逐项保留，重启不重复导入', () async {
    await createV1(legacy);
    var j = await open();
    expect(j.data.exercises, unorderedEquals(['卧推', '坐姿划船', 'TRX 划船']));
    expect(j.data.presets, isEmpty);
    expect(jsonEncode(j.data.plans), jsonEncode(legacy['plans']));
    expect(jsonEncode(j.data.days), jsonEncode(legacy['days']));
    expect(j.data.profile.cycle, 5);
    expect(j.data.weights.values.single, 62.5);
    expect(j.data.export(), LogData.restore(jsonEncode(legacy), date).export());
    await j.close();
    j = await open();
    expect(j.data.exercises.length, 3);
    await j.close();
  });
  test('空库、选择约束、名称去重、重命名和删除保护，历史独立', () async {
    final j = await open();
    addTearDown(j.close);
    expect(j.data.exercises, isEmpty);
    await expectLater(j.savePlan('1', a), throwsFormatException);
    expect(j.data.plans, isEmpty);
    await j.saveExercise('卧推');
    await j.saveExercise(' 坐姿划船 ');
    await j.saveExercise('TRX');
    await expectLater(j.saveExercise('trx'), throwsA(isA<DatabaseException>()));
    await j.savePlan('1', a);
    await j.saveSession(date, Session(routine: a));
    await expectLater(j.removeExercise('卧推'), throwsFormatException);
    await j.saveExercise('杠铃卧推', previous: '卧推');
    expect(j.data.plans['1']!.moves.map((m) => m.name), [
      '坐姿划船',
      '杠铃卧推',
      '杠铃卧推',
    ]);
    expect(j.data.plans['1']!.moves.last.kg, 20);
    expect(j.data.days.values.single.routine!.moves.last.name, '卧推');
    await j.savePlan('1', null);
    await j.removeExercise('杠铃卧推');
    expect(j.data.hasExercise('杠铃卧推'), isFalse);
    expect(j.data.days.length, 1);
  });
  test('常用重量数值升序、编辑删除、独立于体重、v2 备份恢复', () async {
    var j = await open();
    await j.replace(LogData.restore(jsonEncode(legacy), date));
    for (final n in [5.0, 2.5, 20.0, 12.25]) {
      await j.savePreset(n);
    }
    await j.savePreset(10, previous: 2.5);
    await j.removePreset(5);
    await expectLater(j.savePreset(0), throwsFormatException);
    await expectLater(
      j.savePreset(20, previous: 10),
      throwsA(isA<DatabaseException>()),
    );
    expect(j.data.presets, [10, 12.25, 20]);
    final backup = j.data.export();
    final old = jsonDecode(backup)..['presets'] = [20, 12.25, 10];
    expect(LogData.restore(jsonEncode(old), date).presets, [10, 12.25, 20]);
    await j.close();
    j = await open();
    expect(j.data.export(), backup);
    await j.replace(LogData());
    await j.replace(LogData.restore(backup, date));
    expect(j.data.export(), backup);
    expect(j.data.weights.values.single, 62.5);
    await j.close();
    for (final key in ['presets', 'exercises']) {
      final map = jsonDecode(backup);
      map[key].add(map[key].first);
      expect(
        () => LogData.restore(jsonEncode(map), date),
        throwsFormatException,
      );
    }
  });
  test('动作库按拼音全文排序，支持拼音和首字母查找', () {
    final items = ExerciseName.sorted([
      '坐姿划船',
      '卧推',
      '深蹲',
      '哑铃弯举',
      '侧平举',
      '上斜卧推',
      'TRX',
    ]);
    expect(items.map((e) => e.name), [
      '侧平举',
      '上斜卧推',
      '深蹲',
      'TRX',
      '卧推',
      '哑铃弯举',
      '坐姿划船',
    ]);
    for (final q in ['坐姿', 'ZUOzi', 'zzhc', 'hua chuan']) {
      expect(items.last.matches(q), isTrue);
    }
    expect(items[3].matches('TrX'), isTrue);
  });
}
