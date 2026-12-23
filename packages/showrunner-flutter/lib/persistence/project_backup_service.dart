import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import 'filesystem/atomic_file.dart';
import 'filesystem/safe_path.dart';

const projectBackupSchemaVersion = 1;
const projectBackupKind = 'showrunner-project-backup';

const projectBackupExtension = '.showrunner-backup';

/// Everything else in the user directory is project data. An exclusion list
/// keeps newly added resource types in backups without another registration.
const _excludedRoots = <String>{
  'backups',
  'exports',
  'logs',
  'media',
  'restore',
  'secrets',
  'updates',
};

bool _isProjectPath(List<String> segments) {
  final names = [for (final segment in segments) segment.toLowerCase()];
  if (_excludedRoots.contains(names.first)) return false;
  if (names.any(
    (name) => const {'.locks', '.transactions', 'secrets'}.contains(name),
  )) {
    return false;
  }
  // Window placement and the instance lock belong to this machine.
  if (names.first == 'state' && !names.last.endsWith('.sqlite')) return false;
  return !const [
    '.lock',
    '.tmp',
    '.part',
    '.transaction',
    '.sqlite-owner',
    '.sqlite-wal',
    '.sqlite-shm',
    '.sqlite-journal',
  ].any(names.last.endsWith);
}

final class ProjectBackupEntry {
  const ProjectBackupEntry({
    required this.relativePath,
    required this.sha256Hex,
    required this.bytes,
  });

  factory ProjectBackupEntry.fromJson(Map<String, dynamic> json) =>
      ProjectBackupEntry(
        relativePath: json['path'] as String,
        sha256Hex: json['sha256'] as String,
        bytes: json['bytes'] as int,
      );

  final String relativePath;
  final String sha256Hex;
  final int bytes;

  Map<String, dynamic> toJson() => {
    'path': relativePath,
    'sha256': sha256Hex,
    'bytes': bytes,
  };
}

final class ProjectBackupManifest {
  const ProjectBackupManifest({
    required this.schemaVersion,
    required this.createdAtUtc,
    required this.entries,
  });

  factory ProjectBackupManifest.fromJson(Map<String, dynamic> json) {
    if (json['schemaVersion'] != projectBackupSchemaVersion ||
        json['kind'] != projectBackupKind ||
        json['entries'] is! List) {
      throw const FormatException('Unsupported project backup manifest.');
    }
    return ProjectBackupManifest(
      schemaVersion: json['schemaVersion'] as int,
      createdAtUtc: json['createdAtUtc'] as String,
      entries: (json['entries'] as List)
          .map(
            (e) => ProjectBackupEntry.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(),
    );
  }

  final int schemaVersion;
  final String createdAtUtc;
  final List<ProjectBackupEntry> entries;

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'kind': projectBackupKind,
    'createdAtUtc': createdAtUtc,
    'entries': entries.map((e) => e.toJson()).toList(),
  };
}

final class ProjectRestoreResult {
  const ProjectRestoreResult({
    required this.restoredFiles,
    required this.skippedFiles,
  });

  final List<String> restoredFiles;
  final List<String> skippedFiles;
}

/// Creates and restores checksum-verified gzip-compressed snapshots of
/// ShowRunner project configuration and authoring data. Encrypted OS-bound
/// `secrets/` are excluded by design so backups never leak credentials. Media
/// files and logs are excluded because of their size.
final class ProjectBackupService {
  const ProjectBackupService();

  Future<ProjectBackupManifest> createBackup(
    Directory userDirectory,
    File destinationFile,
  ) async {
    final files = <String, String>{};
    final entries = <ProjectBackupEntry>[];

    final scratch = await Directory.systemTemp.createTemp('showrunner-backup-');
    try {
      await _addDirectory(
        userDirectory,
        userDirectory,
        const [],
        files,
        entries,
        scratch,
      );
    } finally {
      await scratch.delete(recursive: true);
    }

    entries.sort((a, b) => a.relativePath.compareTo(b.relativePath));
    final manifest = ProjectBackupManifest(
      schemaVersion: projectBackupSchemaVersion,
      createdAtUtc: DateTime.now().toUtc().toIso8601String(),
      entries: List.unmodifiable(entries),
    );
    final payload = {...manifest.toJson(), 'files': files};
    final compressed = gzip.encode(utf8.encode(jsonEncode(payload)));
    await destinationFile.parent.create(recursive: true);
    await writeAtomicBytes(destinationFile, compressed);
    return manifest;
  }

