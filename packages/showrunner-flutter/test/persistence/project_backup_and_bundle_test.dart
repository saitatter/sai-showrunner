import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/domain/chat/chat_command.dart';
import 'package:showrunner_flutter/persistence/automation_bundle_service.dart';
import 'package:showrunner_flutter/persistence/chat_command_repository.dart';
import 'package:showrunner_flutter/persistence/project_backup_service.dart';

void main() {
  test(
    'AutomationBundleService exports, previews conflicts and imports safely',
    () async {
      final source = await Directory.systemTemp.createTemp('bundle-src-');
      final target = await Directory.systemTemp.createTemp('bundle-dst-');
      addTearDown(() async {
        await source.delete(recursive: true);
        await target.delete(recursive: true);
      });

      await Directory('${source.path}/automations').create(recursive: true);
      await File(
        '${source.path}/automations/welcome.yaml',
      ).writeAsString('name: Welcome\n');
      final srcCommands = CommandRepository(source);
      await srcCommands.save([
        ChatCommand(
          id: 'cmd-hi',
          name: 'Hi',
          pattern: '!hi',
          automationFile: 'welcome.yaml',
        ),
      ]);
      await srcCommands.close();

      const service = AutomationBundleService();
      final bundle = await service.exportBundle(
        source,
        automationFiles: const ['welcome.yaml'],
        commandIds: const ['cmd-hi'],
        name: 'Starter Pack',
      );

      final firstPreview = await service.previewImport(target, bundle);
      expect(firstPreview.newAutomations, ['welcome.yaml']);
      expect(firstPreview.newCommands, ['cmd-hi']);
      expect(firstPreview.hasConflicts, isFalse);

      final firstImport = await service.importBundle(target, bundle);
      expect(firstImport.importedAutomations, ['welcome.yaml']);
      expect(firstImport.importedCommands, ['cmd-hi']);

      // Second import detects conflicts and skips by default.
      final secondPreview = await service.previewImport(target, bundle);
      expect(secondPreview.conflictingAutomations, ['welcome.yaml']);
      expect(secondPreview.conflictingCommands, ['cmd-hi']);
      expect(secondPreview.hasConflicts, isTrue);

      final skipped = await service.importBundle(target, bundle);
      expect(skipped.skippedAutomations, ['welcome.yaml']);
      expect(skipped.skippedCommands, ['cmd-hi']);
    },
  );

  test(
    'ProjectBackupService creates checksum-verified backup excluding secrets and restores',
    () async {
      final source = await Directory.systemTemp.createTemp('backup-src-');
      final target = await Directory.systemTemp.createTemp('backup-dst-');
      final zipDir = await Directory.systemTemp.createTemp('backup-zip-');
      addTearDown(() async {
        await source.delete(recursive: true);
        await target.delete(recursive: true);
        await zipDir.delete(recursive: true);
      });

      await Directory('${source.path}/automations').create(recursive: true);
      await Directory('${source.path}/settings').create(recursive: true);
      await Directory('${source.path}/secrets').create(recursive: true);
      await File(
        '${source.path}/automations/main.yaml',
      ).writeAsString('name: Main\n');
      await File(
        '${source.path}/settings/chat.yaml',
      ).writeAsString('version: 1\n');
      await File(
        '${source.path}/secrets/twitch.yaml',
      ).writeAsString('secret: DO-NOT-EXPORT\n');

      final zipFile = File('${zipDir.path}/project-backup.zip');
      const backup = ProjectBackupService();
      final manifest = await backup.createBackup(source, zipFile);
      expect(manifest.entries.map((e) => e.relativePath).toList(), [
        'automations/main.yaml',
        'settings/chat.yaml',
      ]);

      final inspected = await backup.inspectBackup(zipFile);
      expect(inspected.entries, hasLength(2));

      final restored = await backup.restoreBackup(zipFile, target);
      expect(restored.restoredFiles, [
        'automations/main.yaml',
        'settings/chat.yaml',
      ]);
      expect(
        await File('${target.path}/automations/main.yaml').readAsString(),
        'name: Main\n',
      );
      expect(
        await File('${target.path}/secrets/twitch.yaml').exists(),
        isFalse,
      );
    },
  );
}
