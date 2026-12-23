import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/app/foundations.dart';
import 'package:showrunner_flutter/design_system/controls/controls.dart';
import 'package:showrunner_flutter/design_system/tokens/tokens.dart';

void main() {
  testWidgets('uses ShowRunner control metrics and semantics', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildShowRunnerTheme(),
        home: const Scaffold(
          body: Column(
            children: [
              SrButton(onPressed: null, child: Text('Save')),
              SrIconButton(
                tooltip: 'Copy selected nodes',
                onPressed: null,
                icon: Icon(Icons.copy),
              ),
              SrTextField(labelText: 'Name'),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Save'), findsOneWidget);
    expect(find.byTooltip('Copy selected nodes'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(
      tester.getSize(find.byType(SrButton)).height,
      ShowRunnerSpacing.controlHeight,
    );
  });

  testWidgets('compact switch toggles by pointer and keyboard', (tester) async {
    var value = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildShowRunnerTheme(),
        home: StatefulBuilder(
          builder: (context, setState) => Center(
            child: SrCompactSwitch(
              value: value,
              label: 'Twitch',
              onChanged: (next) => setState(() => value = next),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(SrCompactSwitch));
    await tester.pumpAndSettle();
    expect(value, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(value, isFalse);
    expect(find.byTooltip('Twitch'), findsOneWidget);
  });

  testWidgets('reports splitter movement and drag completion', (tester) async {
    var delta = 0.0;
    var dragEnded = false;
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 320,
          height: 120,
          child: SrSplitter(
            axis: Axis.vertical,
            onDelta: (value) => delta += value,
            onDragEnd: () => dragEnded = true,
          ),
        ),
      ),
    );

    await tester.drag(find.byType(SrSplitter), const Offset(24, 0));

    expect(delta, 24);
    expect(dragEnded, isTrue);
    expect(find.bySemanticsLabel('Resize sidebar'), findsOneWidget);
  });
}
