import '../../schema/json.dart';
import '../../schema/resource.dart';
import '../../schema/identifiers.dart';
import '../../persistence/document_revision.dart';
import '../../services/showrunner_data_service.dart';
import '../registry/plugin_oauth.dart';
import '../runtime/provider_operation_policy.dart';
import 'account_runtime.dart';

PluginOAuthSession createTwitchOAuthSession(
  ShowRunnerDataService data,
  ProviderOperationScope scope,
) => PluginOAuthSession(
  pluginId: 'twitch',
  dataService: data,
  scope: scope,
  endpoint: 'https://id.twitch.tv/oauth2/token',
  allowPublicAccessToken: true,
  actorFields: const ['broadcasterId'],
  readSettings: () => loadTwitchChannelSettings(data),
  persistRefresh: (expected, next) async {
    scope.requireOpen();
    final repository = data.storage.resource(
      const ResourceTypeId('TwitchAccount'),
    );
    final account = await repository.load('channel');
    final settings = await data.loadPluginSettings('twitch');
    scope.requireOpen();
    if (account == null) {
      JsonMap? saved;
      await data.transformPluginSettings('twitch', (current) {
        scope.requireOpen();
        if (!sameOAuthGrant(
          current,
          expected,
          actorFields: const ['broadcasterId'],
        )) {
          throw StateError('Twitch account changed during refresh.');
        }
        return saved = refreshedOAuthGrant(current, next);
      });
      return saved!;
    }
    final resolved = {
      ...settings,
      ...{
        for (final key in ['accessToken', 'refreshToken', 'expiresAt'])
          if (account.config[key] != null) key: account.config[key],
      },
      'broadcasterId': account.config['twitchId'],
    };
    if (!sameOAuthGrant(
      resolved,
      expected,
      actorFields: const ['broadcasterId'],
    )) {
      throw StateError('Twitch account changed during refresh.');
    }
    await repository.save(
      ResourceData(
        id: account.id,
        state: account.state,
        config: refreshedOAuthGrant(account.config, next),
      ),
      expectedRevision: DocumentRevision.of(account.toJson()),
    );
    scope.requireOpen();
    return refreshedOAuthGrant(resolved, next);
  },
);
