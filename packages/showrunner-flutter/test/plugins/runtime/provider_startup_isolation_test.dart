import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/app/lifecycle/application_runtime.dart';
import 'package:showrunner_flutter/persistence/secret_settings_store.dart';
import 'package:showrunner_flutter/plugins/runtime/provider_event.dart';
import 'package:showrunner_flutter/plugins/runtime/provider_event_workers.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';
import 'package:showrunner_flutter/services/showrunner_data_service.dart';

void main() {
  test(
    'one offline provider keeps shared owners and healthy providers running',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'provider-startup-fixture-',
      );
      final data = ShowRunnerDataService(
        root,
        secretSettings: SecretSettingsStore(
          directory: Directory('${root.path}/secrets'),
          encrypt: (bytes) async => bytes,
          decrypt: (bytes) async => bytes,
        ),
      );
      await data.savePluginSettings('twitch', {
        'clientId': 'fixture-client',
        'accessToken': 'fixture-token',
        'broadcasterId': '7',
      });
      await data.savePluginSettings('youtube', {
        'accessToken': 'fixture-token',
        'liveChatId': 'fixture-chat',
      });
      await data.savePluginSettings('kick', {
        'accessToken': 'fixture-token',
        'broadcasterId': '7',
        'publicWebhookUrl': 'invalid-url',
      });
      final hub = DartPluginEventHub();
      var createdYouTube = 0, sharedStops = 0;
      final providers = ProviderEventRuntime(
        dataService: data,
        eventHub: hub,
        twitchSocketFactory: (_) async =>
            throw const SocketException('Fixture offline'),
        youtubeRequestFactory: ({required accessToken, required scope}) {
          createdYouTube++;
          return (_, _, _, _) async => {'items': []};
        },
      );
      final runtime = ApplicationRuntime(
        resources: [
          ApplicationRuntimeResource(
            name: 'shared',
            stop: () async {
              sharedStops++;
            },
          ),
          ApplicationRuntimeResource(
            name: 'providers',
            start: providers.start,
            stop: providers.stop,
          ),
        ],
      );
      addTearDown(() async {
        await runtime.shutdown();
        providers.dispose();
        await hub.dispose();
        await root.delete(recursive: true);
      });
      await runtime.start();
      expect(runtime.state, ApplicationRuntimeState.running);
      expect(sharedStops, 0);
      expect(createdYouTube, 1);
      expect(providers.youtubeRunning, true);
      // An offline network is retried; an invalid configuration is reported.
      expect(providers.connectionErrors.keys, [ProviderPlatform.kick]);
      expect(providers.twitchState, ProviderWorkerState.reconnecting);
      expect(providers.twitchLastError, isA<SocketException>());
      expect(providers.kickState, ProviderWorkerState.error);
      await providers.stopKickChat();
      expect(providers.kickState, ProviderWorkerState.stopped);
      await runtime.shutdown();
      expect(sharedStops, 1);
    },
  );
}
