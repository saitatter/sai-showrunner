import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import '../plugins/runtime/provider_operation_policy.dart';
import 'http_policy.dart';

final class OAuthTokenSet {
  const OAuthTokenSet({
    required this.accessToken,
    this.refreshToken,
    this.expiresAt,
  });

  final String accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;

  bool get isExpired =>
      accessToken.isEmpty ||
      (expiresAt != null && DateTime.now().isAfter(expiresAt!));
}

final class OAuthAuthorizationRequest {
  const OAuthAuthorizationRequest({
    required this.authorizationUrl,
    required this.state,
    this.codeVerifier,
  });

  final Uri authorizationUrl;
  final String state;
  final String? codeVerifier;
}

final class OAuthAuthorizationClient {
  const OAuthAuthorizationClient();

  OAuthAuthorizationRequest buildRequest({
    required String authorizationEndpoint,
    required String clientId,
    required String redirectUri,
    required String state,
    required List<String> scopes,
    String? codeVerifier,
  }) {
    return OAuthAuthorizationRequest(
      state: state,
      codeVerifier: codeVerifier,
      authorizationUrl: Uri.parse(authorizationEndpoint).replace(
        queryParameters: {
          'client_id': clientId,
          'redirect_uri': redirectUri,
          'response_type': 'code',
          'scope': scopes.join(' '),
          'state': state,
          'access_type': 'offline',
          'prompt': 'consent',
          if (codeVerifier != null) ...{
            'code_challenge': createOAuthCodeChallenge(codeVerifier),
            'code_challenge_method': 'S256',
          },
        },
      ),
    );
  }
}

String createOAuthState([Random? random]) {
  final source = random ?? Random.secure();
  final bytes = List<int>.generate(32, (_) => source.nextInt(256));
  return base64UrlEncode(bytes).replaceAll('=', '');
}

String createOAuthCodeVerifier([Random? random]) {
  final source = random ?? Random.secure();
  final bytes = List<int>.generate(64, (_) => source.nextInt(256));
  return base64UrlEncode(bytes).replaceAll('=', '');
}

String createOAuthCodeChallenge(String verifier) => base64UrlEncode(
  sha256.convert(utf8.encode(verifier)).bytes,
).replaceAll('=', '');

final class OAuthCallbackResult {
  const OAuthCallbackResult({required this.code, required this.state});

  final String code;
  final String state;
}

final class OAuthAuthorizationCancelledException implements Exception {
  const OAuthAuthorizationCancelledException();

  @override
  String toString() => 'OAuth authorization cancelled.';
}

final class OAuthAuthorizationFlow {
  const OAuthAuthorizationFlow({this.httpServerFactory = _bindLoopback});

  final Future<HttpServer> Function() httpServerFactory;

  Future<OAuthTokenSet> authorize({
    required OAuthAuthorizationRequest Function(Uri redirectUri) requestBuilder,
    required Future<void> Function(Uri authorizationUrl) openAuthorizationUrl,
    required OAuthTokenClient tokenClient,
    required String tokenEndpoint,
    required String clientId,
    String? clientSecret,
    String callbackPath = '/oauth/callback',
    String callbackHost = '127.0.0.1',
    Duration timeout = const Duration(minutes: 5),
    Future<void>? cancel,
  }) async {
    if (!const {'127.0.0.1', 'localhost'}.contains(callbackHost)) {
      throw ArgumentError('OAuth callbackHost must be a loopback hostname.');
    }
    final server = await httpServerFactory();
    var cancelled = false;
    if (cancel != null) {
      unawaited(
        cancel.whenComplete(() {
          cancelled = true;
          unawaited(server.close(force: true));
        }),
      );
    }
    final redirectUri = Uri(
      scheme: 'http',
      host: callbackHost,
      port: server.port,
      path: callbackPath,
    );
    try {
      final request = requestBuilder(redirectUri);
      final callback = _readCallback(
        server,
        request.state,
        callbackPath,
        timeout,
        isCancelled: () => cancelled,
      );
      // Observe both futures immediately: cancelling the listener while the
      // browser opener is pending must not leak a callback error to the zone.
      final results = await Future.wait<OAuthCallbackResult?>([
        callback,
        Future<void>.sync(
          () => openAuthorizationUrl(request.authorizationUrl),
        ).then<OAuthCallbackResult?>((_) => null),
      ], eagerError: true);
      if (cancelled) throw const OAuthAuthorizationCancelledException();
      final result = results.first!;
      return await tokenClient.exchangeCode(
        tokenEndpoint: tokenEndpoint,
        clientId: clientId,
        clientSecret: clientSecret,
        code: result.code,
        redirectUri: redirectUri.toString(),
        codeVerifier: request.codeVerifier,
      );
    } finally {
      await server.close(force: true);
    }
  }

