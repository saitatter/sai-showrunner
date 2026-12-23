import 'dart:convert';
import 'dart:io';

import '../domain/chat/command.dart';
import '../schema/json.dart';
import 'automation_repository.dart';
import 'chat_command_repository.dart';
import 'filesystem/atomic_file.dart';
import 'filesystem/safe_path.dart';

const automationBundleSchemaVersion = 1;
const automationBundleKind = 'showrunner-automation-bundle';

final class BundleImportPreview {
  const BundleImportPreview({
    required this.newAutomations,
    required this.conflictingAutomations,
    required this.newCommands,
    required this.conflictingCommands,
  });

  final List<String> newAutomations;
  final List<String> conflictingAutomations;
  final List<String> newCommands;
  final List<String> conflictingCommands;

  bool get hasConflicts =>
      conflictingAutomations.isNotEmpty || conflictingCommands.isNotEmpty;
}

final class BundleImportResult {
  const BundleImportResult({
    required this.importedAutomations,
    required this.skippedAutomations,
    required this.importedCommands,
    required this.skippedCommands,
  });

  final List<String> importedAutomations;
  final List<String> skippedAutomations;
  final List<String> importedCommands;
  final List<String> skippedCommands;
}

/// Exports and imports versioned, shareable bundles of automations and chat
/// commands with conflict preview and path-contained atomic writes.
final class AutomationBundleService {
  const AutomationBundleService();

  Future<JsonMap> exportBundle(
    Directory userDirectory, {
    required List<String> automationFiles,
    List<String> commandIds = const [],
    String? name,
  }) async {
    final automations = <String, String>{};
    for (final fileName in automationFiles) {
      final safeName = _validateSimpleFileName(fileName, 'automation file');
      final file = await containedFile(userDirectory, [
        'automations',
        safeName,
      ]);
      if (!await file.exists()) {
        throw FileSystemException('Automation not found.', file.path);
      }
      automations[safeName] = await file.readAsString();
    }

    final commands = <JsonMap>[];
    if (commandIds.isNotEmpty) {
      final repo = CommandRepository(userDirectory);
      try {
        final existing = await repo.load();
        final wanted = commandIds.toSet();
        for (final command in existing) {
          if (wanted.contains(command.id)) {
            commands.add(command.toJson());
          }
        }
      } finally {
        await repo.close();
      }
    }

    return {
      'schemaVersion': automationBundleSchemaVersion,
      'kind': automationBundleKind,
      'exportedAtUtc': DateTime.now().toUtc().toIso8601String(),
      if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
      'automations': automations,
      'commands': commands,
    };
  }