  Future<ProjectBackupManifest> inspectBackup(File backupFile) async {
    final (_, manifest) = await _decodeAndVerify(backupFile);
    return manifest;
  }

  /// Verifies an archive and queues it for [applyPendingRestore]. Open SQLite
  /// stores and editors make replacing files unsafe while the app is running.
  Future<ProjectBackupManifest> scheduleRestore(
    File backupFile,
    Directory userDirectory,
  ) async {
    final manifest = await inspectBackup(backupFile);
    final pending = await _pendingRestores(userDirectory);
    await writeAtomicBytes(
      File('${userDirectory.path}/restore/${_stamp()}$projectBackupExtension'),
      await backupFile.readAsBytes(),
    );
    for (final previous in pending) {
      await previous.delete();
    }
    return manifest;
  }

  Future<List<File>> _pendingRestores(Directory userDirectory) async {
    final directory = Directory('${userDirectory.path}/restore');
    if (!await directory.exists()) return const [];
    return [
      await for (final entity in directory.list(followLinks: false))
        if (entity is File && entity.path.endsWith(projectBackupExtension))
          entity,
    ];
  }

  /// Applies a queued restore before any store opens. Replaced files are kept
  /// in `backups/before-restore-*`; a failure puts all of them back. An
  /// interrupted run repeats safely because the queued archive is removed last.
  Future<ProjectRestoreResult?> applyPendingRestore(
    Directory userDirectory,
  ) async {
    final pending = await _pendingRestores(userDirectory);
    if (pending.isEmpty) return null;
    final archive = pending.first;
    final name = archive.uri.pathSegments.last.replaceAll(
      projectBackupExtension,
      '',
    );
    final safety = Directory(
      '${userDirectory.path}/backups/before-restore-$name',
    );
    try {
      final result = await restoreBackup(
        archive,
        userDirectory,
        overwriteExisting: true,
        safetyDirectory: safety,
      );
      await archive.delete();
      return result;
    } catch (_) {
      await archive.rename('${archive.path}.failed');
      rethrow;
    }
  }

  Future<ProjectRestoreResult> restoreBackup(
    File backupFile,
    Directory targetDirectory, {
    bool overwriteExisting = false,
    Directory? safetyDirectory,
  }) async {
    final (filesByPath, manifest) = await _decodeAndVerify(backupFile);
    final restored = <String>[];
    final skipped = <String>[];
    final undo = <Future<void> Function()>[];

    Future<void> setAside(File file, String relativePath) async {
      if (!await file.exists()) return;
      final original = await file.readAsBytes();
      undo.add(() => writeAtomicBytes(file, original));
      if (safetyDirectory != null) {
        final kept = File('${safetyDirectory.path}/$relativePath');
        if (!await kept.exists()) await writeAtomicBytes(kept, original);
      }
    }

    try {
      for (final entry in manifest.entries) {
        final segments = _validatedSegments(entry.relativePath);
        final target = await containedFile(targetDirectory, segments);
        final exists = await target.exists();
        if (exists && !overwriteExisting) {
          skipped.add(entry.relativePath);
          continue;
        }
        // Recovery data describes the replaced file, not the restored one.
        for (final stale in [
          for (final suffix in const ['-wal', '-shm', '-journal'])
            [...segments.take(segments.length - 1), '${segments.last}$suffix'],
          [
            ...segments.take(segments.length - 1),
            '.transactions',
            '${segments.last.replaceFirst(RegExp(r'\.[^.]+$'), '')}.json',
          ],
        ]) {
          final file = await containedFile(targetDirectory, stale);
          await setAside(file, stale.join('/'));
          if (await file.exists()) await file.delete();
        }
        if (exists) {
          await setAside(target, entry.relativePath);
        } else {
          undo.add(() async {
            if (await target.exists()) await target.delete();
          });
        }
        await target.parent.create(recursive: true);
        await writeAtomicBytes(target, filesByPath[entry.relativePath]!);
        restored.add(entry.relativePath);
      }
    } catch (_) {
      for (final revert in undo.reversed) {
        await revert();
      }
      rethrow;
    }

    return ProjectRestoreResult(
      restoredFiles: List.unmodifiable(restored),
      skippedFiles: List.unmodifiable(skipped),
    );
  }

