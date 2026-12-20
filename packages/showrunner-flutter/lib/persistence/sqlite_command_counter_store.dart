import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart' show SqliteException;
import 'package:sqlite_async/sqlite_async.dart';

import '../domain/chat/command_counters.dart';
import 'filesystem/atomic_file.dart';
import 'filesystem/file_transaction.dart';
import 'filesystem/safe_path.dart';
import 'sqlite_open_factory.dart';

const _applicationId = 1396917060; // SCCD
const _owner = 'showrunner-command-counters-v1\n';

/// Owns one asynchronous connection pool. SQL increments are serialized across
/// repository owners and touch one command/user, independent of history size.
final class SqliteCommandCounterStore {
  SqliteCommandCounterStore(this.directory);
  final Directory directory;
  Future<SqliteDatabase>? _opening;
  String? _canonicalPath;
  Future<void>? _closing;
  int _active = 0;
  Completer<void>? _drained;

  Future<File> _file(String name) => containedFile(directory, ['state', name]);

  Future<void> _checkOwner(File file) async {
    final marker = await _file('chat-command-counters.sqlite-owner');
    if (!await marker.exists()) return;
    if (await marker.length() > 64 || await marker.readAsString() != _owner) {
      throw const FormatException('Unsupported command counter owner.');
    }
    if (!await file.exists() || await file.length() < 100) {
      throw const FormatException(
        'Command counters are missing or incomplete. Restore a backup.',
      );
    }
  }

