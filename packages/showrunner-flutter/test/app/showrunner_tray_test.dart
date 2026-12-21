import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/app/showrunner_tray.dart';
import 'package:showrunner_flutter/design_system/tokens/colors.dart';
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
    'right-click opens themed popup menu with ShowRunner tokens and dispatches selected action',
    () async {
      const trayChannel = MethodChannel('tray_manager');
      const popupChannel = MethodChannel('showrunner/tray_menu');
      final trayCalls = <String>[];
      Map<Object?, Object?>? lastPopupArgs;
      var dismissed = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(trayChannel, (call) async {
            trayCalls.add(call.method);
            return null;
          });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(popupChannel, (call) async {
            if (call.method == 'show') {
              lastPopupArgs = call.arguments as Map<Object?, Object?>;
              return 'open.chat';
            }
            if (call.method == 'dismiss') {
              dismissed++;
              return null;
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(trayChannel, null);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(popupChannel, null);
      });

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

      expect(trayCalls, isNot(contains('popUpContextMenu')));
      expect(lastPopupArgs, isNotNull);
      final theme = lastPopupArgs!['theme'] as Map<Object?, Object?>;
      expect(theme['background'], ShowRunnerColors.surfaceOverlay.toARGB32());
      expect(theme['textHover'], ShowRunnerColors.primary.toARGB32());
      expect(theme['destructive'], ShowRunnerColors.error.toARGB32());
      final items = lastPopupArgs!['items'] as List<Object?>;
      final exitItem = items.whereType<Map<Object?, Object?>>().firstWhere(
        (item) => item['key'] == 'exit',
      );
      expect(exitItem['destructive'], isTrue);
      expect(shown, 1);
      expect(opened, ['workspace.chat']);

      tray.onTrayMenuItemClick(
        MenuItem(key: 'open.logs', label: 'Open Logs Folder'),
      );
      tray.onTrayMenuItemClick(MenuItem(key: 'exit', label: 'Quit ShowRunner'));
      await Future<void>.delayed(Duration.zero);
      expect(logsOpened, 1);
      expect(exited, 1);
      await tray.dispose();
      expect(dismissed, 1);
    },
    skip: !Platform.isWindows,
  );

  test(
    'right-click falls back to tray_manager popup when native tray menu channel is unavailable',
    () async {
      const trayChannel = MethodChannel('tray_manager');
      final trayCalls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(trayChannel, (call) async {
            trayCalls.add(call.method);
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(trayChannel, null),
      );
      final tray = ShowRunnerTrayController(
        onShowRequested: () async {},
        onExitRequested: () async {},
      );
      await tray.initialize();
      tray.onTrayIconRightMouseDown();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(trayCalls, contains('popUpContextMenu'));
      await tray.dispose();
    },
    skip: !Platform.isWindows,
  );
}
