import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/services/oauth_token.dart';
import 'package:showrunner_flutter/services/http_policy.dart';
import 'package:showrunner_flutter/plugins/runtime/provider_operation_policy.dart';

void main() {
  test('refresh closes its client on connection failure', () async {
    final client = _FailedConnection();
    await expectLater(
      OAuthTokenClient(httpClientFactory: () => client).refresh(
        tokenEndpoint: 'https://fixture.invalid/token',
        clientId: 'fixture',
        refreshToken: 'fixture',
      ),
      throwsA(isA<SocketException>()),
    );
    expect(client.closed, isTrue);
  });
  test(
    'token response is bounded and provider error bodies stay private',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        await request.drain<void>();
        request.response.statusCode = request.uri.path == '/error' ? 400 : 200;
        request.response.write('private-response-' * 100);
        await request.response.close();
      });
      Future<OAuthTokenSet> refresh(String path, {int max = 65536}) =>
          OAuthTokenClient(maxResponseBytes: max).refresh(
            tokenEndpoint: 'http://127.0.0.1:${server.port}$path',
            clientId: 'fixture',
            refreshToken: 'fixture',
          );
      await expectLater(
        refresh('/large', max: 100),
        throwsA(isA<HttpBodyLimitException>()),
      );
      await expectLater(
        refresh('/error'),
        throwsA(
          isA<HttpException>().having(
            (e) => e.message,
            'safe error',
            isNot(contains('private-response')),
          ),
        ),
      );
    },
  );
  test('deadline interrupts a stalled token exchange', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      await request.drain<void>();
    });
    await expectLater(
      OAuthTokenClient(timeout: const Duration(milliseconds: 50)).exchangeCode(
        tokenEndpoint: 'http://127.0.0.1:${server.port}/token',
        clientId: 'fixture',
        code: 'fixture',
        redirectUri: 'http://localhost/callback',
      ),
      throwsA(isA<TimeoutException>()),
    );
  });
  test('owner cancellation interrupts token I/O', () async {
    final scope = ProviderOperationScope();
    final entered = Completer<void>();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      await request.drain<void>();
      entered.complete();
    });
    final result = expectLater(
      OAuthTokenClient(operationScope: scope).refresh(
        tokenEndpoint: 'http://127.0.0.1:${server.port}/token',
        clientId: 'fixture',
        refreshToken: 'fixture',
      ),
      throwsA(
        anyOf(isA<SocketException>(), isA<HttpException>(), isA<StateError>()),
      ),
    );
    await entered.future;
    await scope.close();
    await result;
  });
  test(
    'refresh retains omitted refresh token and rejects malformed fields',
    () async {
      var payload = <String, Object?>{
        'access_token': 'fixture-access',
        'expires_in': 60,
      };
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        await request.drain<void>();
        request.response.write(jsonEncode(payload));
        await request.response.close();
      });
      Future<OAuthTokenSet> refresh() => const OAuthTokenClient().refresh(
        tokenEndpoint: 'http://127.0.0.1:${server.port}/token',
        clientId: 'fixture',
        refreshToken: 'original',
      );
      expect((await refresh()).refreshToken, 'original');
      for (final bad in ['', true, 10]) {
        payload = {'access_token': bad};
        await expectLater(refresh(), throwsFormatException);
      }
      payload = {'access_token': 'fixture', 'expires_in': -1};
      await expectLater(refresh(), throwsFormatException);
    },
  );
}

class _FailedConnection implements HttpClient {
  bool closed = false;
  @override
  Future<HttpClientRequest> postUrl(Uri uri) async =>
      throw const SocketException('Fixture failure');
  @override
  void close({bool force = false}) {
    closed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