  Future<SqliteDatabase> _open() async {
    final file = await _file('chat-command-counters.sqlite');
    for (final suffix in ['-wal', '-shm', '-journal']) {
      await _file('chat-command-counters.sqlite$suffix');
    }
    await file.parent.create(recursive: true);
    await _checkOwner(file);
    _canonicalPath = await canonicalPath(file.path);
    final db = SqliteDatabase.withFactory(
      ShowrunnerSqliteOpenFactory(file.path),
    );
    try {
      await FileTransaction(
        directory: directory,
        id: 'command-counter-init',
        targets: const {},
      ).locked(() async {
        await _checkOwner(file);
        // Ownership/version are checked before persistent journal changes.
        await db.writeTransaction((tx) async {
          final version = (await tx.get('PRAGMA user_version')).values.first;
          final owner = (await tx.get('PRAGMA application_id')).values.first;
          if (version == 0 && owner == 0) {
            if ((await tx.getAll(
              "SELECT name FROM sqlite_master WHERE name NOT LIKE 'sqlite_%'",
            )).isNotEmpty) {
              throw const FormatException(
                'Unrecognized command counter database.',
              );
            }
            await tx.execute(
              'CREATE TABLE counters (id TEXT PRIMARY KEY, accepted INTEGER NOT NULL CHECK(accepted >= 0), dispatched INTEGER NOT NULL CHECK(dispatched >= 0), failed INTEGER NOT NULL CHECK(failed >= 0))',
            );
            await tx.execute(
              'CREATE TABLE user_counters (command_id TEXT NOT NULL REFERENCES counters(id) ON DELETE CASCADE, user_id TEXT NOT NULL, count INTEGER NOT NULL CHECK(count >= 0), PRIMARY KEY(command_id, user_id))',
            );
            await tx.execute(
              'CREATE TABLE counter_metadata (id INTEGER PRIMARY KEY CHECK(id = 1), imported INTEGER NOT NULL)',
            );
            await tx.execute('PRAGMA application_id = $_applicationId');
            await tx.execute('PRAGMA user_version = 1');
          } else if (version != 1 || owner != _applicationId) {
            throw const FormatException(
              'Unsupported command counter database.',
            );
          }
        });
        await db.writeLock((tx) async {
          if ((await tx.get('PRAGMA journal_mode = WAL')).values.first !=
              'wal') {
            throw StateError('Command counters require WAL mode.');
          }
        });
        await db.writeTransaction((tx) async {
          if (await tx.getOptional(
                'SELECT id FROM counter_metadata WHERE id = 1',
              ) !=
              null) {
            return;
          }
          final legacy = await _file('chat-command-counters.json');
          if (await legacy.exists()) {
            final data = jsonDecode(await legacy.readAsString());
            if (data is! Map ||
                data['version'] != 1 ||
                data['counters'] is! Map) {
              throw const FormatException('Unsupported command counter state.');
            }
            final values = (data['counters'] as Map).map(
              (key, value) => MapEntry(
                key as String,
                CommandCounters.fromJson(
                  Map<String, dynamic>.from(value as Map),
                ),
              ),
            );
            for (final entry in values.entries) {
              await _write(tx, entry.key, entry.value);
            }
          }
          await tx.execute('INSERT INTO counter_metadata VALUES (1, 1)');
        });
        final marker = await _file('chat-command-counters.sqlite-owner');
        if (!await marker.exists()) await writeAtomicText(marker, _owner);
      });
      return db;
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  Future<T> _run<T>(Future<T> Function(SqliteDatabase) action) async {
    if (_closing != null) throw StateError('Command counter store is closed.');
    _active++;
    try {
      final db = await (_opening ??= _open());
      final file = await _file('chat-command-counters.sqlite');
      if (!await file.exists()) {
        throw const FormatException('Command counter database is missing.');
      }
      if (await canonicalPath(file.path) != _canonicalPath) {
        throw StateError('Command counter directory changed while open.');
      }
      return await action(db);
    } on SqliteException {
      throw const FormatException(
        'Command counter operation failed. Stored data was preserved.',
      );
    } finally {
      if (--_active == 0) _drained?.complete();
    }
  }

  Future<Map<String, CommandCounters>> load() => _run(
    (db) => db.readTransaction((tx) async {
      final result = <String, CommandCounters>{};
      for (final row in await tx.getAll('SELECT * FROM counters')) {
        result[row['id'] as String] = CommandCounters(
          accepted: row['accepted'] as int,
          dispatched: row['dispatched'] as int,
          failed: row['failed'] as int,
        );
      }
      for (final row in await tx.getAll('SELECT * FROM user_counters')) {
        result[row['command_id']]!.users[row['user_id'] as String] =
            row['count'] as int;
      }
      return result;
    }),
  );

  static Future<void> _write(
    SqliteWriteContext tx,
    String id,
    CommandCounters value,
  ) async {
    await tx.execute(
      'INSERT INTO counters VALUES (?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET accepted=excluded.accepted, dispatched=excluded.dispatched, failed=excluded.failed',
      [id, value.accepted, value.dispatched, value.failed],
    );
    for (final user in value.users.entries) {
      await tx.execute('INSERT INTO user_counters VALUES (?, ?, ?)', [
        id,
        user.key,
        user.value,
      ]);
    }
  }

  /// Explicit resets retain the historical command list and replace its snapshot.
  Future<void> replace(Map<String, CommandCounters> values) => _run(
    (db) => db.writeTransaction((tx) async {
      await tx.execute('DELETE FROM counters');
      for (final entry in values.entries) {
        await _write(tx, entry.key, entry.value);
      }
    }),
  );

  Future<void> reset(
    String id, {
    bool usersOnly = false,
    String? userIdentity,
  }) => _run(
    (db) => db.writeTransaction((tx) async {
      if (!usersOnly) {
        await tx.execute(
          'UPDATE counters SET accepted=0, dispatched=0, failed=0 WHERE id=?',
          [id],
        );
      }
      await tx.execute(
        'DELETE FROM user_counters WHERE command_id=?${userIdentity == null ? '' : ' AND user_id=?'}',
        [id, ?userIdentity],
      );
    }),
  );

  /// The accepted reservation and dispatch outcome remain separate commits.
  /// Returned user counts contain only the affected identity, never the catalog.
  Future<CommandCounters> increment(
    String id, {
    int accepted = 0,
    int dispatched = 0,
    int failed = 0,
    String? userIdentity,
    required bool persistCounter,
    required bool persistUserCounter,
  }) => _run(
    (db) => db.writeTransaction((tx) async {
      await tx.execute(
        'INSERT INTO counters VALUES (?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET accepted=CASE WHEN ? THEN counters.accepted + excluded.accepted ELSE 0 END, dispatched=CASE WHEN ? THEN counters.dispatched + excluded.dispatched ELSE 0 END, failed=CASE WHEN ? THEN counters.failed + excluded.failed ELSE 0 END',
        [
          id,
          persistCounter ? accepted : 0,
          persistCounter ? dispatched : 0,
          persistCounter ? failed : 0,
          persistCounter,
          persistCounter,
          persistCounter,
        ],
      );
      if (!persistUserCounter) {
        await tx.execute('DELETE FROM user_counters WHERE command_id = ?', [
          id,
        ]);
      } else if (userIdentity != null && accepted > 0) {
        await tx.execute(
          'INSERT INTO user_counters VALUES (?, ?, ?) ON CONFLICT(command_id, user_id) DO UPDATE SET count = count + excluded.count',
          [id, userIdentity, accepted],
        );
      }
      final row = await tx.get('SELECT * FROM counters WHERE id = ?', [id]);
      final user = userIdentity == null || !persistUserCounter
          ? null
          : await tx.getOptional(
              'SELECT count FROM user_counters WHERE command_id = ? AND user_id = ?',
              [id, userIdentity],
            );
      return CommandCounters(
        accepted: row['accepted'] as int,
        dispatched: row['dispatched'] as int,
        failed: row['failed'] as int,
        users: {if (user != null) userIdentity!: user['count'] as int},
      );
    }),
  );

  Future<void> close() => _closing ??= _close();
  Future<void> _close() async {
    if (_active > 0) await (_drained ??= Completer<void>()).future;
    final opening = _opening;
    if (opening == null) return;
    final SqliteDatabase db;
    try {
      db = await opening;
    } catch (_) {
      return;
    }
    await db.close();
  }
}
