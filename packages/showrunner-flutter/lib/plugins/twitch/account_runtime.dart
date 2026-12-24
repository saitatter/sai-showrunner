import '../../services/provider_http_policy.dart';
import '../../persistence/document_revision.dart';
import 'package:showrunner_flutter/schema/identifiers.dart';
import 'dart:io';
import 'dart:convert';

import '../../services/oauth_token.dart';
import '../../persistence/resource_repository.dart';
import '../../services/showrunner_data_service.dart';
import '../../schema/json.dart';
import '../../schema/resource.dart';

typedef TwitchAccountAuthorizer =
    Future<OAuthTokenSet> Function({
      required String clientId,
      required String clientSecret,
      required List<String> scopes,
    });

typedef TwitchIdentityLoader =
    Future<JsonMap> Function(String accessToken, String clientId);

/// Public ShowRunner Twitch application client ID (registered with
/// `http://localhost:17563/oauth/callback`).
/// Twitch's implicit flow does not require users to provide an app secret.
const twitchPublicClientId = 'g2l2srew0pu08cdk8zdu7lrw8abwbo';

/// Earlier versions saved this bundled CastMate ID in the user's settings.
/// Twitch rejects ShowRunner's callback for it, so it is never a user choice.
const _retiredPublicClientId = 'qnybd4aoxlom3u3wjbsstsp5yd2sdl';

/// Signs in and persists one of the reference Twitch account resources.
///
/// The channel and bot accounts deliberately share the configured OAuth app,
/// but keep separate scopes, identities and credentials.
final class TwitchAccountAuthService {
  TwitchAccountAuthService({
    required this.dataService,
    this.authorize,
    this.loadIdentity,
    this.openAuthorizationUrl,
  });

  final ShowRunnerDataService dataService;
  final TwitchAccountAuthorizer? authorize;
  final TwitchIdentityLoader? loadIdentity;
  final Future<void> Function(Uri url)? openAuthorizationUrl;

  Future<ResourceData> authorizeAccount(
    String accountId, {
    Future<void>? cancel,
  }) async {
    final normalizedId = _accountId(accountId);
    final settings = await dataService.loadPluginSettings('twitch');
    final configuredClientId = settings['clientId']?.toString().trim() ?? '';
    final clientId =
        configuredClientId.isEmpty ||
            configuredClientId == _retiredPublicClientId
        ? twitchPublicClientId
        : configuredClientId;
    final clientSecret = settings['clientSecret']?.toString().trim() ?? '';
    final scopes = normalizedId == 'bot' ? _botScopes : _channelScopes;
    final token = authorize == null
        ? await _authorizeWithBrowser(
            clientId: clientId,
            scopes: scopes,
            cancel: cancel,
          )
        : await authorize!(
            clientId: clientId,
            clientSecret: clientSecret,
            scopes: scopes,
          );
    if (token.accessToken.trim().isEmpty) {
      throw StateError('Twitch authorization did not return an access token.');
    }
    final identity = loadIdentity == null
        ? await _loadTwitchIdentity(token.accessToken, clientId)
        : await loadIdentity!(token.accessToken, clientId);
    final account = await _repository.load(normalizedId);
    final config = <String, dynamic>{
      ...account?.config ?? <String, dynamic>{},
      'name': identity['displayName']?.toString().trim().isNotEmpty == true
          ? identity['displayName']
          : account?.config['name'] ?? normalizedId,
      'twitchId': identity['id']?.toString() ?? '',
      'email': identity['email']?.toString() ?? account?.config['email'] ?? '',
      if (identity['broadcasterType']?.toString() == 'affiliate' ||
          identity['broadcasterType']?.toString() == 'partner')
        'isAffiliate': true,
      if (identity['broadcasterType']?.toString() == 'partner')
        'isPartner': true,
      'accessToken': token.accessToken,
      if (token.refreshToken != null) 'refreshToken': token.refreshToken,
      if (token.expiresAt != null)
        'expiresAt': token.expiresAt!.toIso8601String(),
    };
    await dataService.updatePluginSetting('twitch', 'clientId', clientId);
    final updated = ResourceData(
      id: normalizedId,
      config: config,
      state: {...?account?.state, 'authenticated': true},
    );
    await _repository.save(
      updated,
      expectedRevision: account == null
          ? null
          : DocumentRevision.of(account.toJson()),
      requireAbsent: account == null,
    );
    return updated;
  }

  Future<ResourceData?> loadAccount(String accountId) =>
      _repository.load(_accountId(accountId));

