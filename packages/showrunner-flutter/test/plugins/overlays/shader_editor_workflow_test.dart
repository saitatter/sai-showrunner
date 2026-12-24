import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import 'package:sai_nodes/sai_nodes.dart' show NodeEditor;
import 'package:showrunner_flutter/graph/editor/graph_node_card.dart';
import 'package:showrunner_flutter/graph/editor/graph_workspace.dart';
import 'package:showrunner_flutter/plugins/overlays/shader_graph/compiler.dart';
import 'package:showrunner_flutter/plugins/overlays/shader_graph/editor.dart';
import 'package:showrunner_flutter/plugins/overlays/shader_graph/inspector.dart';
import 'package:showrunner_flutter/plugins/overlays/shader_graph/model.dart';
import 'package:showrunner_flutter/design_system/controls/controls.dart';

Future<void> open(
  WidgetTester tester, {
  ShaderDocument? document,
  ValueChanged<ShaderGraphEditorResult?>? onResult,
}) async {
  await tester.binding.setSurfaceSize(const Size(1500, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            child: const Text('Open'),
            onPressed: () async {
              final result = await showDialog<ShaderGraphEditorResult>(
                context: context,
                builder: (_) => ShaderGraphEditorDialog(
                  config: {
                    if (document != null) 'shaderGraph': document.toJson(),
                  },
                ),
              );
              onResult?.call(result);
            },
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

GraphController controller(WidgetTester tester) =>
    tester.widget<NodeEditor>(find.byType(NodeEditor)).controller;
Future<void> click(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip(label));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Finder nodeSearch() => find.byKey(const ValueKey('graph-node-search'));
Finder nodeChoice(String id) => find.byKey(ValueKey('graph-node-choice:$id'));

void main() {
  testWidgets(
    'narrow shader editor exposes searchable creation and parameter inspector',
    (tester) async {
      await open(tester);
      await tester.binding.setSurfaceSize(const Size(560, 900));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('graph-add-node')));
      await tester.pumpAndSettle();
      await tester.enterText(nodeSearch(), 'Float Parameter');
      await tester.pump();
      await tester.tap(nodeChoice('uniform_float'));
      await tester.pumpAndSettle();
      final graph = controller(tester);
      final parameter = graph.activeSpace!.nodes.values.singleWhere(
        (node) => node.shaderDefinitionId == 'uniform_float',
      );
      expect(graph.selection.nodes, {parameter.id});
      await click(tester, 'Inspector');
      expect(find.byType(BottomSheet), findsOneWidget);
      final name = find.widgetWithText(TextField, 'Uniform name');
      await tester.ensureVisible(name);
      await tester.enterText(name, 'narrow');
      await tester.pump();
      expect(
        graph.activeSpace!.nodes[parameter.id]!.shaderValues['name'],
        'narrow',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'starter switching, clipboard, reset and cancel retain valid immutable graphs',
    (tester) async {
      ShaderGraphEditorResult? saved;
      await open(tester, onResult: (value) => saved = value);
      final graph = controller(tester);
      for (final starter in shaderGraphStarters) {
        await tester.tap(find.byType(SrDropdown<String>).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text(starter.name).last);
        await tester.pumpAndSettle();
        expect(
          graph.activeSpace!.nodes.length,
          createShaderGraphStarter(starter.id).nodes.length,
        );
        expect(graph.canUndo, false);
        await tester.tap(find.text('Compile & apply'));
        await tester.pumpAndSettle();
        expect(
          find.widgetWithText(FilledButton, 'Apply'),
          findsOneWidget,
          reason: starter.id,
        );
      }
      await click(tester, 'Reset graph');
      graph.select(GraphSelection(nodes: {'uv', 'split_uv'}));
      final encoded = GraphFragment.capture(graph).encode();
      graph.pasteGraphFragment(GraphFragment.decode(encoded));
      await tester.pumpAndSettle();
      expect(graph.activeSpace!.nodes.length, 8);
      expect(graph.activeSpace!.connections.length, 6);
      final original = graph.document;
      expect(
        () => graph.execute(
          AddConnectionCommand(
            shaderSpaceId,
            createShaderConnection('bad', 'uv', 'uv', 'output', 'alpha'),
          ),
        ),
        throwsA(isA<GraphMutationException>()),
      );
      expect(graph.document, same(original));
      graph.select(GraphSelection(nodes: {'output'}));
      await tester.pump();
      await click(tester, 'Delete selection');
      await tester.tap(find.text('Compile & apply'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Apply'), findsNothing);
      expect(find.textContaining('missing a Fragment Output'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(saved, isNull);
      expect(find.byType(ShaderGraphEditorDialog), findsNothing);
    },
  );
  testWidgets('parameter fields, bindings and frame membership survive apply', (
    tester,
  ) async {
    ShaderGraphEditorResult? saved;
    await open(tester, onResult: (value) => saved = value);
    final graph = controller(tester);
    await tester.tap(find.text('Compile & apply'));
    await tester.pumpAndSettle();
    await tester.enterText(nodeSearch(), 'Float Parameter');
    await tester.pumpAndSettle();
    final parameterTile = nodeChoice('uniform_float');
    await tester.ensureVisible(parameterTile);
    await tester.tap(parameterTile);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Apply'), findsNothing);
    final parameter = graph.activeSpace!.nodes.values.singleWhere(
      (node) => node.shaderDefinitionId == 'uniform_float',
    );
    for (final entry in {
      'Uniform name': 'speed',
      'Value': '0.25',
      'Binding source (config/state)': 'config',
      'Binding path': 'customPulse',
    }.entries) {
      final field = find.widgetWithText(TextField, entry.key);
      await tester.ensureVisible(field);
      await tester.enterText(field, entry.value);
      await tester.pumpAndSettle();
      final fieldId = {
        'Uniform name': 'name',
        'Value': 'value',
        'Binding source (config/state)': 'bindingSource',
        'Binding path': 'bindingPath',
      }[entry.key]!;
      expect(
        graph.activeSpace!.nodes[parameter.id]!.shaderValues[fieldId],
        entry.value,
      );
    }
    expect(
      graph.activeSpace!.nodes[parameter.id]!.shaderValues['bindingSource'],
      'config',
    );
    expect(
      graph.activeSpace!.nodes[parameter.id]!.shaderValues['bindingPath'],
      'customPulse',
    );
    graph.execute(
      AddConnectionCommand(
        shaderSpaceId,
        createShaderConnection(
          'alpha',
          parameter.id,
          'value',
          'output',
          'alpha',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await click(tester, 'Group selected nodes (Ctrl+G)');
    expect(graph.activeSpace!.frames.values.single.memberNodeIds, {
      parameter.id,
    });
    await click(tester, 'Toggle node palette');
    expect(parameterTile, findsNothing);
    await click(tester, 'Toggle node palette');
    await tester.tap(find.text('Compile & apply'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
    await tester.pumpAndSettle();
    expect(saved!.uniforms['u_speed_custom'], .25);
    expect(saved!.bindings['u_speed_custom'], {
      'source': 'config',
      'path': 'customPulse',
    });
    expect(saved!.graph.space.frames.values.single.memberNodeIds, {
      parameter.id,
    });
    expect(saved!.glsl, compileShaderGraph(saved!.graph).glsl);
  });
  testWidgets(
    'layout, deletion undo and redo preserve actual IDs and saved geometry',
    (tester) async {
      final base = createDefaultShaderDocument();
      final frame = GraphFrame(
        id: 'frame',
        title: 'Saved frame',
        bounds: const GraphRect(0, 0, 1300, 650),
        memberNodeIds: base.space.nodes.keys.toSet(),
      );
      final document = ShaderDocument(
        base.graph.copyWith(
          spaces: {
            shaderSpaceId: base.space.copyWith(frames: {frame.id: frame}),
          },
        ),
      );
      ShaderGraphEditorResult? saved;
      await open(
        tester,
        document: document,
        onResult: (value) => saved = value,
      );
      final graph = controller(tester);
      final positions = graph.activeSpace!.nodePresentations;
      await click(tester, 'Arrange nodes');
      await tester.tap(find.text('Tidy up the graph'));
      await tester.pumpAndSettle();
      expect(graph.canUndo, true);
      await click(tester, 'Undo');
      expect(graph.activeSpace!.nodePresentations, positions);
      graph.select(GraphSelection(nodes: {'accent'}));
      await tester.pump();
      await click(tester, 'Delete selection');
      expect(graph.activeSpace!.nodes.length, 5);
      await click(tester, 'Undo');
      expect(graph.activeSpace!.nodes.length, 6);
      expect(graph.activeSpace!.connections.length, 5);
      await click(tester, 'Redo');
      expect(graph.activeSpace!.nodes.length, 5);
      await click(tester, 'Undo');
      await tester.tap(find.text('Compile & apply'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
      await tester.pumpAndSettle();
      expect(saved!.graph.graph, document.graph);
      expect(
        saved!.graph.space.nodes.keys.toSet(),
        base.space.nodes.keys.toSet(),
      );
      expect(
        saved!.graph.space.frames.values.single.memberNodeIds,
        base.space.nodes.keys.toSet(),
      );
    },
  );

  testWidgets('shaders use the cards, names and groups of the graph editor', (
    tester,
  ) async {
    await open(tester);
    final graph = controller(tester);
    expect(find.byType(GraphWorkspace), findsOneWidget);
    expect(
      find.byType(GraphNodeCard),
      findsNWidgets(graph.activeSpace!.nodes.length),
    );
    expect(find.text('Not compiled'), findsOneWidget);
    graph.select(GraphSelection(nodes: {'split_uv'}));
    await tester.pumpAndSettle();
    final inspector = find.byType(ShaderGraphInspector);
    Finder shown(String text) =>
        find.descendant(of: inspector, matching: find.text(text));
    expect(shown('VECTOR'), findsOneWidget);
    expect(shown('split_uv'), findsNothing);
    expect(find.text('vec2'), findsWidgets);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    final header =
        tester.getTopLeft(find.byKey(const ValueKey('node:accent'))) +
        const Offset(120, 14);
    await tester.tapAt(header, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Frame selection'), findsNothing);
    await tester.tap(find.text('Group selection'));
    await tester.pumpAndSettle();
    expect(
      graph.activeSpace!.frames.values.any(
        (group) => group.memberNodeIds.contains('accent'),
      ),
      isTrue,
    );
    expect(shown('NODE GROUP'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the shader output is chosen by name or from its node', (
    tester,
  ) async {
    final base = createDefaultShaderDocument();
    final second = createShaderNode('second', 'fragment_output');
    final document = ShaderDocument(
      base.graph.copyWith(
        spaces: {
          shaderSpaceId: base.space.copyWith(
            nodes: {...base.space.nodes, second.id: second},
            nodePresentations: {
              ...base.space.nodePresentations,
              second.id: NodePresentation(
                nodeId: second.id,
                position: const GraphPoint(1000, 500),
                title: 'Second look',
              ),
            },
          ),
        },
      ),
    );
    await open(tester, document: document);
    final graph = controller(tester);
    String? output() => ShaderDocument(graph.document).outputNodeId;
    graph.select(GraphSelection(nodes: {'second'}));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use as shader output'));
    await tester.pumpAndSettle();
    expect(output(), 'second');
    graph.select(GraphSelection());
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(ShaderGraphInspector),
        matching: find.text('Second look'),
      ),
      findsOneWidget,
    );
    graph.undo();
    expect(output(), 'output');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
