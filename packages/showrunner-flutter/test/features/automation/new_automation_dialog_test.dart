import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/features/automation/new_automation_dialog.dart';

void main() {
  NewAutomationSelection? selection;

  Future<void> open(WidgetTester tester) async {
    selection = null;
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                selection = await showDialog<NewAutomationSelection>(
                  context: context,
                  builder: (_) => NewAutomationDialog(
                    starterOnly: false,
                    pluginName: (id) => 'Plugin $id',
                  ),
                ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder key(String value) => find.byKey(ValueKey(value));

  testWidgets('filters templates by plugin and names the automation', (
    tester,
  ) async {
    await open(tester);
    expect(key('automation-starter:blank'), findsOneWidget);
    await tester.tap(key('automation-category:twitch'));
    await tester.pumpAndSettle();
    expect(find.text('Plugin twitch'), findsNWidgets(2));
    expect(find.text('OBS Scene Change'), findsNothing);
    await tester.tap(key('automation-starter:twitch-bits-paid-alert'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(selection?.starter?.id, 'twitch-bits-paid-alert');
    expect(selection?.name, 'Twitch Bits Alert');
  });

  testWidgets('keeps a name typed before choosing a template', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'Mine');
    await tester.tap(key('automation-category:twitch'));
    await tester.pumpAndSettle();
    await tester.tap(key('automation-starter:twitch-bits-paid-alert'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(selection?.name, 'Mine');
  });
}
