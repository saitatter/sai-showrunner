import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/features/dashboard/main_dashboard_workspace.dart';
import 'package:showrunner_flutter/features/settings/interface_preferences.dart';
import 'package:showrunner_flutter/plugins/registry/default_plugin_registrar.dart';
import 'package:showrunner_flutter/plugins/runtime/provider_event_workers.dart';
import 'package:showrunner_flutter/runtime/action_queue.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';
import 'package:showrunner_flutter/services/showrunner_data_service.dart';

void main() {
  testWidgets('Home widgets can be moved, removed, added and reset', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1300, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final root = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('home-customize-'),
    ))!;
    final data = ShowRunnerDataService(root);
    final hub = DartPluginEventHub();
    final events = ProviderEventRuntime(dataService: data, eventHub: hub);
    final registry = buildDefaultPluginRegistry();
    final preferences = FlutterInterfacePreferences(dataService: data);
    await tester.runAsync(preferences.load);
    addTearDown(() async {
      await tester.runAsync(() async {
        await preferences.close();
        await events.stop();
        events.dispose();
        await registry.close();
        await hub.dispose();
        await root.delete(recursive: true);
      });
    });

    Future<void> settle() async {
      // Writes continue in the test zone, so they need pumps to finish.
      for (var i = 0; i < 6 || (preferences.isSaving && i < 200); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await settle();
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: MainDashboardWorkspace(
            dataService: data,
            actionQueue: DartActionQueue(),
            providerEvents: events,
            registryFuture: Future.value(registry),
            onOpenWorkspace: (_) {},
            queuesLoader: () async => const [],
            preferences: preferences,
          ),
        ),
      ),
    );
    await settle();
    expect(find.byTooltip('Remove Twitch'), findsNothing);

    await tap(find.text('Customize'));
    List<String> order() => [
      for (final item in preferences.dashboardLayout!.placements) item.id,
    ];
    await tap(find.byTooltip('Move Twitch up'));
    expect(order().first, startsWith('twitch'));

    await tap(find.byTooltip('Remove Twitch'));
    expect(find.byTooltip('Remove Twitch'), findsNothing);

    await tap(find.text('Add widget'));
    await tap(find.widgetWithText(MenuItemButton, 'Shortcuts'));
    expect(order().last, 'home.shortcuts');

    expect(preferences.isSaving, isFalse);
    final restored = FlutterInterfacePreferences(
      dataService: ShowRunnerDataService(root),
    );
    await tester.runAsync(() async {
      await restored.load();
    });
    expect(
      restored.dashboardLayout!.toStored(),
      preferences.dashboardLayout!.toStored(),
    );
    await tester.runAsync(restored.close);

    await tap(find.text('Reset'));
    expect(preferences.dashboardLayout, isNull);
    expect(find.byTooltip('Remove Twitch'), findsOneWidget);
    await tap(find.text('Done'));
    expect(find.byTooltip('Remove Twitch'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
