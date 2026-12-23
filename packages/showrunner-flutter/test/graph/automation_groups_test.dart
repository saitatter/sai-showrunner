import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import 'package:showrunner_flutter/app/foundations.dart';
import 'package:showrunner_flutter/graph/controller/automation_editor_controller.dart';
import 'package:showrunner_flutter/graph/controller/graph_groups.dart';
import 'package:showrunner_flutter/graph/domain/automation_document.dart';
import 'package:showrunner_flutter/graph/ui/automation_graph_workspace.dart';
import 'package:showrunner_flutter/graph/ui/automation_group_frame.dart';

void main() {
  late AutomationEditorController editor;
  late String first, second;
  setUp(() {
    editor = AutomationEditorController(
      document: AutomationDocument.empty(id: 'd'),
    );
    first = editor.addNode('showrunner.if', const GraphPoint(80, 80));
    second = editor.addNode('showrunner.if', const GraphPoint(420, 80));
  });
  tearDown(() => editor.close());

  Future<void> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1300, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildShowRunnerTheme(),
        home: Scaffold(body: AutomationGraphWorkspace(editor: editor)),
      ),
    );
    await tester.pump();
  }

  GraphFrame group() => editor.graph.activeSpace!.frames.values.single;

  testWidgets('selected nodes become a group that is named and coloured', (
    tester,
  ) async {
    editor.graph.select(GraphSelection(nodes: {first, second}));
    await mount(tester);
    await tester.tap(find.byTooltip('Group selected nodes (Ctrl+G)'));
    await tester.pumpAndSettle();
    expect(group().memberNodeIds, {first, second});
    expect(find.text('NODE GROUP'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byKey(ValueKey('${group().id}/title')),
        matching: find.byType(TextField),
      ),
      'Alerts',
    );
    await tester.tap(find.byTooltip('Pink'));
    await tester.pumpAndSettle();
    expect(group().title, 'Alerts');
    expect(groupColor(group()), 0xfff472b6);
    expect(
      find.descendant(
        of: find.byType(AutomationGroupFrame),
        matching: find.text('2 nodes'),
      ),
      findsOneWidget,
    );
    final reopened = AutomationDocument.fromGraph(
      GraphDocument.fromJson(editor.document.graph.toJson()),
    );
    expect(
      groupColor(
        reopened.graph.spaces[mainAutomationSpace]!.frames.values.single,
      ),
      0xfff472b6,
    );
    await tester.tap(find.text('Ungroup'));
    await tester.pumpAndSettle();
    expect(editor.graph.activeSpace!.frames, isEmpty);
    expect(editor.graph.activeSpace!.nodes, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging a node out of a group removes it', (tester) async {
    editor.graph.select(GraphSelection(nodes: {first, second}));
    await mount(tester);
    await tester.tap(find.byTooltip('Group selected nodes (Ctrl+G)'));
    await tester.pumpAndSettle();
    await tester.dragFrom(
      tester.getTopLeft(find.byKey(ValueKey('node:$first'))) +
          const Offset(120, 14),
      const Offset(0, 420),
    );
    await tester.pumpAndSettle();
    expect(group().memberNodeIds, {second});
    editor.graph.undo();
    await tester.pumpAndSettle();
    expect(group().memberNodeIds, {first, second});
  });

  testWidgets('the canvas menu groups the selection and Ctrl+G works', (
    tester,
  ) async {
    await mount(tester);
    final header =
        tester.getTopLeft(find.byKey(ValueKey('node:$first'))) +
        const Offset(120, 14);
    await tester.tapAt(header, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Frame selection'), findsNothing);
    await tester.tap(find.text('Group selection'));
    await tester.pumpAndSettle();
    expect(group().memberNodeIds, {first});
    editor.graph.undo();
    await tester.pumpAndSettle();
    await tester.tapAt(header);
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(group().memberNodeIds, {first});
  });
}
