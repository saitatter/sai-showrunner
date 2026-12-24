import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/runtime/cancellation.dart';
import 'package:showrunner_flutter/plugins/http/manifest.dart';
import 'package:showrunner_flutter/plugins/http/contracts.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';

void main() {
  test('serializes concurrent starts and stop during startup', () async {
    final service = DartHttpEndpointService(port: 0);
    await Future.wait([service.start(), service.start()]);
    expect(service.boundPort, isNotNull);
    await service.stop();
    final starting = service.start();
    final stopping = service.stop();
    await Future.wait([starting, stopping]);
    expect(service.boundPort, isNull);
    await service.start();
    expect(service.boundPort, isNotNull);
    await service.stop();
  });

  for (final interruption in ['remove', 'stop', 'timeout']) {
    test(
      'does not resume obsolete HTTP dispatch after $interruption',
      () async {
        final service = DartHttpEndpointService(
          port: 0,
          requestTimeout: interruption == 'timeout'
              ? const Duration(milliseconds: 50)
              : const Duration(seconds: 3),
        );
        final entered = Completer<void>();
        final release = Completer<void>();
        final resumed = Completer<void>();
        var calls = 0;
        service.addRequestHandler((_) async {
          entered.complete();
          await release.future;
          resumed.complete();
          return false;
        });
        Future<bool> second(HttpRequest request) async {
          calls++;
          request.response.statusCode = HttpStatus.noContent;
          await request.response.close();
          return true;
        }

        service.addRequestHandler(second);
        await service.start();
        final client = HttpClient();
        try {
          final request = await client.getUrl(
            Uri.parse('http://127.0.0.1:${service.boundPort}/probe'),
          );
          final response = request.close();
          // Observe forced-close errors before stopping the server.
          final observed = response.then<int>((value) async {
            await value.drain<void>();
            return value.statusCode;
          }, onError: (Object _, StackTrace _) => -1);
          await entered.future;
          if (interruption == 'remove') {
            service.removeRequestHandler(second);
          } else if (interruption == 'stop') {
            await service.stop();
          } else {
            expect(await observed, HttpStatus.requestTimeout);
          }
          release.complete();
          await resumed.future;
          if (interruption == 'remove') {
            expect(await observed, HttpStatus.notFound);
          } else {
            await observed;
          }
          // Flush the dispatch continuation after its blocked handler resolves.
          await Future<void>.delayed(Duration.zero);
          expect(calls, 0);
        } finally {
          if (!release.isCompleted) release.complete();
          client.close(force: true);
          await service.stop();
        }
      },
    );
  }

  test(
    'LAN binding accepts local IP and machine hostname authorities',
    () async {
      final service = DartHttpEndpointService(host: '0.0.0.0', port: 0);
      service.addRequestHandler((request) async {
        request.response.statusCode = HttpStatus.noContent;
        await request.response.close();
        return true;
      });
      await service.start();
      final client = HttpClient();
      try {
        for (final host in [
          '127.0.0.1',
          'localhost',
          Platform.localHostname.toLowerCase(),
        ]) {
          final request = await client.getUrl(
            Uri.parse('http://127.0.0.1:${service.boundPort}/overlays/test'),
          );
          request.headers.set('Host', '$host:${service.boundPort}');
          request.headers.set('Origin', 'http://$host:${service.boundPort}');
          final response = await request.close();
          await response.drain<void>();
          expect(response.statusCode, HttpStatus.noContent, reason: host);
        }
        for (final headers in [
          {'Host': 'untrusted.invalid:${service.boundPort}'},
          {'Host': 'localhost:1'},
          {'Origin': 'null'},
          {'Origin': 'https://untrusted.invalid'},
          {'Sec-Fetch-Site': 'cross-site'},
        ]) {
          final request = await client.getUrl(
            Uri.parse('http://127.0.0.1:${service.boundPort}/overlays/test'),
          );
          headers.forEach(request.headers.set);
          final response = await request.close();
          await response.drain<void>();
          expect(response.statusCode, HttpStatus.forbidden, reason: '$headers');
        }
      } finally {
        client.close(force: true);
        await service.stop();
      }
    },
  );

  test(
    'rejects a forged same-origin Host before invoking HTTP handlers',
    () async {
      final service = DartHttpEndpointService(port: 0);
      var invoked = false;
      service.addRequestHandler((request) async {
        invoked = true;
        request.response.statusCode = HttpStatus.noContent;
        await request.response.close();
        return true;
      });
      await service.start();
      final client = HttpClient();
      try {
        final request = await client.getUrl(
          Uri.parse(
            'http://127.0.0.1:${service.boundPort}/overlays/probe/config',
          ),
        );
        request.headers.set('Host', 'untrusted.invalid:${service.boundPort}');
        request.headers.set(
          'Origin',
          'http://untrusted.invalid:${service.boundPort}',
        );
        final response = await request.close();
        await response.drain<void>();
        expect(response.statusCode, HttpStatus.forbidden);
        expect(invoked, isFalse);
      } finally {
        client.close(force: true);
        await service.stop();
      }
    },
  );

  group('HTTP request action', () {
    late HttpServer server;
    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        if (request.uri.path == '/hang') return;
        request.response
          ..statusCode = 404
          ..write('missing');
        await request.response.close();
      });
    });
    tearDown(() => server.close(force: true));
    Future<Object?> send(
      String path, {
      bool fail = false,
      DartCancellationToken? token,
    }) => createHttpPlugin().actions.single.invokeFromRuntime({
      'url': 'http://127.0.0.1:${server.port}$path',
      'failOnHttpError': fail,
    }, EvaluationContext(cancellationToken: token));

    test('cancellation aborts an unresponsive request', () async {
      final token = DartCancellationToken();
      final result = expectLater(
        send('/hang', token: token).timeout(const Duration(seconds: 3)),
        throwsA(isA<DartCancelledException>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      token.cancel();
      await result;
    });

    test('error statuses can stop the automation', () async {
      expect(await send('/missing'), {
        'status': 404,
        'ok': false,
        'body': 'missing',
        'data': 'missing',
      });
      await expectLater(
        send('/missing', fail: true),
        throwsA(isA<HttpException>()),
      );
    });
  });

  test('HTTP request action decodes a typed request contract', () {
    final config = createHttpPlugin().actions.single.decodeConfig({
      'url': 'https://example.test',
      'method': 'POST',
      'body': '{}',
    });
    expect(config, isA<HttpRequestConfig>());
    expect((config as HttpRequestConfig).method, 'POST');
    expect(config.body, '{}');
  });

  test(
    'HTTP endpoint trigger exposes route params, query, and JSON body',
    () async {
      final service = DartHttpEndpointService(port: 0);
      await service.start();
      final events = <Map<String, dynamic>>[];
      final subscription = service
          .register(
            const HttpEndpointConfig(method: 'POST', route: '/hooks/:id'),
          )
          .listen(events.add);
      final client = HttpClient();

      try {
        final request = await client.postUrl(
          Uri.parse(
            'http://127.0.0.1:${service.boundPort}/plugins/endpoints/hooks/42'
            '?source=test',
          ),
        );
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode({'message': 'hello'}));
        final response = await request.close();
        await response.drain<void>();

        expect(response.statusCode, HttpStatus.created);
        expect(events, hasLength(1));
        expect(events.single, {
          'method': 'POST',
          'route': '/hooks/:id',
          'params': {'id': '42'},
          'query': {'source': 'test'},
          'body': {'message': 'hello'},
        });
      } finally {
        client.close(force: true);
        await subscription.cancel();
        await service.stop();
      }
    },
  );

  test('HTTP endpoint trigger decodes a typed route configuration', () {
    final trigger = createHttpPlugin(
      eventHub: DartPluginEventHub(),
    ).triggers.single;
    expect(
      trigger.decodeConfig({'method': 'POST', 'route': '/hooks'}),
      isA<HttpEndpointConfig>(),
    );
  });

  test('unregistered HTTP endpoint returns not found', () async {
    final service = DartHttpEndpointService(port: 0);
    await service.start();
    final client = HttpClient();

    try {
      final request = await client.getUrl(
        Uri.parse(
          'http://127.0.0.1:${service.boundPort}/plugins/endpoints/missing',
        ),
      );
      final response = await request.close();
      await response.drain<void>();
      expect(response.statusCode, HttpStatus.notFound);
    } finally {
      client.close(force: true);
      await service.stop();
    }
  });

  test(
    'HTTP request appends query values without dropping duplicates',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final received = Completer<Uri>();
      server.listen((request) async {
        if (!received.isCompleted) received.complete(request.uri);
        request.response
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'ok': true}));
        await request.response.close();
      });

      final action = createHttpPlugin().actions.single;
      final result = await action.invokeFromRuntime({
        'url': 'http://127.0.0.1:${server.port}/request?tag=original',
        'query': 'tag=extra&tag=second&empty',
        'method': 'GET',
      }, EvaluationContext());

      expect(result, {
        'status': 200,
        'ok': true,
        'body': '{"ok":true}',
        'data': {'ok': true},
      });
      final uri = await received.future;
      expect(uri.path, '/request');
      expect(uri.queryParametersAll['tag'], ['original', 'extra', 'second']);
      expect(uri.queryParametersAll['empty'], ['']);
    },
  );

  test('HTTP request sends any language, also in the body of a GET', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final received = <(String, String?, String)>[];
    server.listen((request) async {
      received.add((
        request.method,
        request.headers.contentType?.toString(),
        await utf8.decodeStream(request),
      ));
      await request.response.close();
    });
    const body = 'Mulțumesc, șefu! 🎉';
    for (final (method, type) in [
      ('POST', 'text/plain'),
      ('GET', 'application/json'),
    ]) {
      await createHttpPlugin().actions.single.invokeFromRuntime({
        'url': 'http://127.0.0.1:${server.port}/',
        'method': method,
        'contentType': type,
        'body': body,
      }, EvaluationContext());
    }
    expect(received, [
      ('POST', 'text/plain; charset=utf-8', body),
      ('GET', 'application/json', body),
    ]);
  });
}
