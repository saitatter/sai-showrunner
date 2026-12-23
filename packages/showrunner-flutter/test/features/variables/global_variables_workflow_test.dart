import 'package:showrunner_flutter/persistence/viewer_data_repository.dart';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/features/variables/workspace.dart';
import 'package:showrunner_flutter/persistence/resource_repository.dart';
import 'package:showrunner_flutter/plugins/variables/runtime.dart';
import 'package:showrunner_flutter/schema/resource.dart';
import 'package:showrunner_flutter/services/showrunner_data_service.dart';

void main() {
  testWidgets('session variable reset, edit, search, restart and deletion', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final root = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('showrunner-variable-ui-'),
    ))!;
    addTearDown(() => tester.runAsync(() => root.delete(recursive: true)));
    final repository = ResourceRepository(Directory('${root.path}/variables'));
    await tester.runAsync(
      () => repository.save(
        const ResourceData(
          id: 'counter',
          config: {
            'name': 'Session counter',
            'type': 'number',
            'defaultValue': 10,
            'persistent': false,
          },
        ),
      ),
    );
    final runtime = DartVariableRuntime(directory: repository.directory);
    addTearDown(runtime.dispose);
    await tester.runAsync(() async {
      await runtime.load();
      await runtime.setValue('counter', 25);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VariablesWorkspace(
            viewerDataRepository: InMemoryViewerDataRepository(),
            dataService: ShowRunnerDataService(root),
            variableRuntime: runtime,
          ),
        ),
      ),
    );
    await _until(tester, find.text('Session counter'));
    var viewerBuilds = 0;
    final previousRebuild = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (element, once) {
      previousRebuild?.call(element, once);
      if (element.widget is ViewerDataWorkspacePanel) viewerBuilds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = previousRebuild);
    await tester.runAsync(() => runtime.setValue('counter', 26));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(viewerBuilds, 0);
    final liveValue = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Current value',
    );
    expect(tester.widget<TextField>(liveValue).controller!.text, '26');
    await tester.runAsync(() => tester.tap(find.byTooltip('Reset to default')));
    await _settleIo(tester, () => runtime.valueOf('counter') == 10);
    expect(runtime.valueOf('counter'), 10);
    // Saving continues in the zone of the tap that opened the dialog. In fake
    // time each of its many file operations would wait for another pump.
    await tester.runAsync(() => tester.tap(find.byTooltip('Edit variable')));
    await _settleIo(tester, () => true);
    final current = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Current value',
      ),
    );
    await tester.enterText(current, '60');
    await tester.runAsync(
      () => tester.tap(find.widgetWithText(FilledButton, 'Save')),
    );
    await _settleIo(tester, () => runtime.valueOf('counter') == 60);
    expect(runtime.valueOf('counter'), 60);
    final search = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == 'Search variables',
    );
    await tester.enterText(search, 'does not exist');
    await _settleIo(tester, () => true);
    expect(find.text('No variables found'), findsOneWidget);
    await tester.enterText(search, 'Session');
    await _settleIo(tester, () => true);
    expect(find.text('Session counter'), findsOneWidget);
    final restarted = DartVariableRuntime(directory: repository.directory);
    addTearDown(restarted.dispose);
    await tester.runAsync(restarted.load);
    expect(restarted.valueOf('counter'), 10);
    await tester.runAsync(() => tester.tap(find.byTooltip('Delete variable')));
    await _settleIo(tester, () => true);
    await tester.runAsync(
      () => tester.tap(find.widgetWithText(FilledButton, 'Delete')),
    );
    await _settleIo(tester, () => runtime.definitionOf('counter') == null);
    expect(runtime.definitionOf('counter'), isNull);
    expect(await tester.runAsync(repository.list), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(runtime.close);
    await tester.runAsync(repository.list);
    await _settleIo(tester, () => true);
  });
}

Future<void> _until(WidgetTester tester, Finder target) async {
  for (var i = 0; i < 200; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    if (target.evaluate().isNotEmpty && !tester.binding.hasScheduledFrame) {
      return;
    }
  }
  throw TestFailure('Missing $target');
}

Future<void> _settleIo(WidgetTester tester, bool Function() completed) async {
  for (var i = 0; i < 200; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    if (completed() && !tester.binding.hasScheduledFrame) return;
  }
  throw TestFailure('Variable operation did not complete.');
}
