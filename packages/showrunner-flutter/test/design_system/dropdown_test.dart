import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/app/foundations.dart';
import 'package:showrunner_flutter/design_system/controls/controls.dart';

void main() {
  Future<void> mount(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Align(alignment: Alignment.topLeft, child: child),
        ),
      ),
    );
  }

  List<DropdownMenuItem<String?>> items(int count) => [
    const DropdownMenuItem(value: null, child: Text('None')),
    for (var i = 1; i < count; i++)
      DropdownMenuItem(value: '$i', child: Text('Item $i')),
  ];

  testWidgets('the menu has compact rows and no blank edge', (tester) async {
    await mount(
      tester,
      SizedBox(
        width: 240,
        child: SrDropdownField<String?>(
          initialValue: '1',
          items: items(3),
          onChanged: (_) {},
        ),
      ),
    );
    await tester.tap(find.byType(SrDropdownField<String?>));
    await tester.pumpAndSettle();
    final rows = find.byType(PopupMenuItem<DropdownMenuItem<String?>>);
    expect(rows, findsNWidgets(3));
    final menu = tester.getRect(
      find.ancestor(of: rows.first, matching: find.byType(Material)).first,
    );
    expect(tester.getSize(rows.first).height, 32);
    expect(tester.getRect(rows.first).top, menu.top);
    expect(tester.getRect(rows.last).bottom, menu.bottom);
    expect(menu.width, 240);
  });

  testWidgets('dismissing keeps the value and a null entry can be chosen', (
    tester,
  ) async {
    final changes = <String?>[];
    await mount(
      tester,
      SrDropdownField<String?>(
        initialValue: '1',
        items: items(3),
        onChanged: changes.add,
      ),
    );
    final field = find.byType(SrDropdownField<String?>);
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(700, 500));
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.tap(find.text('None').last);
    await tester.pumpAndSettle();
    expect(changes, [null]);
    expect(find.text('None'), findsOneWidget);
  });

  testWidgets('a long menu opens on the selected entry', (tester) async {
    await mount(
      tester,
      SrDropdown<String?>(value: '150', items: items(200), onChanged: (_) {}),
    );
    await tester.tap(find.byType(SrDropdown<String?>));
    await tester.pumpAndSettle();
    final entry = tester.getRect(
      find.ancestor(
        of: find.text('Item 150').last,
        matching: find.byType(PopupMenuItem<DropdownMenuItem<String?>>),
      ),
    );
    expect(entry.top, greaterThan(0));
    expect(entry.bottom, lessThan(600));
  });

  testWidgets('keyboard opens the menu and disabled controls stay shut', (
    tester,
  ) async {
    await mount(
      tester,
      Column(
        children: [
          Focus(
            autofocus: true,
            child: SrDropdown<String?>(
              value: '1',
              items: items(3),
              onChanged: (_) {},
            ),
          ),
          SrDropdown<String?>(value: '2', items: items(3), onChanged: null),
        ],
      ),
    );
    await tester.tap(
      find.byType(SrDropdown<String?>).last,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.byType(PopupMenuItem<DropdownMenuItem<String?>>), findsNothing);
    FocusManager.instance.primaryFocus!.nextFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(
      find.byType(PopupMenuItem<DropdownMenuItem<String?>>),
      findsNWidgets(3),
    );
  });

  testWidgets('a field shortens entries wider than its panel', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              child: SrDropdownField<String>(
                initialValue: 'application/x-www-form-urlencoded',
                items: const [
                  DropdownMenuItem(
                    value: 'application/x-www-form-urlencoded',
                    child: Text('application/x-www-form-urlencoded'),
                  ),
                ],
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
