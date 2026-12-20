import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'filesystem/atomic_file.dart';
import 'filesystem/safe_path.dart';

const projectBackupSchemaVersion = 1;
const projectBackupKind = 'showrunner-project-backup';

const _includedRoots = <String>[
  'automations',
  'profiles',
  'queues',
  'settings',
  'variables',
  'overlays',
  'dashboards',
  'stream-plans',
  'chat-commands.json',
];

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
/// `secrets/` are excluded by design so backups never leak credentials.
final class ProjectBackupService {
  const ProjectBackupService();

  Future<ProjectBackupManifest> createBackup(
    Directory userDirectory,
    File destinationFile,
  ) async {
    final files = <String, String>{};
    final entries = <ProjectBackupEntry>[];

    for (final rootName in _includedRoots) {
      final candidate = File('${userDirectory.path}/$rootName');
      final candidateDir = Directory('${userDirectory.path}/$rootName');
      if (await candidate.exists()) {
        await _addFile(userDirectory, candidate, [rootName], files, entries);
      } else if (await candidateDir.exists()) {
        await _addDirectory(
          userDirectory,
          candidateDir,
          [rootName],
          files,
          entries,
        );
      }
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

  Future<ProjectRestoreResult> restoreBackup(
    File backupFile,
    Directory targetDirectory, {
    bool overwriteExisting = false,
  }) async {
    final (filesByPath, manifest) = await _decodeAndVerify(backupFile);
    final restored = <String>[];
    final skipped = <String>[];

    for (final entry in manifest.entries) {
      final segments = _validatedSegments(entry.relativePath);
      final target = await containedFile(targetDirectory, segments);
      if (await target.exists() && !overwriteExisting) {
        skipped.add(entry.relativePath);
        continue;
      }
      await target.parent.create(recursive: true);
      await writeAtomicBytes(target, filesByPath[entry.relativePath]!);
      restored.add(entry.relativePath);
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
  ) async {
    await for (final entity in dir.list(followLinks: false)) {
      final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (name == 'secrets' ||
          name.endsWith('.lock') ||
          name.endsWith('.tmp')) {
        continue;
      }
      final nextSegments = [...prefix, name];
      if (entity is File) {
        await _addFile(root, entity, nextSegments, files, entries);
      } else if (entity is Directory) {
        await _addDirectory(root, entity, nextSegments, files, entries);
      }
    }
  }

  Future<void> _addFile(
    Directory root,
    File file,
    List<String> segments,
    Map<String, String> files,
    List<ProjectBackupEntry> entries,
  ) async {
    final checked = await containedFile(root, segments);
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
      if (segments.first == 'secrets') {
        throw const FormatException('Backup archive must not contain secrets.');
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
          (s) => s.isEmpty || s == '.' || s == '..' || s.contains('\\'),
        )) {
      throw FormatException('Unsafe backup entry path: "$relativePath".');
    }
    return segments;
  }
}
