import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/app/workspace_registry.dart';
import 'package:showrunner_flutter/features/dashboard/main_dashboard_workspace.dart';
import 'package:showrunner_flutter/plugins/obs/ui/plugin_ui.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_ui_registry.dart';
import 'package:showrunner_flutter/plugins/runtime/provider_event_workers.dart';
import 'package:showrunner_flutter/plugins/stream_plans/manifest.dart';
import 'package:showrunner_flutter/plugins/stream_plans/ui/plugin_ui.dart';
import 'package:showrunner_flutter/plugins/twitch/ui/plugin_ui.dart';
import 'package:showrunner_flutter/runtime/action_queue.dart';
import 'package:showrunner_flutter/schema/resource.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';
import 'package:showrunner_flutter/services/showrunner_data_service.dart';

DartPluginRegistry _dashboardRegistry(
  DartStreamPlanRuntime streamPlans, {
  Future<List<ResourceData>> Function()? plansLoader,
}) {
  final registry = DartPluginRegistry();
  for (final id in const ['obs', 'twitch', 'stream-plans']) {
    registry.register(
      DartPluginManifest(id: PluginId(id), name: id, version: '1.0.0'),
    );
  }
  registry.registerDashboardWidget('obs', createObsDashboardContribution());
  registry.registerDashboardWidget(
    'twitch',
    createTwitchDashboardContribution(),
  );
  registry.registerDashboardWidget(
    'stream-plans',
    createStreamPlanDashboardContribution(
      runtime: streamPlans,
      plansLoader: plansLoader,
    ),
  );
  return registry;
}

void main() {
  testWidgets(
    'invalid stream plans stay visible as errors without breaking the dashboard',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 950));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('dashboard-plan-'),
      ))!;
      final dataService = ShowRunnerDataService(root);
      final hub = DartPluginEventHub();
      final events = ProviderEventRuntime(
        dataService: dataService,
        eventHub: hub,
      );
      final streamPlans = DartStreamPlanRuntime();
      final registry = _dashboardRegistry(
        streamPlans,
        plansLoader: () async => const [
          ResourceData(
            id: 'invalid',
            config: {
              'name': 'Invalid plan',
              'activationAutomation': {'schemaVersion': 99},
              'segments': [],
            },
          ),
        ],
      );
      addTearDown(() async {
        await tester.runAsync(() async {
          await events.stop();
          events.dispose();
          await registry.close();
          await hub.dispose();
          await root.delete(recursive: true);
        });
      });
      await tester.pumpWidget(
        MaterialApp(
          home: MainDashboardWorkspace(
            dataService: dataService,
            actionQueue: DartActionQueue(),
            providerEvents: events,
            registryFuture: Future.value(registry),
            onOpenWorkspace: (_) {},
            queuesLoader: () async => const <QueueCatalogEntry>[],
          ),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.textContaining('Invalid stream plan:'), findsOneWidget);
      expect(find.text('Stream Plan'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('shows plugin-contributed landing cards and setup actions', (
    tester,
  ) async {
    final root = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('dashboard-landing-'),
    ))!;
    final dataService = ShowRunnerDataService(root);
    final queue = DartActionQueue();
    final hub = DartPluginEventHub();
    final events = ProviderEventRuntime(
      dataService: dataService,
      eventHub: hub,
    );
    final streamPlans = DartStreamPlanRuntime();
    final registry = _dashboardRegistry(streamPlans);
    addTearDown(() async {
      await tester.runAsync(() async {
        await events.stop();
        events.dispose();
        await registry.close();
        await hub.dispose();
        await queue.dispose();
        await root.delete(recursive: true);
      });
    });

    final openedPlugins = <String>[];
    final destinations = <WorkspaceId>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MainDashboardWorkspace(
          dataService: dataService,
          actionQueue: queue,
          providerEvents: events,
          registryFuture: Future.value(registry),
          onOpenWorkspace: destinations.add,
          onOpenPlugin: openedPlugins.add,
          queuesLoader: () async => const <QueueCatalogEntry>[],
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('OBS'), findsOneWidget);
    expect(find.text('Twitch'), findsOneWidget);
    expect(find.text('Stream Plan'), findsOneWidget);
    expect(find.text('Action queues'), findsNothing);
    expect(find.text('Setup OBS'), findsOneWidget);
    expect(find.text('Sign into Channel'), findsOneWidget);
    expect(find.text('Sign into Bot'), findsOneWidget);
    expect(find.text('Add Tag'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);

    await tester.tap(find.text('Setup OBS'));
    expect(openedPlugins, ['obs']);
    expect(destinations, isEmpty);
  });
}
