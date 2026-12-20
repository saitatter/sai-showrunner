import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/persistence/plugin_data_store.dart';
import 'package:showrunner_flutter/plugins/external/external_plugin_protocol.dart';
import 'package:showrunner_flutter/plugins/external/external_plugin_proxy.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_host_context.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registration.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/runtime/expression.dart';

final class _LoopbackExternalTransport implements ExternalPluginTransport {
  final _events = StreamController<ExternalPluginTriggerEvent>.broadcast();
  ExternalPluginHostHandler? _hostHandler;
  bool closed = false;
  final List<String> methods = [];

  @override
  Stream<ExternalPluginTriggerEvent> get triggerEvents => _events.stream;

  @override
  void onHostRequest(ExternalPluginHostHandler handler) {
    _hostHandler = handler;
  }

  Future<Object?> callHost(String method, RuntimeMap params) =>
      _hostHandler!(method, params);

  void emitTrigger(String triggerId, RuntimeMap payload) {
    _events.add(
      ExternalPluginTriggerEvent(triggerId: triggerId, payload: payload),
    );
  }

  @override
  Future<RuntimeMap> request(
    String method,
    RuntimeMap params, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    methods.add(method);
    if (method == 'plugin.health') return {'healthy': true};
    if (method == 'action.invoke') {
      final config = Map<String, dynamic>.from(params['config'] as Map);
      return {'echo': config['message'], 'from': 'external'};
    }
    return {'ok': true};
  }

  @override
  Future<void> close() async {
    closed = true;
    await _events.close();
  }
}

void main() {
  test('ExternalPluginManifest rejects unsupported protocol versions', () {
    expect(
      () => ExternalPluginManifest.fromJson({
        'protocolVersion': 99,
        'pluginId': 'custom',
        'displayName': 'Custom',
        'version': '1.0.0',
      }),
      throwsFormatException,
    );
  });

  test(
    'ExternalPluginProxyModule bridges actions, triggers, health and scoped storage',
    () async {
      final manifest = ExternalPluginManifest.fromJson({
        'protocolVersion': externalPluginProtocolVersion,
        'pluginId': 'community_quotes',
        'displayName': 'Community Quotes',
        'version': '1.0.0',
        'permissions': ['storage'],
        'actions': [
          {
            'id': 'echoQuote',
            'displayName': 'Echo Quote',
            'configFields': [
              {
                'key': 'message',
                'label': 'Message',
                'kind': 'text',
                'required': true,
              },
            ],
          },
        ],
        'triggers': [
          {'id': 'quoteAdded', 'displayName': 'Quote Added'},
        ],
      });

      final transport = _LoopbackExternalTransport();
      final storage = InMemoryPluginDataStore();
      final proxy = ExternalPluginProxyModule(
        externalManifest: manifest,
        transport: transport,
      );
      final registry = DartPluginRegistry();
      registry.registerModules([
        PluginModuleRegistration(id: manifest.pluginId, module: proxy),
      ]);
      await registry.initialize(
        DartPluginHostContext(services: {'pluginDataStore': storage}),
      );
      await registry.start();

      final result = await registry.invokeAction(
        'community_quotes',
        'echoQuote',
        {'message': 'GG'},
        context: EvaluationContext(),
      );
      expect(result, {'echo': 'GG', 'from': 'external'});

      // Scoped host-mediated storage RPC
      await transport.callHost('storage.set', {'key': 'last', 'value': 'GG'});
      expect(await transport.callHost('storage.get', {'key': 'last'}), 'GG');
      expect(
        await transport.callHost('storage.increment', {
          'key': 'count',
          'delta': 2,
        }),
        2,
      );
      // Isolated from other plugins
      expect(
        await storage.forPlugin(const PluginId('other')).get('last'),
        isNull,
      );

      // Trigger event forwarding
      final received = <RuntimeMap>[];
      final trigger = proxy.manifest.triggers.single;
      final sub = trigger.listenFromRuntime().listen(received.add);
      addTearDown(sub.cancel);
      transport.emitTrigger('quoteAdded', {'text': 'Nice play!'});
      await Future<void>.delayed(Duration.zero);
      expect(received.single['text'], 'Nice play!');

      final health = await proxy.checkHealth();
      expect(health.status, DartPluginHealthStatus.ready);

      await registry.close();
      expect(transport.closed, isTrue);
      expect(transport.methods, contains('plugin.shutdown'));
    },
  );

  test(
    'ExternalPluginProxyModule denies storage RPC without storage permission',
    () async {
      final manifest = ExternalPluginManifest.fromJson({
        'protocolVersion': externalPluginProtocolVersion,
        'pluginId': 'unprivileged',
        'displayName': 'Unprivileged',
        'version': '1.0.0',
        'permissions': [],
      });
      final transport = _LoopbackExternalTransport();
      final proxy = ExternalPluginProxyModule(
        externalManifest: manifest,
        transport: transport,
      );
      await proxy.initialize(
        DartPluginHostContext(
          services: {'pluginDataStore': InMemoryPluginDataStore()},
        ),
      );
      await expectLater(
        transport.callHost('storage.get', {'key': 'secret'}),
        throwsStateError,
      );
      await proxy.stop();
    },
  );
}
