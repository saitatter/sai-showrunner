import '../runtime/provider_operation_policy.dart';
import 'dart:async';
import '../../runtime/expression.dart';
import '../../services/http_provider_transports.dart';
import '../../services/plugin_event_hub.dart';
import '../../services/showrunner_data_service.dart';
import '../registry/plugin_oauth.dart';
import '../registry/plugin_registry.dart';
import 'actions.dart';

Future<void> registerConfiguredYouTube(
  DartPluginRegistry registry, {
  required ShowRunnerDataService dataService,
  required DartPluginEventHub? eventHub,
}) async {
  final scope = ProviderOperationScope();
  final youtube = await dataService.loadPluginSettings('youtube');
  final request = createAuthenticatedYouTubeRequest(dataService, scope);
  registry.register(
    createYouTubePlugin(YouTubeTransport(request), eventHub: eventHub),

    initialHealth:
        (youtube['accessToken'] is String &&
            (youtube['accessToken'] as String).isNotEmpty)
        ? const DartPluginHealth.connectionUnchecked()
        : const DartPluginHealth.notConfigured(),
    onStop: scope.close,
  );
}

void registerDefaultYouTube(
  DartPluginRegistry registry, {
  required DartPluginEventHub? eventHub,
}) {
  registry.register(
    createYouTubePlugin(
      YouTubeTransport(_unconfiguredYouTube),
      eventHub: eventHub,
    ),

    initialHealth: const DartPluginHealth.notConfigured(),
  );
}

Future<RuntimeMap> _unconfiguredYouTube(
  String method,
  String path,
  RuntimeMap query,
  dynamic body,
) => Future<RuntimeMap>.error(
  StateError('YouTube transport is not configured.'),
);

YouTubeRequest createAuthenticatedYouTubeRequest(
  ShowRunnerDataService data,
  ProviderOperationScope scope,
) {
  final session = PluginOAuthSession(
    pluginId: 'youtube',
    dataService: data,
    endpoint: 'https://oauth2.googleapis.com/token',
    scope: scope,
    allowRefreshWithoutSecret: true,
    actorFields: const ['channelId'],
  );
  return (method, path, query, body) async {
    final settings = await session.settings();
    final resolved = body is Map ? <String, dynamic>{...body} : body;
    if (resolved is Map && resolved['snippet'] is Map) {
      final snippet = Map<String, dynamic>.from(resolved['snippet'] as Map);
      if (snippet.containsKey('liveChatId') && snippet['liveChatId'] == null) {
        snippet['liveChatId'] = settings['liveChatId'];
      }
      resolved['snippet'] = snippet;
    }
    return JsonHttpTransport(
      baseUrl: 'https://www.googleapis.com',
      operationScope: scope,
      accessTokenProvider: () => session.accessToken(expectedActor: settings),
    ).request(method, path, query, resolved);
  };
}
