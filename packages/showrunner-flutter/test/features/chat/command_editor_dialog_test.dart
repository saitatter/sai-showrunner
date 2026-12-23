import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/domain/chat/command.dart';
import 'package:showrunner_flutter/domain/chat/message.dart';
import 'package:showrunner_flutter/features/chat/command_editor_dialog.dart';

void main() {
  testWidgets(
    '2-column command dialog switches tabs, transfers roles, and saves command',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      ChatCommand? saved;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  saved = await showDialog<ChatCommand>(
                    context: context,
                    builder: (_) =>
                        const CommandEditorDialog(files: ['hello.yaml']),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Left pane basic fields and Options tab visible by default.
      expect(find.text('New chat command'), findsOneWidget);
      expect(find.text('Ignore bot accounts'), findsOneWidget);
      expect(find.text('Permissions'), findsOneWidget);
      expect(find.text('Available'), findsOneWidget);
      expect(find.text('Allowed'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Name'),
        'Greet command',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Group'),
        'General',
      );

      // Switch to Cooldowns tab and edit global cooldown.
      await tester.tap(find.text('Cooldowns'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Global cooldown (s)'),
        '15',
      );

      // Switch to Sources tab and verify platform/origin chips.
      await tester.tap(find.text('Sources'));
      await tester.pumpAndSettle();
      expect(find.text('Platforms'), findsOneWidget);
      expect(find.text('Message sources'), findsOneWidget);

      // Select moderator role and transfer it with >> button.
      await tester.tap(find.byKey(const Key('role_Available_moderator')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('assignRoleButton')));
      await tester.pumpAndSettle();

      // Switch to Users & Groups tab and add a user ID.
      await tester.tap(find.text('Users & Groups'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(
          TextField,
          'User IDs (platform:userId, comma separated)',
        ),
        'twitch:12345',
      );

      await tester.tap(find.text('Save command'));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(saved!.name, 'Greet command');
      expect(saved!.group, 'General');
      expect(saved!.globalCooldown, const Duration(seconds: 15));
      expect(saved!.roles, {ChatPermission.moderator});
      expect(saved!.users, {'twitch:12345'});
      expect(saved!.automationFile, 'hello.yaml');
    },
  );
}
