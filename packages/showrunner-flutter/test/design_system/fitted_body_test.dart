import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:showrunner_flutter/design_system/fitted_body.dart';

void main() {
  testWidgets('content grows, shrinks and finally scrolls to fit a card', (
    tester,
  ) async {
    const button = Key('button');
    var taps = 0;
    // The visible height of 100 px of content inside a card of [height].
    Future<double> fit(double? height, {bool grow = false}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: UnconstrainedBox(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 200,
              height: height,
              child: FittedBody(
                grow: grow,
                child: SizedBox(
                  height: 100,
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: GestureDetector(
                      key: button,
                      behavior: HitTestBehavior.opaque,
                      onTap: () => taps++,
                      child: const SizedBox.square(dimension: 20),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final rect = tester.getRect(find.byKey(button));
      expect(rect.right, moreOrLessEquals(200), reason: 'uses the full width');
      return rect.bottom;
    }

    expect(await fit(null, grow: true), 100);
    expect(await fit(400), 100);
    expect(await fit(400, grow: true), moreOrLessEquals(150));
    await tester.tap(find.byKey(button));
    expect(await fit(87), moreOrLessEquals(85));
    await tester.tap(find.byKey(button));
    expect(taps, 2, reason: 'scaled content stays clickable');

    expect(await fit(40), moreOrLessEquals(80));
    await tester.drag(find.byType(FittedBody), const Offset(0, -60));
    await tester.pump();
    expect(tester.getRect(find.byKey(button)).bottom, moreOrLessEquals(40));
  });
}
