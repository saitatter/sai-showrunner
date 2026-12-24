import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import 'package:showrunner_flutter/graph/controller/automation_editor_controller.dart';
import 'package:showrunner_flutter/graph/domain/automation_document.dart';
import 'package:showrunner_flutter/graph/editor/graph_node_menu.dart';
import 'package:showrunner_flutter/graph/ui/automation_graph_adapter.dart';
import 'package:showrunner_flutter/plugins/registry/default_plugin_registrar.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';

void main() {
  late DartPluginRegistry registry;
  late AutomationEditorController editor;
  GraphNode? picked;
  var closed = false;
  setUp(() {
    picked = null;
    closed = false;
    registry = buildDefaultPluginRegistry();
    editor = AutomationEditorController(
      document: AutomationDocument.empty(id: 'd'),
      registry: registry,
    );
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() async {
      editor.dispose();
      await tester.runAsync(registry.close);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              picked = await showGraphNodeMenu(
                context,
                adapter: AutomationGraphAdapter(editor),
              );
              closed = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder key(String value) => find.byKey(ValueKey(value));
  final search = key('graph-node-search');

  testWidgets('built-in nodes and plugins are listed apart', (tester) async {
    await open(tester);
    for (final shelf in ['logic', 'math', 'conversion', 'variables']) {
      expect(key('graph-node-category:builtin/$shelf'), findsOneWidget);
    }
    expect(key('graph-node-category:plugin/ShowRunner'), findsNothing);
    await tester.tap(find.text('Built-in').first);
    await tester.pumpAndSettle();
    expect(find.text('Plugins'), findsOneWidget);
    await tester.tap(find.text('Plugins'));
    await tester.pumpAndSettle();
    expect(key('graph-node-category:builtin/math'), findsNothing);
    expect(key('graph-node-category:plugin/aitum'), findsOneWidget);
  });

  testWidgets('the triggers tab only offers triggers', (tester) async {
    await open(tester);
    await tester.tap(find.text('Triggers').first);
    await tester.pumpAndSettle();
    expect(key('graph-node-category:builtin/math'), findsNothing);
    await tester.tap(key('graph-node-category:plugin/kick'));
    await tester.pumpAndSettle();
    Finder choices(String prefix) => find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith(
            'graph-node-choice:$prefix:kick/',
          ),
    );
    expect(choices('trigger'), findsWidgets);
    expect(choices('action'), findsNothing);
  });

  testWidgets('a math operation is added ready to use', (tester) async {
    await open(tester);
    await tester.enterText(search, 'multiply');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(picked?.type, 'action:ShowRunner/math');
    expect(picked?.data['config'], containsPair('operation', 'multiply'));
  });

  testWidgets('search and Enter pick the best match', (tester) async {
    await open(tester);
    await tester.enterText(search, 'if');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(picked?.type, 'showrunner.if');
  });

  testWidgets('Escape closes without choosing', (tester) async {
    await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(picked, isNull);
  });

  testWidgets('nodes of disabled integrations are not offered', (tester) async {
    registry.setPluginEnabled('aitum', false);
    await open(tester);
    await tester.tap(find.text('Plugins').first);
    await tester.pumpAndSettle();
    expect(key('graph-node-category:plugin/aitum'), findsNothing);
    expect(key('graph-node-category:plugin/discord'), findsOneWidget);
  });
}
