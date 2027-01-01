import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:atomfit/data/db/app_database.dart';
import 'package:atomfit/data/db/schema.dart';

/// BA-011: the back exercise is called "Lat pulldown". A database written by
/// the first release still holds the old name, so the upgrade has to rename it
/// in the catalogue, in the built-in programs, in the logged sets and in the
/// workout that was left in progress.
void main() {
  sqfliteFfiInit();

  group('schema migrations', () {
    late Directory tempDir;
    late String dbPath;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('atomfit_migration');
      dbPath = '${tempDir.path}${Platform.pathSeparator}atomfit.db';
    });

    tearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    test('renames the back exercise in a version 1 database', () async {
      // A database created by the first release.
      final Database old = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (Database db, int version) async {
            for (final String statement in kCreateStatements) {
              await db.execute(statement);
            }
            for (final String statement in kCreateIndexes) {
              await db.execute(statement);
            }
          },
        ),
      );

      const String stamp = '2026-10-18T00:00:00.000Z';
      await old.insert('exercises', <String, Object?>{
        'id': 'cat7',
        'name': 'Lateral pushdown',
        'description': 'Cable or band lateral pushdown for triceps and lats.',
        'category': 'Arms',
        'search_index': 'lateral pushdown arms',
        'created_at_utc': stamp,
        'updated_at_utc': stamp,
      });
      await old.insert('programs', <String, Object?>{
        'id': 'p_push',
        'name': 'Push Day',
        'exercises':
            '[{"name":"Chest press","sets":3,"reps":8,"weightKg":22.5},'
                '{"name":"Lateral pushdown","sets":3,"reps":12,"weightKg":18}]',
        'created_at_utc': stamp,
        'updated_at_utc': stamp,
      });
      await old.insert('set_logs', <String, Object?>{
        'id': 'set-1',
        'exercise_name': 'Lateral pushdown',
        'weight_kg': 18.0,
        'reps': 12,
        'created_at_utc': stamp,
        'updated_at_utc': stamp,
      });
      await old.insert('app_state', <String, Object?>{
        'key': 'activeWorkout',
        'value': '{"exerciseName":"Lateral pushdown","reps":4}',
        'updated_at_utc': stamp,
      });
      await old.close();

      // Reopening through [AppDatabase] applies the upgrade.
      final AppDatabase upgraded =
          AppDatabase(factory: databaseFactoryFfi, path: dbPath);
      final Database db = await upgraded.database;

      expect(await db.getVersion(), initialSchemaVersion);

      final Map<String, Object?> exercise = (await db.query(
        'exercises',
        where: 'id = ?',
        whereArgs: <Object?>['cat7'],
      ))
          .single;
      expect(exercise['name'], 'Lat pulldown');
      expect(exercise['category'], 'Back');
      expect(exercise['description'], isNot(contains('Lateral pushdown')));
      expect(exercise['search_index'], contains('lat pulldown'));

      final Map<String, Object?> program = (await db.query('programs',
              where: 'id = ?', whereArgs: <Object?>['p_push']))
          .single;
      expect(program['exercises'], contains('Lat pulldown'));
      expect(program['exercises'], isNot(contains('Lateral pushdown')));

      final Map<String, Object?> log = (await db.query(
        'set_logs',
        where: 'id = ?',
        whereArgs: <Object?>['set-1'],
      ))
          .single;
      expect(log['exercise_name'], 'Lat pulldown');

      final Map<String, Object?> state = (await db.query(
        'app_state',
        where: 'key = ?',
        whereArgs: <Object?>['activeWorkout'],
      ))
          .single;
      expect(state['value'], contains('Lat pulldown'));
      expect(state['value'], isNot(contains('Lateral pushdown')));

      await upgraded.close();
    });

    test('leaves a database without the old name untouched', () async {
      final Database old = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (Database db, int version) async {
            for (final String statement in kCreateStatements) {
              await db.execute(statement);
            }
          },
        ),
      );
      await old.close();

      final AppDatabase upgraded =
          AppDatabase(factory: databaseFactoryFfi, path: dbPath);
      final Database db = await upgraded.database;
      expect(await db.getVersion(), initialSchemaVersion);
      expect(await db.query('exercises'), isEmpty);
      await upgraded.close();
    });

    test('adds the session note column to an older database', () async {
      // A database from before the note feature: same tables, no note column.
      final Database old = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (Database db, int version) async {
            for (final String statement in kCreateStatements) {
              await db.execute(statement);
            }
          },
        ),
      );
      await old.execute('ALTER TABLE sessions DROP COLUMN note');
      await old.close();

      final AppDatabase upgraded =
          AppDatabase(factory: databaseFactoryFfi, path: dbPath);
      final Database db = await upgraded.database;
      final List<Map<String, Object?>> columns =
          await db.rawQuery('PRAGMA table_info(sessions)');
      expect(
        columns.map((Map<String, Object?> column) => column['name']),
        contains('note'),
      );
      await upgraded.close();
    });

    test('adds program_id and backfills it from the program name', () async {
      // A database from before the progression graphs: no program_id column.
      final Database old = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (Database db, int version) async {
            for (final String statement in kCreateStatements) {
              await db.execute(statement);
            }
          },
        ),
      );

      const String stamp = '2026-10-18T00:00:00.000Z';
      for (final String id in <String>['p_push', 'p_pull']) {
        await old.insert('programs', <String, Object?>{
          'id': id,
          'name': id == 'p_push' ? 'Push Day' : 'Pull Day',
          'created_at_utc': stamp,
          'updated_at_utc': stamp,
        });
      }
      Future<void> session(String id, String name, String type) async {
        await old.insert('sessions', <String, Object?>{
          'id': id,
          'name': name,
          'type': type,
          'created_at_utc': stamp,
          'updated_at_utc': stamp,
        });
      }

      await session('s1', 'Push Day', 'full');
      await session('s2', 'Pull Day (Quick Micro)', 'micro');
      await session('s3', 'Push Day', 'stitched');
      await session('s4', 'Evening walk', 'full');
      await old.execute('ALTER TABLE sessions DROP COLUMN program_id');
      await old.close();

      final AppDatabase upgraded =
          AppDatabase(factory: databaseFactoryFfi, path: dbPath);
      final Database db = await upgraded.database;
      final List<Map<String, Object?>> rows =
          await db.query('sessions', orderBy: 'id');
      Map<String, Object?> byId(String id) =>
          rows.firstWhere((Map<String, Object?> row) => row['id'] == id);

      expect(byId('s1')['program_id'], 'p_push');
      expect(byId('s2')['program_id'], 'p_pull');
      // Stitched parents reference children and never belong to a program.
      expect(byId('s3')['program_id'], '');
      // A session with no matching program stays unattributed.
      expect(byId('s4')['program_id'], '');
      await upgraded.close();
    });

    test('adds auto_micro_classifier and defaults existing settings to off',
        () async {
      // A database from before the Preferences toggle: the settings table has
      // no auto_micro_classifier column and already holds a row.
      final Database old = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (Database db, int version) async {
            for (final String statement in kCreateStatements) {
              await db.execute(statement);
            }
          },
        ),
      );

      const String stamp = '2026-10-18T00:00:00.000Z';
      await old.insert('settings', <String, Object?>{
        'id': 'settings_u_1',
        'user_id': 'u_1',
        'created_at_utc': stamp,
        'updated_at_utc': stamp,
      });
      await old
          .execute('ALTER TABLE settings DROP COLUMN auto_micro_classifier');
      await old.close();

      final AppDatabase upgraded =
          AppDatabase(factory: databaseFactoryFfi, path: dbPath);
      final Database db = await upgraded.database;
      final List<Map<String, Object?>> columns =
          await db.rawQuery('PRAGMA table_info(settings)');
      expect(
        columns.map((Map<String, Object?> column) => column['name']),
        contains('auto_micro_classifier'),
      );
      final List<Map<String, Object?>> rows = await db.query('settings');
      expect(rows, hasLength(1));
      expect(rows.single['auto_micro_classifier'], 0);
      await upgraded.close();
    });

    test('adds open_app_on_rest_end and defaults existing settings to off',
        () async {
      final Database old = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (Database db, int version) async {
            for (final String statement in kCreateStatements) {
              await db.execute(statement);
            }
          },
        ),
      );

      const String stamp = '2026-10-18T00:00:00.000Z';
      await old.insert('settings', <String, Object?>{
        'id': 'settings_u_1',
        'user_id': 'u_1',
        'created_at_utc': stamp,
        'updated_at_utc': stamp,
      });
      await old
          .execute('ALTER TABLE settings DROP COLUMN open_app_on_rest_end');
      await old.close();

      final AppDatabase upgraded =
          AppDatabase(factory: databaseFactoryFfi, path: dbPath);
      final Database db = await upgraded.database;
      final List<Map<String, Object?>> columns =
          await db.rawQuery('PRAGMA table_info(settings)');
      expect(
        columns.map((Map<String, Object?> column) => column['name']),
        contains('open_app_on_rest_end'),
      );
      final List<Map<String, Object?>> rows = await db.query('settings');
      expect(rows, hasLength(1));
      expect(rows.single['open_app_on_rest_end'], 0);
      await upgraded.close();
    });
  });
}
