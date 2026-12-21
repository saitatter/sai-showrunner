import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/app/showrunner_tray.dart';
import 'package:tray_manager/tray_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'dispose waits for tray initialization and destroys the owned icon once',
    () async {
      const channel = MethodChannel('tray_manager');
      final entered = Completer<void>(), release = Completer<void>();
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call.method);
            if (call.method == 'setIcon') {
              entered.complete();
              await release.future;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      final tray = ShowRunnerTrayController(
        onShowRequested: () async {},
        onExitRequested: () async {},
      );
      final starting = tray.initialize();
      await entered.future;
      final stopping = tray.dispose();
      expect(calls, ['setIcon']);
      release.complete();
      await Future.wait([starting, stopping, tray.dispose()]);
      expect(calls.last, 'destroy');
      expect(calls.where((call) => call == 'destroy'), hasLength(1));
      await expectLater(tray.initialize(), throwsStateError);
    },
    skip: !Platform.isWindows,
  );

  test(
    'right-click opens the tray context menu and dispatches workspace and quit actions',
    () async {
      const channel = MethodChannel('tray_manager');
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call.method);
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      var shown = 0;
      var exited = 0;
      var logsOpened = 0;
      final opened = <String>[];
      final tray = ShowRunnerTrayController(
        onShowRequested: () async => shown++,
        onExitRequested: () async => exited++,
        onOpenWorkspace: (workspace) => opened.add(workspace.value),
        onOpenLogsFolder: () => logsOpened++,
      );
      await tray.initialize();
      tray.onTrayIconRightMouseDown();
      await Future<void>.delayed(Duration.zero);
      expect(calls, contains('popUpContextMenu'));

      tray.onTrayMenuItemClick(MenuItem(key: 'open.chat', label: 'Open Chat'));
      tray.onTrayMenuItemClick(
        MenuItem(key: 'open.logs', label: 'Open Logs Folder'),
      );
      tray.onTrayMenuItemClick(MenuItem(key: 'exit', label: 'Quit ShowRunner'));
      await Future<void>.delayed(Duration.zero);
      expect(shown, 1);
      expect(opened, ['workspace.chat']);
      expect(logsOpened, 1);
      expect(exited, 1);
      await tray.dispose();
    },
    skip: !Platform.isWindows,
  );
}