  ResourceRepository get _repository =>
      dataService.storage.resource(const ResourceTypeId('TwitchAccount'));

  Future<OAuthTokenSet> _authorizeWithBrowser({
    required String clientId,
    required List<String> scopes,
    Future<void>? cancel,
  }) => OAuthImplicitAuthorizationFlow().authorize(
    authorizationEndpoint: 'https://id.twitch.tv/oauth2/authorize',
    clientId: clientId,
    scopes: scopes,
    openAuthorizationUrl: openAuthorizationUrl ?? openOAuthUrlInBrowser,
    cancel: cancel,
  );
}

const _channelScopes = <String>[
  'user:read:email',
  'user:read:chat',
  // First-time chatters are only marked on IRC chat.
  'chat:read',
  'user:read:whispers',
  'user:write:chat',
  'moderator:manage:announcements',
  'channel:manage:broadcast',
  'channel:read:redemptions',
  'channel:manage:redemptions',
  'moderator:read:followers',
  'moderator:manage:shoutouts',
  'moderator:manage:banned_users',
  'moderator:manage:chat_messages',
  'channel:moderate',
  'channel:manage:vips',
  'channel:manage:moderators',
  'moderation:read',
  'moderator:manage:warnings',
  'moderator:manage:automod',
  'moderator:manage:automod_settings',
  'bits:read',
  'channel:manage:raids',
  // Raid start and cancel events require read access to all moderation.
  'moderator:read:blocked_terms',
  'moderator:read:chat_settings',
  'moderator:read:moderators',
  'moderator:read:unban_requests',
  'moderator:read:vips',
  'channel:manage:polls',
  'channel:manage:predictions',
  'channel:read:subscriptions',
  'channel:read:hype_train',
  'channel:read:ads',
  'channel:manage:ads',
  'clips:edit',
  'channel:manage:clips',
  'channel:manage:guest_star',
];

const _botScopes = <String>[
  'user:read:email',
  'user:read:chat',
  'user:read:whispers',
  'user:write:chat',
  'chat:read',
  'chat:edit',
  'moderator:manage:announcements',
];

String _accountId(String value) {
  final normalized = value.trim();
  if (normalized != 'channel' && normalized != 'bot') {
    throw ArgumentError.value(value, 'accountId', 'Expected channel or bot.');
  }
  return normalized;
}

Future<JsonMap> _loadTwitchIdentity(String accessToken, String clientId) async {
  final (:text, statusCode: _) = await sendProviderText(
    label: 'Twitch identity request',
    open: (client) async {
      final request = await client.getUrl(
        Uri.parse('https://api.twitch.tv/helix/users'),
      );
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $accessToken')
        ..set('Client-Id', clientId);
      return request;
    },
  );
  final decoded = jsonDecode(text);
  if (decoded is! Map || decoded['data'] is! List || decoded['data'].isEmpty) {
    throw const FormatException('Twitch identity response was empty.');
  }
  final first = decoded['data'].first;
  if (first is! Map) {
    throw const FormatException('Twitch identity response was invalid.');
  }
  return {
    ...Map<String, dynamic>.from(first),
    'displayName': first['display_name'],
    'broadcasterType': first['broadcaster_type'],
  };
}

/// Resolves the account resources used by the reference Twitch plugin.
///
/// Plugin settings provide shared defaults while account resources provide
/// account-specific identity and credentials when present.
Future<JsonMap> loadTwitchChannelSettings(
  ShowRunnerDataService dataService,
) async {
  final settings = await dataService.loadPluginSettings('twitch');
  final repository = dataService.storage.resource(
    const ResourceTypeId('TwitchAccount'),
  );
  final channel = await repository.load('channel');
  final bot = await repository.load('bot');
  if (channel == null && bot == null) return settings;

  final resolved = <String, dynamic>{...settings};
  if (channel != null) {
    _copyIfPresent(resolved, 'accessToken', channel.config['accessToken']);
    _copyIfPresent(resolved, 'refreshToken', channel.config['refreshToken']);
    _copyIfPresent(resolved, 'expiresAt', channel.config['expiresAt']);
    _copyIfPresent(resolved, 'broadcasterId', channel.config['twitchId']);
  }
  if (bot != null) {
    _copyIfPresent(resolved, 'moderatorId', bot.config['twitchId']);
  }
  return resolved;
}

void _copyIfPresent(Map<String, dynamic> target, String key, Object? value) {
  final text = value?.toString().trim() ?? '';
  if (text.isNotEmpty) target[key] = text;
}
