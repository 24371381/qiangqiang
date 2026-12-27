import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qiangqiang/journal.dart';
import 'package:qiangqiang/model.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final today = DateTime(2027, 1, 2);
  test('体重按本地凌晨四点分日，覆盖月末、闰日、年末和记录下限', () {
    for (final (time, expected) in [
      (DateTime(2026, 12, 27, 0, 1), '2026-12-26'),
      (DateTime(2026, 12, 27, 3, 59, 59, 999), '2026-12-26'),
      (DateTime(2026, 12, 27, 4), '2026-12-27'),
      (DateTime(2026, 12, 27, 23, 59), '2026-12-27'),
      (DateTime(2027, 1, 1, 1), '2026-12-31'),
      (DateTime(2028, 3, 1, 3), '2028-02-29'),
      (DateTime(2026, 1, 1, 1), '2026-01-01'),
    ]) {
      expect(keyOf(weightDay(time)), expected);
    }
  });
  LogData sample(List<int> offsets, {int cycle = 3}) => LogData(
    profile: Profile(cycle: cycle),
    days: {for (final n in offsets) keyOf(dayOf(today, n)): const Session()},
  );

  test('月、年按自然日计数，跨年连续，今天不参与推荐', () {
    final data = sample([-4, -3, -2, -1, 0]);
    expect(data.count(today), 2);
    expect(data.count(firstDay, year: true), 3);
    expect(data.previousStreak(today), 4);
    expect(data.streak(today), 5);
    expect(data.rest(today), isTrue);
    expect(sample([-2, -1, 0]).rest(today), isFalse);
    expect(sample([-3, -2, -1]).rest(today), isTrue);
    expect(sample([-3, -1, 0]).previousStreak(today), 1);
    expect(sample([-3, -2, 0]).previousStreak(today), 0);
  });
  test('练五休一阈值和闰日', () {
    expect(sample([-4, -3, -2, -1, 0], cycle: 5).rest(today), isFalse);
    expect(sample([-5, -4, -3, -2, -1], cycle: 5).rest(today), isTrue);
    expect(dayOf(DateTime(2028, 3), -1), DateTime(2028, 2, 29));
    expect(monthOf(firstDay, 12), DateTime(2027));
    expect(LogData().previousStreak(firstDay), 0);
  });
  test('BMI、缺失资料、年龄与阈值', () {
    const p = Profile(height: 170, adult: true);
    expect(p.bmi(61), closeTo(21.107, 0.001));
    expect(p.bmi(null), isNull);
    expect(const Profile().bmi(61), isNull);
    expect(const Profile().category(21), isNull);
    expect([18.49, 18.5, 25.0, 30.0].map(p.category), [
      '体重偏低',
      '健康范围',
      '超重',
      '肥胖',
    ]);
  });
  test('输入：拒绝负数、空、非有限、精度超限，自重允许零', () {
    for (final value in ['0', 'NaN', '-2', '1e2', '12.123', 'Infinity', '']) {
      expect(measure(value), isNull);
    }
    expect(measure('0', allowZero: true), 0);
    expect(measure('22.25'), 22.25);
    expect(decimal(100.00), '100');
    expect(decimal(60.10), '60.1');
  });
  test('校验备份拒绝损坏、越界日期和错误版本', () {
    final raw = sample([0]).export();
    expect(LogData.restore(raw, today).export(), raw);
    for (final bad in [
      '{}',
      'oops',
      raw.replaceFirst('"version":2', '"version":9'),
      raw.replaceFirst('2027-01-02', '2027-02-30'),
      raw.replaceFirst('2027-01-02', '2025-01-02'),
      raw.replaceFirst('2027-01-02', '2027-01-03'),
      raw.replaceFirst('"cycle":3', '"cycle":7'),
    ]) {
      expect(() => LogData.restore(bad, today), throwsFormatException);
    }
  });
  test('SQLite 断开重连、模板与历史独立、同日更新和事务恢复', () async {
    final dir = await Directory.systemTemp.createTemp('qiang-test');
    final file = '${dir.path}/test.db';
    Future<Journal> open() =>
        Journal.open(factory: databaseFactoryFfiNoIsolate, file: file);
    var j = await open();
    addTearDown(() async {
      await j.close();
      await dir.delete(recursive: true);
    });
    final r = Routine('背部', [const Move('划船', 12.5, 8, 3)]);
    await j.saveProfile(const Profile(name: '测试', cycle: 5, height: 172.5));
    await j.saveExercise('划船');
    await j.savePlan('1', r);
    await j.saveSession(today, Session(routine: r, note: '很好'));
    await j.saveWeight(today, 63);
    await j.saveWeight(today, 64.2);
    await j.saveWeight(firstDay, 60);
    final raw = j.data.export();
    await j.savePlan('1', Routine('背部', [const Move('划船', 20, 10, 4)]));
    expect(j.data.days.values.single.routine!.moves.single.kg, 12.5);
    await j.savePlan('1', null);
    await j.close();
    j = await open();
    expect(j.data.profile.name, '测试');
    expect(j.data.plans, isEmpty);
    expect(j.data.days.values.single.note, '很好');
    expect(j.data.weights.length, 2);
    expect(j.data.weights[j.data.weighDates.first], 64.2);
    await j.saveSession(today, null);
    await j.saveWeight(firstDay, null);
    expect(j.data.days, isEmpty);
    await j.replace(LogData.restore(raw, today));
    expect(j.data.export(), raw);
    await expectLater(
      j.replace(LogData(weights: {keyOf(today): -1})),
      throwsFormatException,
    );
    expect(j.data.export(), raw);
    await j.close();
    j = await open();
    expect(j.data.export(), raw);
  });
}
