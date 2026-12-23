import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/persistence/automation_repository.dart';
import 'package:showrunner_flutter/persistence/plugin_data_store.dart';
import 'package:showrunner_flutter/schema/identifiers.dart';
import '../support/graph_fixtures.dart';
import 'package:showrunner_flutter/domain/chat/command.dart';
import 'package:showrunner_flutter/persistence/automation_bundle_service.dart';
import 'package:showrunner_flutter/persistence/chat_command_repository.dart';
import 'package:showrunner_flutter/persistence/project_backup_service.dart';

void main() {
  test(
    'a restore covers every store and is applied on the next start',
    () async {
      final root = await Directory.systemTemp.createTemp('backup-restore-');
      addTearDown(() => root.delete(recursive: true));
      final user = Directory('${root.path}/user');
      Future<File> write(String path, String text) async {
        final file = File('${user.path}/$path');
        await file.parent.create(recursive: true);
        return file.writeAsString(text);
      }

      await write('obs/connections/main.yaml', 'host: one');
      await write('twitch/groups/.state/vip.json', '{}');
      await write('state/window.json', '{}');
      await write('Secrets/token.yaml', 'secret');
      await write('media/clip.mp4', 'large');
      final store = SqlitePluginDataStore(user);
      final notes = store.forPlugin(const PluginId('notes'));
      await notes.set('count', 1);

      // The database stays open: its newest value may exist only in the WAL.
      const service = ProjectBackupService();
      final archive = File('${user.path}/backups/a$projectBackupExtension');
      final manifest = await service.createBackup(user, archive);
      expect(manifest.entries.map((entry) => entry.relativePath), [
        'obs/connections/main.yaml',
        'state/plugin-data.sqlite',
        'twitch/groups/.state/vip.json',
      ]);

      await notes.set('count', 2);
      await write('obs/connections/main.yaml', 'host: two');
      await service.scheduleRestore(archive, user);
      expect(
        await File('${user.path}/obs/connections/main.yaml').readAsString(),
        'host: two',
      );
      await store.close();
      final result = await service.applyPendingRestore(user);
      expect(result!.restoredFiles, hasLength(3));
      expect(await service.applyPendingRestore(user), isNull);
      expect(
        await File('${user.path}/obs/connections/main.yaml').readAsString(),
        'host: one',
      );
      final reopened = SqlitePluginDataStore(user);
      expect(await reopened.forPlugin(const PluginId('notes')).get('count'), 1);
      await reopened.close();
      final kept = Directory(
        '${user.path}/backups',
      ).listSync().whereType<Directory>();
      expect(
        File(
          '${kept.single.path}/obs/connections/main.yaml',
        ).readAsStringSync(),
        'host: two',
      );
    },
  );

  test('a failed restore puts every replaced file back', () async {
    final root = await Directory.systemTemp.createTemp('backup-failure-');
    addTearDown(() => root.delete(recursive: true));
    final source = Directory('${root.path}/source');
    final target = Directory('${root.path}/target');
    for (final (directory, text) in [(source, 'new'), (target, 'old')]) {
      await Directory('${directory.path}/automations').create(recursive: true);
      await File('${directory.path}/automations/a.yaml').writeAsString(text);
    }
    await File('${source.path}/automations/b.yaml').writeAsString('new');
    // A directory in the way makes the second write fail.
    await Directory(
      '${target.path}/automations/b.yaml/x',
    ).create(recursive: true);
    const service = ProjectBackupService();
    final archive = File('${root.path}/a$projectBackupExtension');
    await service.createBackup(source, archive);
    await service.scheduleRestore(archive, target);
    await expectLater(
      service.applyPendingRestore(target),
      throwsA(isA<FileSystemException>()),
    );
    expect(
      await File('${target.path}/automations/a.yaml').readAsString(),
      'old',
    );
    expect(await service.applyPendingRestore(target), isNull);
  });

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
      await AutomationRepository(
        File('${source.path}/automations/welcome.yaml'),
      ).save(
        automationFixture(
          nodes: [
            GraphNode(
              id: 'start',
              type: actionNodeType('time', 'delay'),
              data: const {'config': <String, dynamic>{}},
            ),
          ],
          entryNodeId: 'start',
        ),
      );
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
      await expectLater(
        service.importBundle(target, {
          ...bundle,
          'automations': {'welcome.yaml': 'not: an automation'},
        }),
        throwsA(anything),
      );
      expect(Directory('${target.path}/automations').existsSync(), isFalse);

      final firstImport = await service.importBundle(target, bundle);
      expect(firstImport.importedAutomations, ['welcome.yaml']);
      expect(firstImport.importedCommands, ['cmd-hi']);
      final imported = CommandRepository(target);
      expect((await imported.load()).single.enabled, isFalse);
      await imported.close();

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
