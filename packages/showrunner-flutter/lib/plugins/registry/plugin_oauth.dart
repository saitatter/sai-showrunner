import '../../schema/json.dart';
import '../../services/oauth_token.dart';
import '../../services/showrunner_data_service.dart';
import '../runtime/provider_operation_policy.dart';

typedef OAuthGrantPersistence =
    Future<JsonMap> Function(JsonMap expected, OAuthTokenSet next);
const _grantFields = [
  'clientId',
  'clientSecret',
  'accessToken',
  'refreshToken',
  'expiresAt',
];

bool sameOAuthGrant(
  JsonMap first,
  JsonMap second, {
  Iterable<String> actorFields = const [],
}) =>
    [..._grantFields, ...actorFields].every((key) => first[key] == second[key]);

JsonMap refreshedOAuthGrant(JsonMap current, OAuthTokenSet next) => {
  ...current,
  'accessToken': next.accessToken,
  if (next.refreshToken != null) 'refreshToken': next.refreshToken,
  'expiresAt': next.expiresAt?.toUtc().toIso8601String(),
};

OAuthTokenManager? createPluginTokenManager({
  required String pluginId,
  required JsonMap settings,
  required ShowRunnerDataService dataService,
  required String endpoint,
  ProviderOperationScope? scope,
  bool allowPublicAccessToken = false,
  bool allowRefreshWithoutSecret = false,
  Iterable<String> actorFields = const [],
  OAuthGrantPersistence? persistRefresh,
}) {
  final access = settings['accessToken'];
  final refresh = settings['refreshToken'];
  final client = settings['clientId'];
  final secret = settings['clientSecret'];
  if (client is! String ||
      client.isEmpty ||
      ((access is! String || access.isEmpty) &&
          (refresh is! String || refresh.isEmpty)) ||
      ((secret is! String || secret.isEmpty) &&
          !allowPublicAccessToken &&
          !allowRefreshWithoutSecret)) {
    return null;
  }
  final expiry = settings['expiresAt'];
  if (expiry != null &&
      (expiry is! String || DateTime.tryParse(expiry) == null)) {
    throw const FormatException('Invalid OAuth expiry.');
  }
  var expected = Map<String, dynamic>.of(settings);
  return OAuthTokenManager(
    current: OAuthTokenSet(
      accessToken: access is String ? access : '',
      refreshToken:
          refresh is String &&
              (allowRefreshWithoutSecret ||
                  (secret is String && secret.isNotEmpty))
          ? refresh
          : null,
      expiresAt: expiry is String ? DateTime.parse(expiry) : null,
    ),
    refresh: (token) async {
      scope?.requireOpen();
      final next = await OAuthTokenClient(operationScope: scope).refresh(
        tokenEndpoint: endpoint,
        clientId: client,
        clientSecret: secret is String ? secret : null,
        refreshToken: token,
      );
      scope?.requireOpen();
      if (persistRefresh != null) {
        expected = await persistRefresh(expected, next);
      } else {
        JsonMap? saved;
        await dataService.transformPluginSettings(pluginId, (current) {
          scope?.requireOpen();
          if (!sameOAuthGrant(current, expected, actorFields: actorFields)) {
            throw StateError('OAuth connection changed during token refresh.');
          }
          return saved = refreshedOAuthGrant(current, next);
        });
        expected = saved!;
      }
      scope?.requireOpen();
      return next;
    },
  );
}

/// Stable request capability; credentials may change without rebuilding contracts.
/// Provider factories supply account storage and OAuth policy explicitly.
final class PluginOAuthSession {
  PluginOAuthSession({
    required this.pluginId,
    required this.dataService,
    required this.endpoint,
    required this.scope,
    this.readSettings,
    this.persistRefresh,
    this.allowPublicAccessToken = false,
    this.allowRefreshWithoutSecret = false,
    this.actorFields = const [],
  });
  final String pluginId, endpoint;
  final ShowRunnerDataService dataService;
  final ProviderOperationScope scope;
  final Future<JsonMap> Function()? readSettings;
  final OAuthGrantPersistence? persistRefresh;
  final bool allowPublicAccessToken, allowRefreshWithoutSecret;
  final List<String> actorFields;
  JsonMap? _snapshot;
  OAuthTokenManager? _manager;

  Future<JsonMap> settings() async {
    scope.requireOpen();
    final value =
        await (readSettings?.call() ??
            dataService.loadPluginSettings(pluginId));
    scope.requireOpen();
    return value;
  }

  Future<String> accessToken({JsonMap? expectedActor}) async {
    final initial = await settings();
    if (_snapshot == null ||
        !sameOAuthGrant(_snapshot!, initial, actorFields: actorFields)) {
      _snapshot = Map.of(initial);
      _manager = createPluginTokenManager(
        pluginId: pluginId,
        settings: initial,
        dataService: dataService,
        endpoint: endpoint,
        scope: scope,
        actorFields: actorFields,
        persistRefresh: persistRefresh,
        allowPublicAccessToken: allowPublicAccessToken,
        allowRefreshWithoutSecret: allowRefreshWithoutSecret,
      );
    }
    final manager = _manager;
    if (manager == null) {
      throw StateError('Connect the provider before sending requests.');
    }
    final token = await manager.accessToken();
    final current = await settings();
    if (token == null ||
        token.isEmpty ||
        token != current['accessToken'] ||
        ![
          'clientId',
          'clientSecret',
          ...actorFields,
        ].every((key) => current[key] == (expectedActor ?? initial)[key])) {
      throw StateError('OAuth connection changed before request dispatch.');
    }
    if (identical(manager, _manager)) _snapshot = Map.of(current);
    return token;
  }
}
