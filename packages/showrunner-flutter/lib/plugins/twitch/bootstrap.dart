import '../runtime/provider_operation_policy.dart';
import 'dart:async';
import '../../runtime/expression.dart';
import '../../services/http_provider_transports.dart';
import '../../services/plugin_event_hub.dart';
import '../../services/showrunner_data_service.dart';
import 'oauth_session.dart';
import '../registry/plugin_registry.dart';
import '../stream_plans/manifest.dart';
import 'account_runtime.dart';
import 'actions.dart';
import 'chat_account_router.dart';

Future<void> registerConfiguredTwitch(
  DartPluginRegistry registry, {
  required ShowRunnerDataService dataService,
  required DartPluginEventHub? eventHub,
  required DartStreamPlanRuntime activeStreamPlans,
}) async {
  final scope = ProviderOperationScope();
  final twitch = await loadTwitchChannelSettings(dataService);
  final session = createTwitchOAuthSession(dataService, scope);
  Future<RuntimeMap> channelRequest(
    String method,
    String path,
    RuntimeMap query,
    RuntimeMap body,
  ) async {
    final current = await session.settings();
    return TwitchTransport.withDefaults(
      (method, path, query, body) => JsonHttpTransport(
        operationScope: scope,
        baseUrl: 'https://api.twitch.tv',
        accessTokenProvider: () => session.accessToken(expectedActor: current),
        headers: {'Client-Id': current['clientId'] as String? ?? ''},
      ).request(method, path, query, body),
      broadcasterId: current['broadcasterId'] as String?,
      moderatorId: current['broadcasterId'] as String?,
    ).request(method, path, query, body);
  }

  final configuredTwitchTransport = TwitchTransport(
    channelRequest,
    chatSender: (account, body) async {
      final current = await session.settings();
      return TwitchChatAccountRouter(
        broadcasterId: current['broadcasterId'] as String? ?? '',
        channelRequest: channelRequest,
        loadBot: () => TwitchAccountAuthService(
          dataService: dataService,
        ).loadAccount('bot'),
        botRequest: (token) => JsonHttpTransport(
          operationScope: scope,
          baseUrl: 'https://api.twitch.tv',
          accessToken: token,
          headers: {'Client-Id': current['clientId'] as String? ?? ''},
        ).request,
      ).send(account, body);
    },
  );
  registry.register(
    createTwitchPlugin(
      configuredTwitchTransport,
      eventHub: eventHub,
      viewerGroupRepository: dataService.storage.resource(
        const ResourceTypeId('CustomTwitchViewerGroup'),
      ),
    ),

    initialHealth:
        (twitch['accessToken'] is String &&
            (twitch['accessToken'] as String).isNotEmpty)
        ? const DartPluginHealth.connectionUnchecked()
        : const DartPluginHealth.notConfigured(),
    onStop: scope.close,
  );
  _registerTwitchStreamPlanComponent(
    runtime: activeStreamPlans,
    transport: configuredTwitchTransport,
    broadcasterId: twitch['broadcasterId']?.toString(),
  );
}

void registerDefaultTwitch(
  DartPluginRegistry registry, {
  required DartPluginEventHub? eventHub,
  required DartStreamPlanRuntime activeStreamPlans,
}) {
  registry.register(
    createTwitchPlugin(
      TwitchTransport(_unconfiguredTwitch),
      eventHub: eventHub,
    ),

    initialHealth: const DartPluginHealth.notConfigured(),
  );
  _registerTwitchStreamPlanComponent(
    runtime: activeStreamPlans,
    transport: TwitchTransport(_unconfiguredTwitch),
  );
}

void _registerTwitchStreamPlanComponent({
  required TwitchTransport transport,
  required DartStreamPlanRuntime runtime,
  String? broadcasterId,
}) {
  Future<void> updateStreamInfo(String segmentId, dynamic rawConfig) async {
    final config = rawConfig is Map
        ? Map<String, dynamic>.from(rawConfig)
        : const <String, dynamic>{};
    final category = config['categoryId'] ?? config['category'];
    final categoryId = category is Map ? category['id'] : category;
    final tags = config['tags'] is List ? config['tags'] : null;
    final body = <String, dynamic>{
      'title': ?config['title'],
      'game_id': ?categoryId,
      'tags': ?tags,
    };
    if (body.isEmpty) return;
    await transport.request('PATCH', '/helix/channels', {
      'broadcaster_id':
          config['broadcasterId']?.toString() ?? broadcasterId ?? '',
    }, body);
  }

  runtime.registerComponentType(
    DartStreamPlanComponent(
      id: 'twitch-stream-info',
      onActivate: updateStreamInfo,
      activeConfigChanged: updateStreamInfo,
    ),
  );
}

Future<RuntimeMap> _unconfiguredTwitch(
  String method,
  String path,
  RuntimeMap query,
  RuntimeMap body,
) =>
    Future<RuntimeMap>.error(StateError('Twitch transport is not configured.'));
