import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/features/dashboard/layout.dart';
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

    Finder card(String id) => find.byKey(ValueKey('dashboard-edit:$id'));
    const twitch = 'twitch.channel', plan = 'stream-plans.active';
    DashboardPlacement place(String id) => preferences
        .dashboardLayout!
        .placements
        .firstWhere((item) => item.id == id);

    // Dragging shows the result before the widget is dropped.
    final before = preferences.dashboardLayout;
    final obs = tester.getRect(card('obs.connections'));
    final from = tester.getRect(card(plan));
    final grip = tester.getTopLeft(
      find.byKey(const ValueKey('dashboard-move:$plan')),
    );
    final drag = await tester.startGesture(
      grip + const Offset(10, 10),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(-40, -20));
    await drag.moveTo(tester.getTopLeft(card(twitch)) + const Offset(12, 8));
    await settle();
    expect(find.byKey(const ValueKey('dashboard-ghost')), findsOneWidget);
    expect(tester.getRect(card(plan)).left, lessThan(from.left));
    expect(tester.getTopLeft(card(plan)).dy, lessThan(from.top));
    expect(preferences.dashboardLayout, same(before));
    final previewed = tester.getRect(card(plan));
    await drag.up();
    await settle();
    expect(find.byKey(const ValueKey('dashboard-ghost')), findsNothing);
    expect(tester.getRect(card(plan)), previewed);
    expect(order().first, plan);
    expect(obs.width, tester.getSize(card('obs.connections')).width);

    // Resizing snaps to columns and lets the content adapt.
    final size = tester.getSize(card(plan));
    final corner = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('dashboard-resize:$plan'))),
      kind: PointerDeviceKind.mouse,
    );
    await corner.moveBy(const Offset(-200, -100));
    await tester.pump();
    expect(find.textContaining('of 12 columns'), findsOneWidget);
    await corner.up();
    await settle();
    expect(place(plan).span, 4);
    expect(place(plan).height, closeTo(size.height - 100, 8));
    expect(tester.getSize(card(plan)).height, place(plan).height);
    expect(tester.takeException(), isNull);

    await tap(find.byTooltip('Resize Stream Plan'));
    await tap(find.text('Fit height to content'));
    expect(place(plan).height, isNull);
    expect(tester.getSize(card(plan)).height, size.height);

    // A narrow window stacks widgets without changing the saved layout.
    final wide = preferences.dashboardLayout;
    await tester.binding.setSurfaceSize(const Size(560, 1200));
    await settle();
    final widths = {
      for (final item in order()) tester.getSize(card(item)).width,
    };
    expect(widths, hasLength(1));
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(const Size(1400, 1600));
    await settle();
    expect(preferences.dashboardLayout, same(wide));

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