  Future<OAuthCallbackResult> _readCallback(
    HttpServer server,
    String expectedState,
    String callbackPath,
    Duration timeout, {
    required bool Function() isCancelled,
  }) async {
    try {
      await for (final request in server.timeout(timeout)) {
        if (request.uri.path != callbackPath) {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
          continue;
        }
        final query = request.uri.queryParameters;
        final response = request.response;
        response.headers.contentType = ContentType.html;
        if (query['error'] != null) {
          response.statusCode = HttpStatus.badRequest;
          response.write('Authorization failed. You can close this window.');
          await response.close();
          throw StateError('OAuth authorization failed: ${query['error']}');
        }
        if (query['state'] != expectedState) {
          response.statusCode = HttpStatus.badRequest;
          response.write(
            'Authorization state did not match. You can close this window.',
          );
          await response.close();
          throw StateError('OAuth authorization state did not match.');
        }
        final code = query['code'];
        if (code == null || code.isEmpty) {
          response.statusCode = HttpStatus.badRequest;
          response.write(
            'Authorization code was missing. You can close this window.',
          );
          await response.close();
          throw const FormatException(
            'OAuth callback did not contain an authorization code.',
          );
        }
        response.write('Authorization complete. You can close this window.');
        await response.close();
        return OAuthCallbackResult(code: code, state: expectedState);
      }
      if (isCancelled()) throw const OAuthAuthorizationCancelledException();
      throw TimeoutException('OAuth authorization timed out.', timeout);
    } on TimeoutException {
      if (isCancelled()) throw const OAuthAuthorizationCancelledException();
      rethrow;
    }
  }
}

const twitchOAuthRedirectUrl = 'http://localhost:17563/oauth/callback';

/// OAuth implicit flow used by Twitch's public desktop application client.
///
/// Twitch returns the token in the URL fragment, which browsers deliberately
/// do not send to an HTTP server. The callback page therefore forwards the
/// fragment to the loopback server with a same-origin request.
final class OAuthImplicitAuthorizationFlow {
  const OAuthImplicitAuthorizationFlow({
    this.httpServerFactory = _bindTwitchLoopback,
  });

  final Future<HttpServer> Function() httpServerFactory;

  Future<OAuthTokenSet> authorize({
    required String authorizationEndpoint,
    required String clientId,
    required List<String> scopes,
    required Future<void> Function(Uri authorizationUrl) openAuthorizationUrl,
    Duration timeout = const Duration(minutes: 5),
    Future<void>? cancel,
  }) async {
    final server = await httpServerFactory();
    var cancelled = false;
    if (cancel != null) {
      unawaited(
        cancel.whenComplete(() {
          cancelled = true;
          unawaited(server.close(force: true));
        }),
      );
    }
    final redirectUri = Uri(
      scheme: 'http',
      host: Uri.parse(twitchOAuthRedirectUrl).host,
      port: server.port,
      path: '/oauth/callback',
    );
    final state = createOAuthState();
    final authorizationUrl = Uri.parse(authorizationEndpoint).replace(
      queryParameters: {
        'client_id': clientId,
        'redirect_uri': redirectUri.toString(),
        'response_type': 'token',
        'scope': scopes.join(' '),
        'state': state,
        'force_verify': 'true',
      },
    );
    try {
      final results = await Future.wait<OAuthTokenSet?>([
        _readCallback(server, state, timeout, isCancelled: () => cancelled),
        Future<void>.sync(
          () => openAuthorizationUrl(authorizationUrl),
        ).then<OAuthTokenSet?>((_) => null),
      ], eagerError: true);
      if (cancelled) throw const OAuthAuthorizationCancelledException();
      return results.first!;
    } finally {
      await server.close(force: true);
    }
  }

