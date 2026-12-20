import 'dart:async';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart' show SqliteException;
import 'package:sqlite_async/sqlite_async.dart';

import 'filesystem/atomic_file.dart';
import 'filesystem/file_transaction.dart';
import 'filesystem/safe_path.dart';
import 'sqlite_open_factory.dart';

/// Shared lifecycle, owner-marker, WAL enforcement, canonical-path drift check
/// and drained-close wrapper for owned SQLite stores in `lib/persistence/`.
final class ManagedSqliteStore {
  ManagedSqliteStore({
    required this.directory,
    required this.pathSegments,
    required this.ownerMarkerSegments,
    required this.ownerMarkerContent,
    required this.transactionId,
    required this.applicationId,
    required this.schemaVersion,
    required this.label,
    required this.onCreateSchema,
    this.onAfterWalInit,
  });

  final Directory directory;
  final List<String> pathSegments;
  final List<String> ownerMarkerSegments;
  final String ownerMarkerContent;
  final String transactionId;
  final int applicationId;
  final int schemaVersion;
  final String label;
  final Future<void> Function(SqliteWriteContext tx) onCreateSchema;
  final Future<void> Function(SqliteDatabase db)? onAfterWalInit;

  Future<SqliteDatabase>? _opening;
  String? _canonicalPath;
  Future<void>? _closing;
  int _active = 0;
  Completer<void>? _drained;

  Future<File> _dbFile() => containedFile(directory, pathSegments);
  Future<File> _ownerFile() => containedFile(directory, ownerMarkerSegments);

  Future<void> _checkOwner(File file) async {
    final marker = await _ownerFile();
    if (!await marker.exists()) return;
    if (await marker.length() > 64 ||
        await marker.readAsString() != ownerMarkerContent) {
      throw FormatException('Unsupported $label owner.');
    }
    if (!await file.exists() || await file.length() < 100) {
      throw FormatException(
        '$label database is missing or incomplete. Restore a backup.',
      );
    }
  }

  Future<SqliteDatabase> _open() async {
    final file = await _dbFile();
    final baseName = pathSegments.last;
    final parentSegments = pathSegments.sublist(0, pathSegments.length - 1);
    for (final suffix in const ['-wal', '-shm', '-journal']) {
      await containedFile(directory, [...parentSegments, '$baseName$suffix']);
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
        id: transactionId,
        targets: const {},
      ).locked(() async {
        await _checkOwner(file);
        await db.writeTransaction((tx) async {
          final version = (await tx.get('PRAGMA user_version')).values.first;
          final owner = (await tx.get('PRAGMA application_id')).values.first;
          if (version == 0 && owner == 0) {
            if ((await tx.getAll(
              "SELECT name FROM sqlite_master WHERE name NOT LIKE 'sqlite_%'",
            )).isNotEmpty) {
              throw FormatException('Unrecognized $label database.');
            }
            await onCreateSchema(tx);
            await tx.execute('PRAGMA application_id = $applicationId');
            await tx.execute('PRAGMA user_version = $schemaVersion');
          } else if (version != schemaVersion || owner != applicationId) {
            throw FormatException('Unsupported $label database.');
          }
        });
        await db.writeLock((tx) async {
          if ((await tx.get('PRAGMA journal_mode = WAL')).values.first !=
              'wal') {
            throw StateError('$label requires WAL mode.');
          }
        });
        if (onAfterWalInit != null) {
          await onAfterWalInit!(db);
        }
        final marker = await _ownerFile();
        if (!await marker.exists()) {
          await writeAtomicText(marker, ownerMarkerContent);
        }
      });
      return db;
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  Future<T> run<T>(Future<T> Function(SqliteDatabase db) action) async {
    if (_closing != null) throw StateError('$label store is closed.');
    _active++;
    try {
      final db = await (_opening ??= _open());
      final file = await _dbFile();
      if (!await file.exists()) {
        throw FormatException('$label database is missing.');
      }
      if (await canonicalPath(file.path) != _canonicalPath) {
        throw StateError('$label directory changed while open.');
      }
      return await action(db);
    } on SqliteException {
      throw FormatException(
        '$label operation failed. Stored data was preserved.',
      );
    } finally {
      if (--_active == 0) _drained?.complete();
    }
  }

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
