import '../../services/http_provider_transports.dart';
import '../runtime/provider_operation_policy.dart';
import 'actions.dart';
import 'oauth_session.dart';
import '../../services/showrunner_data_service.dart';

typedef TwitchRuntimeRequestFactory =
    TwitchRequest Function({
      required String accessToken,
      required String clientId,
      required ProviderOperationScope scope,
    });

TwitchRequest createTwitchRuntimeRequest({
  required String accessToken,
  required String clientId,
  required ProviderOperationScope scope,
}) => JsonHttpTransport(
  baseUrl: 'https://api.twitch.tv',
  accessToken: accessToken,
  headers: {'Client-Id': clientId},
  operationScope: scope,
).request;

TwitchRequest createAuthenticatedTwitchRequest(
  ShowRunnerDataService data,
  ProviderOperationScope scope,
) {
  final session = createTwitchOAuthSession(data, scope);
  return (method, path, query, body) async {
    final current = await session.settings();
    return JsonHttpTransport(
      baseUrl: 'https://api.twitch.tv',
      operationScope: scope,
      accessTokenProvider: () => session.accessToken(expectedActor: current),
      headers: {'Client-Id': current['clientId'] as String? ?? ''},
    ).request(method, path, query, body);
  };
}