  Future<OAuthTokenSet> _readCallback(
    HttpServer server,
    String expectedState,
    Duration timeout, {
    required bool Function() isCancelled,
  }) async {
    try {
      await for (final request in server.timeout(timeout)) {
        if (request.uri.path != '/oauth/callback') {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
          continue;
        }
        final query = request.uri.queryParameters;
        final response = request.response;
        response.headers.contentType = ContentType.html;
        if (query.isEmpty) {
          response.write(_implicitCallbackPage);
          await response.close();
          continue;
        }
        if (query['error'] != null) {
          response.write('Authorization failed. You can close this window.');
          await response.close();
          throw StateError('OAuth authorization failed: ${query['error']}');
        }
        if (query['state'] != expectedState) {
          response.write(
            'Authorization state did not match. You can close this window.',
          );
          await response.close();
          throw StateError('OAuth authorization state did not match.');
        }
        final accessToken = query['access_token'];
        if (accessToken == null || accessToken.isEmpty) {
          response.write(
            'Authorization token was missing. You can close this window.',
          );
          await response.close();
          throw const FormatException(
            'OAuth callback did not contain an access token.',
          );
        }
        response.write('Authorization complete. You can close this window.');
        await response.close();
        final expiresIn = int.tryParse(query['expires_in'] ?? '');
        return OAuthTokenSet(
          accessToken: accessToken,
          expiresAt: expiresIn == null
              ? null
              : DateTime.now().add(Duration(seconds: expiresIn)),
        );
      }
      if (isCancelled()) throw const OAuthAuthorizationCancelledException();
      throw TimeoutException('OAuth authorization timed out.', timeout);
    } on TimeoutException {
      if (isCancelled()) throw const OAuthAuthorizationCancelledException();
      rethrow;
    }
  }
}

const _implicitCallbackPage = '''
<!doctype html>
<html><head><meta charset="utf-8"><title>ShowRunner Twitch sign-in</title></head>
<body>
<p>Completing Twitch authorization…</p>
<script>
const fragment = window.location.hash.substring(1);
if (fragment) {
  fetch(window.location.pathname + '?' + fragment)
    .then(() => document.body.innerHTML = '<p>Authorization complete. You can close this window.</p>')
    .catch(() => document.body.innerHTML = '<p>Authorization could not be delivered. You can close this window.</p>');
} else {
  document.body.innerHTML = '<p>No authorization response was received.</p>';
}
</script>
</body></html>
''';

final class OAuthTokenClient {
  const OAuthTokenClient({
    this.httpClientFactory = _defaultHttpClient,
    this.operationScope,
    this.timeout = const Duration(seconds: 20),
    this.maxResponseBytes = 65536,
  });

  final HttpClient Function() httpClientFactory;
  final ProviderOperationScope? operationScope;
  final Duration timeout;
  final int maxResponseBytes;
  static const maxAttempts = 3;

  Future<OAuthTokenSet> refresh({
    required String tokenEndpoint,
    required String clientId,
    String? clientSecret,
    required String refreshToken,
  }) async {
    final token = await _request(tokenEndpoint, {
      'client_id': clientId,
      'refresh_token': refreshToken,
      'grant_type': 'refresh_token',
      if (clientSecret != null && clientSecret.isNotEmpty)
        'client_secret': clientSecret,
    });
    return OAuthTokenSet(
      accessToken: token.accessToken,
      refreshToken: token.refreshToken ?? refreshToken,
      expiresAt: token.expiresAt,
    );
  }

  Future<OAuthTokenSet> exchangeCode({
    required String tokenEndpoint,
    required String clientId,
    String? clientSecret,
    required String code,
    required String redirectUri,
    String? codeVerifier,
  }) => _request(tokenEndpoint, {
    'client_id': clientId,
    'code': code,
    'redirect_uri': redirectUri,
    'grant_type': 'authorization_code',
    if (clientSecret != null && clientSecret.isNotEmpty)
      'client_secret': clientSecret,
    if (codeVerifier != null && codeVerifier.isNotEmpty)
      'code_verifier': codeVerifier,
  });

  Future<OAuthTokenSet> _request(
    String endpoint,
    Map<String, String> fields,
  ) async {
    if (timeout <= Duration.zero || maxResponseBytes < 1) {
      throw ArgumentError('Invalid OAuth request budget.');
    }
    operationScope?.requireOpen();
    final owned = ProviderOperationScope();
    final release = operationScope?.track(() => unawaited(owned.close()));
    try {
      return await _attempts(endpoint, fields, owned).timeout(
        timeout,
        onTimeout: () {
          unawaited(owned.close());
          throw TimeoutException('OAuth request timed out.', timeout);
        },
      );
    } finally {
      release?.call();
      await owned.close();
    }
  }

