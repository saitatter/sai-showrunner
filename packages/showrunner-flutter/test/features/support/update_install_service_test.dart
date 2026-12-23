import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/services/update_install_service.dart';

void main() {
  group('helper script', skip: !Platform.isWindows, () {
    late Directory root, install, data;
    late File executable, archive;
    setUp(() async {
      root = await Directory.systemTemp.createTemp('showrunner-update-run-');
      // CI runners may expose the temp folder through a short 8.3 path.
      root = Directory(await root.resolveSymbolicLinks());
      install = Directory('${root.path}\\install')..createSync();
      data = Directory('${install.path}\\user')..createSync();
      File('${data.path}\\project.txt').writeAsStringSync('mine');
      File('${install.path}\\unins000.exe').writeAsStringSync('uninstaller');
      File('${install.path}\\old.dll').writeAsStringSync('old');
      // A harmless console program stands in for the relaunched application.
      final program = File(r'C:\Windows\System32\whoami.exe');
      executable = await program.copy('${install.path}\\showrunner_test.exe');
      final bundle = Directory('${root.path}\\bundle')..createSync();
      await program.copy('${bundle.path}\\showrunner_test.exe');
      File('${bundle.path}\\new.dll').writeAsStringSync('new');
      archive = File('${root.path}\\update.zip');
      final zipped = await Process.run('powershell.exe', [
        '-NoProfile',
        '-Command',
        "Compress-Archive -Path '${bundle.path}\\*' "
            "-DestinationPath '${archive.path}'",
      ]);
      expect(zipped.exitCode, 0, reason: '${zipped.stderr}');
    });
    tearDown(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await root.delete(recursive: true);
    });

    Future<int> run({bool cancel = false, bool rollback = false}) async {
      late File script;
      late List<String> arguments;
      final service = UpdateInstallService(
        launcher: (file, values) async {
          script = file;
          arguments = values;
        },
      );
      final app = await Process.start(
        cancel ? 'ping.exe' : 'cmd.exe',
        cancel ? ['-n', '60', '127.0.0.1'] : ['/c', 'exit'],
      );
      unawaited(app.stdout.drain<void>());
      if (!cancel) await app.exitCode;
      final backup = Directory('${data.path}\\updates\\rollback');
      final pending = rollback
          ? await service.rollback(
              executable: executable,
              installDirectory: install,
              rollbackDirectory: backup,
              dataDirectory: data,
              processId: app.pid,
            )
          : await service.install(
              archive,
              executable: executable,
              installDirectory: install,
              rollbackDirectory: backup,
              dataDirectory: data,
              processId: app.pid,
            );
      expect(arguments, containsAllInOrder(['-PreserveName', 'user']));
      expect(arguments, contains('--portable'));
      final helper = await Process.start('powershell.exe', [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        script.path,
        ...arguments,
      ]);
      unawaited(helper.stdout.drain<void>());
      unawaited(helper.stderr.drain<void>());
      if (cancel) {
        // Let the helper load and reach its wait before cancelling it.
        await Future<void>.delayed(const Duration(seconds: 3));
        await pending.cancel();
        app.kill();
      }
      return helper.exitCode;
    }

    void expectUserFiles() {
      expect(File('${data.path}\\project.txt').readAsStringSync(), 'mine');
      expect(File('${install.path}\\unins000.exe').existsSync(), isTrue);
    }

    test('updates and rolls back around portable data', () async {
      expect(await run(), 0);
      expectUserFiles();
      expect(File('${install.path}\\new.dll').existsSync(), isTrue);
      expect(File('${install.path}\\old.dll').existsSync(), isFalse);
      final backup = '${data.path}\\updates\\rollback';
      expect(File('$backup\\old.dll').existsSync(), isTrue);
      expect(Directory('$backup\\user').existsSync(), isFalse);

      expect(await run(rollback: true), 0);
      expectUserFiles();
      expect(File('${install.path}\\old.dll').existsSync(), isTrue);
      expect(File('${install.path}\\new.dll').existsSync(), isFalse);
    });

    test('a cancelled restart changes nothing', () async {
      expect(await run(cancel: true), 0);
      expectUserFiles();
      expect(File('${install.path}\\old.dll').existsSync(), isTrue);
      expect(File('${install.path}\\new.dll').existsSync(), isFalse);
    });

    test('a broken archive keeps the version and explains why', () async {
      archive.writeAsStringSync('not a zip');
      expect(await run(), 1);
      expectUserFiles();
      expect(File('${install.path}\\old.dll').existsSync(), isTrue);
      expect(
        File('${data.path}\\updates\\rollback-error.txt').existsSync(),
        isTrue,
      );
    });
  });

  test('stages a Windows update script with validated paths', () async {
    final directory = await Directory.systemTemp.createTemp(
      'showrunner-update-install-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final installDirectory = Directory('${directory.path}/install')
      ..createSync();
    final rollbackDirectory = Directory('${directory.path}/rollback');
    final artifact = File('${directory.path}/update.zip')
      ..writeAsStringSync('zip');
    final executable = File('${installDirectory.path}/showrunner_flutter.exe')
      ..writeAsStringSync('exe');
    final captured = <Object>[];
    final service = UpdateInstallService(
      isWindows: () => true,
      launcher: (script, arguments) async {
        captured.add(script);
        captured.add(arguments);
        final scriptText = await script.readAsString();
        expect(scriptText, contains('ExtractToDirectory'));
        expect(scriptText, contains(r'$RollbackDirectory'));
        expect(
          scriptText,
          contains('Updated ShowRunner executable was not installed.'),
        );
        expect(scriptText, contains(r'sourceVersion = $BackupVersion'));
        expect(scriptText, contains(r'if ($Mode -eq "Install")'));
        expect(
          scriptText,
          contains(r'Copy-DirectoryContents $sourceRoot $InstallDirectory'),
        );
      },
    );

    await service.install(
      artifact,
      executable: executable,
      installDirectory: installDirectory,
      rollbackDirectory: rollbackDirectory,
      backupVersion: '1.0.0',
      processId: 1234,
    );

    expect(captured, hasLength(2));
    expect(captured[1], contains('-ProcessId'));
    expect(captured[1], contains('1234'));
    expect(captured[1], contains('-RollbackDirectory'));
    expect(captured[1], contains(rollbackDirectory.absolute.path));
  });

  test('stages an explicit rollback using the persistent backup', () async {
    final directory = await Directory.systemTemp.createTemp(
      'showrunner-update-rollback-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final rollbackDirectory = Directory('${directory.path}/rollback')
      ..createSync();
    File('${rollbackDirectory.path}/manifest.json').writeAsStringSync('{}');
    final installDirectory = Directory('${directory.path}/install')
      ..createSync();
    final executable = File('${installDirectory.path}/showrunner_flutter.exe')
      ..writeAsStringSync('exe');
    final captured = <List<String>>[];
    final service = UpdateInstallService(
      isWindows: () => true,
      launcher: (script, arguments) async {
        captured.add(arguments);
        expect(await script.readAsString(), contains('Rollback'));
      },
    );

    await service.rollback(
      executable: executable,
      installDirectory: installDirectory,
      rollbackDirectory: rollbackDirectory,
      processId: 1234,
    );

    expect(captured, hasLength(1));
    expect(captured.single, contains('Rollback'));
    expect(captured.single, contains('1234'));
  });

  test('rejects a rollback directory inside the install directory', () async {
    final directory = await Directory.systemTemp.createTemp(
      'showrunner-update-invalid-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final executable = File('${directory.path}/showrunner_flutter.exe')
      ..writeAsStringSync('exe');
    final artifact = File('${directory.path}/update.zip')
      ..writeAsStringSync('zip');
    final service = UpdateInstallService(
      isWindows: () => true,
      launcher: (_, _) async => fail('The launcher must not be called.'),
    );

    await expectLater(
      service.install(
        artifact,
        executable: executable,
        installDirectory: directory,
        rollbackDirectory: Directory('${directory.path}/rollback'),
      ),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('rejects a missing or non-ZIP artifact before launching', () async {
    final directory = await Directory.systemTemp.createTemp(
      'showrunner-update-install-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final executable = File('${directory.path}/showrunner_flutter.exe')
      ..writeAsStringSync('exe');
    var launched = false;
    final service = UpdateInstallService(
      isWindows: () => true,
      launcher: (_, _) async => launched = true,
    );

    await expectLater(
      service.install(
        File('${directory.path}/update.txt'),
        executable: executable,
        installDirectory: directory,
        rollbackDirectory: Directory('${directory.path}/rollback'),
      ),
      throwsA(isA<FormatException>()),
    );
    expect(launched, isFalse);
  });
}
