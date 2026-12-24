import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/app/feedback.dart';
import 'package:showrunner_flutter/app/foundations.dart';

void main() {
  testWidgets('feedback is rendered as an overlay without shifting content', (
    tester,
  ) async {
    final contentKey = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        builder: appFrame,
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                SizedBox(key: contentKey, height: 120, width: 240),
                ElevatedButton(
                  onPressed: () => showAppFeedback(
                    context,
                    'Created Overlay',
                    severity: FeedbackSeverity.success,
                  ),
                  child: const Text('Create'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final originalSize = tester.getSize(find.byKey(contentKey));
    await tester.tap(find.text('Create'));
    await tester.pump();

    expect(find.text('Created Overlay'), findsOneWidget);
    final surface = tester.widget<Material>(
      find
          .descendant(
            of: find.byKey(const ValueKey('showrunner-toast')),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(surface.color!.a, 1, reason: 'content must not show through');
    expect(find.byType(MaterialBanner), findsNothing);
    expect(tester.getSize(find.byKey(contentKey)), originalSize);
  });

  testWidgets('toast can be dismissed without changing the workspace', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: appFrame,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showAppFeedback(
                context,
                'Saved project',
                severity: FeedbackSeverity.success,
              ),
              child: const Text('Save'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Saved project'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('showrunner-toast-dismiss')));
    await tester.pump();
    expect(find.text('Saved project'), findsNothing);
    expect(find.byKey(const ValueKey('showrunner-toast')), findsNothing);
  });
}