  Future<OAuthTokenSet> _attempts(
    String endpoint,
    Map<String, String> fields,
    ProviderOperationScope scope,
  ) async {
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      scope.requireOpen();
      final client = httpClientFactory();
      final release = scope.track(() => client.close(force: true));
      late int status;
      late String body;
      try {
        final request = await client.postUrl(Uri.parse(endpoint));
        scope.requireOpen();
        request.headers.contentType = ContentType(
          'application',
          'x-www-form-urlencoded',
          charset: 'utf-8',
        );
        request.write(Uri(queryParameters: fields).query);
        final response = await request.close();
        status = response.statusCode;
        body = await readHttpText(response, maxBytes: maxResponseBytes);
        scope.requireOpen();
      } finally {
        release();
        client.close(force: true);
      }
      if (status >= 200 && status < 300) {
        try {
          return _decodeTokenSet(body);
        } on FormatException {
          throw const FormatException('Invalid OAuth token response.');
        }
      }
      if (attempt < maxAttempts && status >= 500) {
        await scope.delay(Duration(milliseconds: 100 * (1 << (attempt - 1))));
        continue;
      }
      throw HttpException('OAuth token request failed ($status).');
    }
    throw StateError('OAuth token request failed.');
  }
}

final class OAuthTokenManager {
  OAuthTokenManager({required this.current, required this.refresh});

  OAuthTokenSet? current;
  final Future<OAuthTokenSet> Function(String refreshToken) refresh;
  Future<OAuthTokenSet?>? _refreshing;

  Future<String?> accessToken() async {
    final token = current;
    if (token == null || !token.isExpired || token.refreshToken == null) {
      return token?.accessToken;
    }
    _refreshing ??= refresh(token.refreshToken!);
    try {
      current = await _refreshing;
      return current?.accessToken;
    } finally {
      _refreshing = null;
    }
  }
}

HttpClient _defaultHttpClient() => HttpClient();

Future<void> openOAuthUrlInBrowser(Uri url) async {
  if (url.scheme != 'https' && url.scheme != 'http') {
    throw const FormatException('OAuth authorization requires an HTTP URL.');
  }
  if (Platform.isMacOS || Platform.isLinux) {
    final result = await Process.run(
      Platform.isMacOS ? '/usr/bin/open' : 'xdg-open',
      [url.toString()],
    );
    if (result.exitCode != 0) {
      throw StateError('Could not open the authorization page.');
    }
    return;
  }
  if (!Platform.isWindows) {
    throw UnsupportedError('Unsupported desktop platform.');
  }
  // Use the registered Windows URL handler. Explorer can silently ignore long
  // authorization URLs; a shell command with an unquoted URL drops '&' fields.
  final quotedUrl = url.toString().replaceAll("'", "''");
  final command = "Start-Process -FilePath '$quotedUrl'";
  final encoded = base64Encode([
    for (final unit in command.codeUnits) ...[unit & 0xff, unit >> 8],
  ]);
  final result = await Process.run('powershell.exe', [
    '-NoProfile',
    '-NonInteractive',
    '-EncodedCommand',
    encoded,
  ]);
  if (result.exitCode != 0) {
    throw StateError('Windows could not open the OAuth authorization page.');
  }
}

Future<HttpServer> _bindLoopback() =>
    HttpServer.bind(InternetAddress.loopbackIPv4, 0);

// Twitch requires an exact registered redirect, including a fixed port.
// localhost is the exception to its HTTPS requirement for development clients.
Future<HttpServer> _bindTwitchLoopback() => HttpServer.bind(
  InternetAddress.loopbackIPv4,
  Uri.parse(twitchOAuthRedirectUrl).port,
);

OAuthTokenSet _decodeTokenSet(String body) {
  final decoded = jsonDecode(body);
  if (decoded is! Map ||
      decoded['access_token'] is! String ||
      (decoded['access_token'] as String).trim().isEmpty ||
      (decoded['access_token'] as String).length > 16384) {
    throw const FormatException(
      'OAuth response did not contain an access token.',
    );
  }
  final refresh = decoded['refresh_token'];
  final expires = decoded['expires_in'];
  if ((refresh != null && (refresh is! String || refresh.length > 16384)) ||
      (expires != null &&
          (expires is! num ||
              !expires.isFinite ||
              expires < 0 ||
              expires > 2147483647 ||
              expires != expires.roundToDouble()))) {
    throw const FormatException('Invalid OAuth token fields.');
  }
  return OAuthTokenSet(
    accessToken: decoded['access_token'] as String,
    refreshToken: refresh as String?,
    expiresAt: expires == null
        ? null
        : DateTime.now().add(Duration(seconds: (expires as num).toInt())),
  );
}
