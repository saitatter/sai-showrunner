import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/persistence/secret_settings_store.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_oauth.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/plugins/runtime/provider_operation_policy.dart';
import 'package:showrunner_flutter/plugins/youtube/bootstrap.dart';
import 'package:showrunner_flutter/services/showrunner_data_service.dart';
import '../../support/provider_http_fixture.dart';

void main() {
  late Directory root;
  late ShowRunnerDataService data;
  late HttpServer server;
  late List<({String path, String? token})> calls;
  Future<void> Function()? onRefresh;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('oauth-session-fixture-');
    data = ShowRunnerDataService(
      root,
      secretSettings: SecretSettingsStore(
        directory: Directory('${root.path}/secrets'),
        encrypt: (bytes) async => bytes,
        decrypt: (bytes) async => bytes,
      ),
    );
    calls = [];
    onRefresh = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      try {
        calls.add((
          path: request.uri.path,
          token: request.headers.value('authorization'),
        ));
        await request.drain<void>();
        if (request.uri.path == '/token') await onRefresh?.call();
        request.response.write(
          jsonEncode(
            request.uri.path == '/token'
                ? {
                    'access_token': 'fixture-refreshed',
                    'refresh_token': 'fixture-next',
                    'expires_in': 3600,
                  }
                : {'id': 'fixture-message'},
          ),
        );
        await request.response.close();
      } catch (_) {
        await request.response.close();
      }
    });
  });
  tearDown(() async {
    await server.close(force: true);
    await root.delete(recursive: true);
  });
  Future<T> routed<T>(Future<T> Function() operation) =>
      HttpOverrides.runWithHttpOverrides(
        operation,
        ProviderHttpFixture(
          port: server.port,
          hosts: {'www.googleapis.com', 'oauth2.googleapis.com'},
        ),
      );
  Map<String, dynamic> grant({bool expired = false}) => {
    'clientId': 'fixture-client',
    'accessToken': 'fixture-old',
    'refreshToken': 'fixture-refresh',
    'channelId': 'fixture-channel',
    'liveChatId': 'fixture-chat',
    if (expired) 'expiresAt': '2020-01-01T00:00:00Z',
  };
  test(
    'existing action contracts see sign-in and replacement without registry restart',
    () async {
      final registry = DartPluginRegistry();
      addTearDown(registry.close);
      await registerConfiguredYouTube(
        registry,
        dataService: data,
        eventHub: null,
      );
      await data.savePluginSettings('youtube', grant());
      await routed(() async {
        Future<Object?> send() => registry.invokeActionKey(
          ActionKey(
            plugin: PluginId('youtube'),
            action: ActionId('sendChatMessage'),
          ),
          {'message': 'fixture'},
        );
        await send();
        await data.updatePluginSetting(
          'youtube',
          'accessToken',
          'fixture-replacement',
        );
        await send();
      });
      expect(calls.map((call) => call.token), [
        'Bearer fixture-old',
        'Bearer fixture-replacement',
      ]);
    },
  );
  test('refresh cannot overwrite a replacement grant', () async {
    await data.savePluginSettings('youtube', grant(expired: true));
    final entered = Completer<void>(), release = Completer<void>();
    onRefresh = () async {
      entered.complete();
      await release.future;
    };
    final scope = ProviderOperationScope();
    addTearDown(scope.close);
    final session = PluginOAuthSession(
      pluginId: 'youtube',
      dataService: data,
      endpoint: 'http://127.0.0.1:${server.port}/token',
      scope: scope,
      allowRefreshWithoutSecret: true,
      actorFields: ['channelId'],
    );
    final refreshing = expectLater(session.accessToken(), throwsStateError);
    await entered.future;
    await data.updatePluginSettings('youtube', {
      'accessToken': 'replacement',
      'channelId': 'new-channel',
    });
    release.complete();
    await refreshing;
    expect(
      (await data.loadPluginSettings('youtube'))['accessToken'],
      'replacement',
    );
  });
  test(
    'one refresh serves concurrent requests and preserves independent settings',
    () async {
      await data.savePluginSettings('youtube', grant(expired: true));
      final entered = Completer<void>(), release = Completer<void>();
      onRefresh = () async {
        entered.complete();
        await release.future;
      };
      final scope = ProviderOperationScope();
      addTearDown(scope.close);
      final session = PluginOAuthSession(
        pluginId: 'youtube',
        dataService: data,
        endpoint: 'http://127.0.0.1:${server.port}/token',
        scope: scope,
        allowRefreshWithoutSecret: true,
        actorFields: ['channelId'],
      );
      final pending = Future.wait([
        session.accessToken(),
        session.accessToken(),
      ]);
      await entered.future;
      await data.updatePluginSetting('youtube', 'independent', true);
      release.complete();
      expect(await pending, ['fixture-refreshed', 'fixture-refreshed']);
      expect(calls.where((call) => call.path == '/token'), hasLength(1));
      expect((await data.loadPluginSettings('youtube'))['independent'], true);
    },
  );
}