  Future<JsonMap> readBundle(File file) async {
    if (await file.length() > 32 * 1024 * 1024) {
      throw const FormatException('The automation bundle is too large.');
    }
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Unsupported automation bundle format.');
    }
    return decoded;
  }

  Future<BundleImportPreview> previewImport(
    Directory userDirectory,
    JsonMap bundle,
  ) async {
    final parsed = _parseBundle(bundle);
    final newAutomations = <String>[];
    final conflictingAutomations = <String>[];
    for (final fileName in parsed.automations.keys) {
      final target = await containedFile(userDirectory, [
        'automations',
        fileName,
      ]);
      if (await target.exists()) {
        conflictingAutomations.add(fileName);
      } else {
        newAutomations.add(fileName);
      }
    }

    final newCommands = <String>[];
    final conflictingCommands = <String>[];
    if (parsed.commands.isNotEmpty) {
      final repo = CommandRepository(userDirectory);
      try {
        final existingIds = (await repo.load()).map((c) => c.id).toSet();
        for (final command in parsed.commands) {
          if (existingIds.contains(command.id)) {
            conflictingCommands.add(command.id);
          } else {
            newCommands.add(command.id);
          }
        }
      } finally {
        await repo.close();
      }
    }

    return BundleImportPreview(
      newAutomations: List.unmodifiable(newAutomations),
      conflictingAutomations: List.unmodifiable(conflictingAutomations),
      newCommands: List.unmodifiable(newCommands),
      conflictingCommands: List.unmodifiable(conflictingCommands),
    );
  }

  Future<BundleImportResult> importBundle(
    Directory userDirectory,
    JsonMap bundle, {
    bool overwriteExisting = false,
    Future<void> Function(ChatCommand command)? saveCommand,
  }) async {
    final parsed = _parseBundle(bundle);
    await _requireReadableAutomations(parsed.automations);
    final importedAutomations = <String>[];
    final skippedAutomations = <String>[];
    for (final entry in parsed.automations.entries) {
      final target = await containedFile(userDirectory, [
        'automations',
        entry.key,
      ]);
      if (await target.exists() && !overwriteExisting) {
        skippedAutomations.add(entry.key);
        continue;
      }
      await target.parent.create(recursive: true);
      await writeAtomicText(target, entry.value);
      importedAutomations.add(entry.key);
    }

    final importedCommands = <String>[];
    final skippedCommands = <String>[];
    if (parsed.commands.isNotEmpty) {
      final repo = CommandRepository(userDirectory);
      try {
        final current = await repo.load();
        final byId = {for (final command in current) command.id: command};
        for (final shared in parsed.commands) {
          // Shared graphs can run local actions. The user reviews and enables
          // a command before viewers are able to trigger it.
          final incoming = ChatCommand.fromJson({
            ...shared.toJson(),
            'enabled': false,
          });
          if (byId.containsKey(incoming.id) && !overwriteExisting) {
            skippedCommands.add(incoming.id);
            continue;
          }
          byId[incoming.id] = incoming;
          await saveCommand?.call(incoming);
          importedCommands.add(incoming.id);
        }
        if (importedCommands.isNotEmpty && saveCommand == null) {
          await repo.save(byId.values.toList());
        }
      } finally {
        await repo.close();
      }
    }

    return BundleImportResult(
      importedAutomations: List.unmodifiable(importedAutomations),
      skippedAutomations: List.unmodifiable(skippedAutomations),
      importedCommands: List.unmodifiable(importedCommands),
      skippedCommands: List.unmodifiable(skippedCommands),
    );
  }

  /// Rejects the whole bundle before any project file is written.
  Future<void> _requireReadableAutomations(Map<String, String> files) async {
    if (files.keys.any((name) => !name.endsWith('.yaml'))) {
      throw const FormatException(
        'Automation bundles contain YAML files only.',
      );
    }
    final staging = await Directory.systemTemp.createTemp('showrunner-bundle-');
    try {
      for (final MapEntry(:key, :value) in files.entries) {
        final file = await containedFile(staging, [key]);
        await file.writeAsString(value);
        if (await AutomationRepository(file).load() == null) {
          throw FormatException('Automation "$key" is empty.');
        }
      }
    } finally {
      await staging.delete(recursive: true);
    }
  }

  ({Map<String, String> automations, List<ChatCommand> commands}) _parseBundle(
    JsonMap bundle,
  ) {
    if (bundle['schemaVersion'] != automationBundleSchemaVersion ||
        bundle['kind'] != automationBundleKind) {
      throw const FormatException('Unsupported automation bundle format.');
    }
    final rawAutomations = bundle['automations'];
    if (rawAutomations is! Map) {
      throw const FormatException('Automation bundle is missing automations.');
    }
    final automations = <String, String>{};
    for (final entry in rawAutomations.entries) {
      final name = _validateSimpleFileName('${entry.key}', 'automation file');
      if (entry.value is! String) {
        throw const FormatException('Automation content must be text.');
      }
      automations[name] = entry.value as String;
    }

    final rawCommands = bundle['commands'] ?? const <Object?>[];
    if (rawCommands is! List) {
      throw const FormatException('Automation bundle commands must be a list.');
    }
    final commands = rawCommands
        .map(
          (item) =>
              ChatCommand.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
    return (automations: automations, commands: commands);
  }

  String _validateSimpleFileName(String name, String label) {
    final trimmed = name.trim();
    if (trimmed.isEmpty ||
        trimmed != name ||
        trimmed.contains('/') ||
        trimmed.contains('\\') ||
        trimmed.contains('..')) {
      throw FormatException('Invalid $label name: "$name".');
    }
    return trimmed;
  }

  String encodeBundle(JsonMap bundle) =>
      const JsonEncoder.withIndent('  ').convert(bundle);
}
