import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/features/settings/backup_panel.dart';
import 'package:showrunner_flutter/services/showrunner_data_service.dart';

void main() {
  testWidgets('creates a backup and queues its restore', (tester) async {
    late Directory user;
    await tester.runAsync(() async {
      user = await Directory.systemTemp.createTemp('backup-panel-');
      await Directory('${user.path}/variables').create();
      await File('${user.path}/variables/a.yaml').writeAsString('a');
    });
    addTearDown(() => user.deleteSync(recursive: true));
    var restarts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BackupPanel(
              dataService: ShowRunnerDataService(user),
              onRestartRequested: () async {
                restarts++;
                return false;
              },
            ),
          ),
        ),
      ),
    );
    Future<void> until(Finder finder) async {
      for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(finder, findsWidgets);
    }

    final create = find.widgetWithText(FilledButton, 'Create backup');
    await until(
      find.byWidgetPredicate((w) => w is FilledButton && w.onPressed != null),
    );
    await tester.tap(create);
    await until(find.textContaining('Saved 1 files'));
    await tester.tap(find.widgetWithText(TextButton, 'Restore'));
    await until(find.text('Restore this backup?'));
    expect(restarts, 0);
    await tester.tap(find.text('Restore and close'));
    await until(find.textContaining('will be restored the next time'));
    expect(restarts, 1);
    expect(Directory('${user.path}/restore').listSync(), hasLength(1));
  });
}