  Future<void> _addDirectory(
    Directory root,
    Directory dir,
    List<String> prefix,
    Map<String, String> files,
    List<ProjectBackupEntry> entries,
    Directory scratch,
  ) async {
    await for (final entity in dir.list(followLinks: false)) {
      final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
      final nextSegments = [...prefix, name];
      if (entity is File) {
        if (!_isProjectPath(nextSegments)) continue;
        await _addFile(root, entity, nextSegments, files, entries, scratch);
      } else if (entity is Directory) {
        if (!_isProjectPath([...nextSegments, 'x.sqlite'])) continue;
        await _addDirectory(
          root,
          entity,
          nextSegments,
          files,
          entries,
          scratch,
        );
      }
    }
  }

  Future<void> _addFile(
    Directory root,
    File file,
    List<String> segments,
    Map<String, String> files,
    List<ProjectBackupEntry> entries,
    Directory scratch,
  ) async {
    var checked = await containedFile(root, segments);
    if (segments.last.toLowerCase().endsWith('.sqlite')) {
      checked = _snapshotDatabase(
        checked,
        File('${scratch.path}/${entries.length}.sqlite'),
      );
    }
    final bytes = await checked.readAsBytes();
    final relPath = segments.join('/');
    final digest = sha256.convert(bytes).toString();
    files[relPath] = base64Encode(bytes);
    entries.add(
      ProjectBackupEntry(
        relativePath: relPath,
        sha256Hex: digest,
        bytes: bytes.length,
      ),
    );
  }

  Future<(Map<String, List<int>>, ProjectBackupManifest)> _decodeAndVerify(
    File backupFile,
  ) async {
    if (!await backupFile.exists()) {
      throw FileSystemException('Backup archive not found.', backupFile.path);
    }
    final raw = jsonDecode(
      utf8.decode(gzip.decode(await backupFile.readAsBytes())),
    );
    if (raw is! Map) {
      throw const FormatException('Invalid backup archive.');
    }
    final data = Map<String, dynamic>.from(raw);
    final manifest = ProjectBackupManifest.fromJson(data);
    final rawFiles = data['files'];
    if (rawFiles is! Map) {
      throw const FormatException('Backup archive is missing files.');
    }

    final filesByPath = <String, List<int>>{};
    for (final entry in manifest.entries) {
      final segments = _validatedSegments(entry.relativePath);
      if (!_isProjectPath(segments)) {
        throw const FormatException(
          'Backup archive must not contain secrets or machine state.',
        );
      }
      final encoded = rawFiles[entry.relativePath];
      if (encoded is! String) {
        throw FormatException(
          'Backup archive is missing entry: ${entry.relativePath}.',
        );
      }
      final bytes = base64Decode(encoded);
      final actualHash = sha256.convert(bytes).toString();
      if (actualHash != entry.sha256Hex || bytes.length != entry.bytes) {
        throw FormatException(
          'Checksum mismatch for backup entry: ${entry.relativePath}.',
        );
      }
      filesByPath[entry.relativePath] = bytes;
    }
    return (filesByPath, manifest);
  }

  List<String> _validatedSegments(String relativePath) {
    final segments = relativePath.split('/');
    if (segments.isEmpty ||
        segments.any(
          (s) =>
              s.isEmpty ||
              s == '.' ||
              s == '..' ||
              s.contains(RegExp(r'[\\:]')),
        )) {
      throw FormatException('Unsafe backup entry path: "$relativePath".');
    }
    return segments;
  }
}

String _stamp() =>
    DateTime.now().toUtc().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');

/// Copying a live WAL database would lose transactions that are not
/// checkpointed. VACUUM INTO writes a consistent, standalone copy.
File _snapshotDatabase(File source, File destination) {
  final database = sqlite3.open(source.path);
  try {
    database
      ..execute('PRAGMA busy_timeout = 15000')
      ..execute('VACUUM INTO ?', [destination.path]);
  } finally {
    database.close();
  }
  return destination;
}
