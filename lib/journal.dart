import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'model.dart';

class Journal extends ChangeNotifier {
  Journal._(this._db, this.data);
  final Database _db;
  LogData data;
  static const _catalogs = ['exercises', 'presets'];
  static const _tables = ['profile', 'days', 'plans', 'weights', ..._catalogs];

  static Future<void> _create(Database db, List<String> tables) async {
    for (final table in tables) {
      await db.execute(
        'CREATE TABLE $table (id TEXT PRIMARY KEY, value TEXT NOT NULL)',
      );
    }
  }

  static Future<Journal> open({DatabaseFactory? factory, String? file}) async {
    final driver = factory ?? databaseFactory;
    final path = file ?? '${await driver.getDatabasesPath()}/qiangqiang.db';
    final db = await driver.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, version) => _create(db, _tables),
        onUpgrade: (db, old, version) async {
          // sqflite wraps the schema change and import in one transaction.
          if (old < 2) {
            await _create(db, _catalogs);
            final rows = await db.query('plans', orderBy: 'id');
            final plans = rows.map(
              (row) => Routine.read(jsonDecode(row['value'] as String)),
            );
            final batch = db.batch();
            for (final name in planExercises(plans)) {
              batch.insert('exercises', {
                'id': exerciseKey(name),
                'value': jsonEncode(name),
              });
            }
            await batch.commit(noResult: true);
            await _read(db);
          }
        },
      ),
    );
    try {
      return Journal._(db, await _read(db));
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  static Future<LogData> _read(DatabaseExecutor db) async {
    final Json raw = {};
    for (final table in _tables) {
      final rows = await db.query(table, orderBy: 'id');
      final Json items = {
        for (final row in rows)
          row['id'] as String: jsonDecode(row['value'] as String),
      };
      raw[table] = switch (table) {
        'profile' => items['me'] ?? const Profile().toJson(),
        'exercises' || 'presets' => items.values.toList(),
        _ => items,
      };
    }
    return LogData.read(raw);
  }

  // Read and validate before committing so the UI never reflects a failed write.
  Future<void> _commit(Future<void> Function(Transaction tx) change) async {
    data = await _db.transaction((tx) async {
      await change(tx);
      return _read(tx);
    });
    notifyListeners();
  }

  Future<void> _put(String table, String id, Object? value) =>
      _commit((tx) async {
        if (value == null) {
          await tx.delete(table, where: 'id = ?', whereArgs: [id]);
        } else {
          await tx.insert(table, {
            'id': id,
            'value': jsonEncode(value),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      });
  Future<void> saveProfile(Profile profile) => _put('profile', 'me', profile);
  Future<void> savePlan(String id, Routine? plan) => _put('plans', id, plan);
  Future<void> saveSession(DateTime date, Session? session) =>
      _put('days', keyOf(date), session);
  Future<void> saveWeight(DateTime date, double? kg) =>
      _put('weights', keyOf(date), kg);

  Future<void> saveExercise(String name, {String? previous}) => _commit((
    tx,
  ) async {
    final trimmed = name.trim();
    if (previous != null) {
      final old = exerciseKey(previous);
      check(
        await tx.delete('exercises', where: 'id = ?', whereArgs: [old]) == 1,
      );
      // Plans follow renames, but day records are independent snapshots.
      for (final row in await tx.query('plans')) {
        final plan = Routine.read(jsonDecode(row['value'] as String));
        if (!plan.moves.any((m) => exerciseKey(m.name) == old)) continue;
        final updated = Routine(
          plan.title,
          plan.moves.map(
            (m) => exerciseKey(m.name) == old
                ? Move(trimmed, m.kg, m.reps, m.sets)
                : m,
          ),
        );
        await tx.update(
          'plans',
          {'value': jsonEncode(updated)},
          where: 'id = ?',
          whereArgs: [row['id']],
        );
      }
    }
    await tx.insert('exercises', {
      'id': exerciseKey(trimmed),
      'value': jsonEncode(trimmed),
    });
  });
  Future<void> removeExercise(String name) =>
      _put('exercises', exerciseKey(name), null);

  Future<void> savePreset(double kg, {double? previous}) => _commit((tx) async {
    if (previous != null) {
      check(
        await tx.delete(
              'presets',
              where: 'id = ?',
              whereArgs: [decimal(previous)],
            ) ==
            1,
      );
    }
    await tx.insert('presets', {'id': decimal(kg), 'value': jsonEncode(kg)});
  });
  Future<void> removePreset(double kg) => _put('presets', decimal(kg), null);

  Future<void> replace(LogData backup) => _commit((tx) async {
    final batch = tx.batch();
    void add(String table, String id, Object value) {
      batch.insert(table, {'id': id, 'value': jsonEncode(value)});
    }

    for (final table in _tables) {
      batch.delete(table);
    }
    add('profile', 'me', backup.profile);
    backup.days.forEach((k, v) => add('days', k, v));
    backup.weights.forEach((k, v) => add('weights', k, v));
    backup.plans.forEach((k, v) => add('plans', k, v));
    for (final name in backup.exercises) {
      add('exercises', exerciseKey(name), name);
    }
    for (final load in backup.presets) {
      add('presets', decimal(load), load);
    }
    await batch.commit(noResult: true);
  });
  Future<void> close() => _db.close();
}
