import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'services/structured_logger.dart';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'app/foundations.dart';
import 'app/data_directory.dart';
import 'app/single_instance_lock.dart';
import 'app/window_configuration.dart';
import 'persistence/project_backup_service.dart';
import 'services/data_service.dart';
import 'services/update_check_service.dart';

import 'app/page.dart';
export 'app/page.dart' show AppPage;

Future<void> main(List<String> args) async {
  final smokeMode = args.any((arg) => arg.startsWith('--showrunner-smoke='));
  void progress(String stage) {
    if (smokeMode) stdout.writeln('Flutter smoke bootstrap: $stage');
  }

  WidgetsFlutterBinding.ensureInitialized();
  progress('binding ready');
  MediaKit.ensureInitialized();
  progress('media ready');
  final portable = args.contains('--portable');
  final userDirectory = appUserDirectory(portable: portable);
  await StructuredLogger.instance.initialize(
    Directory('${userDirectory.path}/logs'),
  );
  FlutterError.onError = (details) {
    StructuredLogger.instance.error(
      'flutter',
      'Flutter framework error',
      error: details.exception,
      stackTrace: details.stack,
    );
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stackTrace) {
    StructuredLogger.instance.error(
      'application',
      'Unhandled asynchronous error',
      error: error,
      stackTrace: stackTrace,
    );
    return true;
  };
  final instanceLock = await SingleInstanceLock.acquire(userDirectory);
  if (instanceLock == null) {
    stderr.writeln(
      'ShowRunner is already running for this user directory: '
      '${userDirectory.path}',
    );
    return;
  }
  try {
    // Stores must not be open while a queued restore replaces their files.
    final restored = await const ProjectBackupService().applyPendingRestore(
      userDirectory,
    );
    if (restored != null) {
      StructuredLogger.instance.info(
        'backup',
        'Project backup restored',
        details: {'files': restored.restoredFiles.length},
      );
    }
  } catch (error, stackTrace) {
    StructuredLogger.instance.error(
      'backup',
      'Project backup could not be restored; previous files were kept',
      error: error,
      stackTrace: stackTrace,
    );
  }
  progress('instance lock ready; configuring window');
  try {
    await configureAppWindow(
      stateFile: File('${userDirectory.path}/state/window.json'),
    );
  } on Object {
    await instanceLock.release();
    rethrow;
  }
  progress('window ready; launching application');
  final smokeArgument = args.cast<String?>().firstWhere(
    (argument) => argument?.startsWith('--showrunner-smoke=') == true,
    orElse: () => null,
  );
  runApp(
    ShowRunnerApp(
      smokeScenario: smokeArgument?.split('=').last,
      portable: portable,
      userDirectory: userDirectory,
      instanceLock: instanceLock,
    ),
  );
}

class ShowRunnerApp extends StatelessWidget {
  const ShowRunnerApp({
    super.key,
    this.smokeScenario,
    this.portable = false,
    this.userDirectory,
    this.instanceLock,
  });

  final String? smokeScenario;
  final bool portable;
  final Directory? userDirectory;
  final SingleInstanceLock? instanceLock;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ShowRunner',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      builder: appFrame,
      home: AppPage(
        dataService: DataService(
          userDirectory ?? appUserDirectory(portable: portable),
        ),
        updateService: UpdateCheckService(currentVersion: appVersion),
        smokeScenario: smokeScenario,
        instanceLock: instanceLock,
      ),
    );
  }
}
