import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import 'package:showrunner_flutter/graph/controller/automation_document_sessions.dart';
import 'package:showrunner_flutter/graph/controller/automation_editor_controller.dart';
import 'package:showrunner_flutter/graph/definitions/showrunner_graph_types.dart';
import 'package:showrunner_flutter/graph/domain/automation_document.dart';
import 'package:showrunner_flutter/graph/ui/automation_graph_workspace.dart';
import 'package:showrunner_flutter/graph/ui/automation_resource_workspace.dart';
import 'package:showrunner_flutter/plugins/registry/default_plugin_registrar.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';

void main() {
  late DartPluginRegistry registry;
  late AutomationEditorController editor;
  setUp(() {
    registry = buildDefaultPluginRegistry();
    editor = AutomationEditorController(
      document: AutomationDocument.empty(id: 'd'),
      registry: registry,
    );
  });
  tearDown(() async {
    editor.dispose();
    await registry.close();
  });

  testWidgets('search names nodes the way the canvas does', (tester) async {
    editor.addNode(triggerNodeType('youtube', 'superChat'), GraphPoint.zero);
    final reply = editor.addNode(
      actionNodeType('twitch', 'chat'),
      const GraphPoint(400, 0),
    );
    final data = editor.graph.activeSpace!.nodes[reply]!.data;
    editor.graph.execute(
      UpdateNodeDataCommand(mainAutomationSpace, reply, {
        ...data,
        'config': {...data['config'] as Map, 'message': 'Welcome back'},
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AutomationGraphWorkspace(editor: editor)),
      ),
    );
    await tester.tap(find.byTooltip('Find in graph'));
    await tester.pumpAndSettle();
    Iterable<String?> texts() => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(ListTile),
            matching: find.byType(Text),
          ),
        )
        .map((text) => text.data);
    expect(texts(), [
      'Super Chat Received',
      'YouTube · Trigger',
      'Send Chat Message',
      'Twitch · Action',
    ]);

    final field = find.widgetWithText(TextField, 'Search graph nodes');
    await tester.enterText(field, 'welcome');
    await tester.pump();
    expect(texts(), ['Send Chat Message', 'Twitch · Action · “Welcome back”']);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(editor.graph.selection.nodes, {reply});
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('tabs show the automation name and a compact close button', (
    tester,
  ) async {
    final documents = AutomationDocumentSessions(registry: registry);
    final session = documents.open(
      AutomationDocument(
        graph: AutomationDocument.empty(id: 'tab').graph,
        metadata: const {'name': 'Paid alerts'},
      ),
      '3fa85f64.yaml',
    );
    addTearDown(session.editor.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AutomationResourceWorkspace(
            editor: session.editor,
            documents: documents,
            onClosed: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('Paid alerts'), findsWidgets);
    expect(find.textContaining('3fa85f64'), findsNothing);
    expect(find.byTooltip('Close Paid alerts'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('close-tab:3fa85f64.yaml'))),
      const Size.square(22),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
