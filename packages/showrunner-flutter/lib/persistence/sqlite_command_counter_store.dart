import 'dart:convert';
import 'dart:io';

import 'package:sqlite_async/sqlite_async.dart';

import '../domain/chat/command_counters.dart';
import 'filesystem/safe_path.dart';
import 'managed_sqlite_store.dart';

const _applicationId = 1396917060; // SCCD
const _owner = 'showrunner-command-counters-v1\n';

/// Owns one asynchronous connection pool. SQL increments are serialized across
/// repository owners and touch one command/user, independent of history size.
final class SqliteCommandCounterStore {
  SqliteCommandCounterStore(this.directory)
    : _store = ManagedSqliteStore(
        directory: directory,
        pathSegments: const ['state', 'chat-command-counters.sqlite'],
        ownerMarkerSegments: const [
          'state',
          'chat-command-counters.sqlite-owner',
        ],
        ownerMarkerContent: _owner,
        transactionId: 'command-counter-init',
        applicationId: _applicationId,
        schemaVersion: 1,
        label: 'Command counter',
        onCreateSchema: (tx) async {
          await tx.execute(
            'CREATE TABLE counters (id TEXT PRIMARY KEY, accepted INTEGER NOT NULL CHECK(accepted >= 0), dispatched INTEGER NOT NULL CHECK(dispatched >= 0), failed INTEGER NOT NULL CHECK(failed >= 0))',
          );
          await tx.execute(
            'CREATE TABLE user_counters (command_id TEXT NOT NULL REFERENCES counters(id) ON DELETE CASCADE, user_id TEXT NOT NULL, count INTEGER NOT NULL CHECK(count >= 0), PRIMARY KEY(command_id, user_id))',
          );
          await tx.execute(
            'CREATE TABLE counter_metadata (id INTEGER PRIMARY KEY CHECK(id = 1), imported INTEGER NOT NULL)',
          );
        },
        onAfterWalInit: (db) => db.writeTransaction((tx) async {
          if (await tx.getOptional(
                'SELECT id FROM counter_metadata WHERE id = 1',
              ) !=
              null) {
            return;
          }
          final legacy = await containedFile(directory, [
            'state',
            'chat-command-counters.json',
          ]);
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
        }),
      );

  final Directory directory;
  final ManagedSqliteStore _store;

  Future<Map<String, CommandCounters>> load() => _store.run(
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
  Future<void> replace(Map<String, CommandCounters> values) => _store.run(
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
  }) => _store.run(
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
  }) => _store.run(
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

  Future<void> close() => _store.close();
}
