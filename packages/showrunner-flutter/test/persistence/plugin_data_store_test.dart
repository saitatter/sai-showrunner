import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/persistence/plugin_data_store.dart';
import 'package:showrunner_flutter/schema/identifiers.dart';

void main() {
  test(
    'scopes keys by plugin and namespace and persists across reopen',
    () async {
      final root = await Directory.systemTemp.createTemp('plugin-data-store-');
      addTearDown(() => root.delete(recursive: true));

      final store = SqlitePluginDataStore(root);
      final twitch = store.forPlugin(const PluginId('twitch'));
      final kick = store.forPlugin(const PluginId('kick'));

      await twitch.set('cursor', 'abc-123');
      await twitch.set('meta', {
        'count': 2,
        'tags': ['live', 'chat'],
      });
      await twitch.set('cursor', 'ns-value', namespace: 'webhooks');
      await kick.set('cursor', 'kick-999');

      expect(await twitch.get('cursor'), 'abc-123');
      expect(await twitch.get('cursor', namespace: 'webhooks'), 'ns-value');
      expect(await kick.get('cursor'), 'kick-999');
      expect(await twitch.listKeys(), ['cursor', 'meta']);
      expect(await twitch.getAll(), {
        'cursor': 'abc-123',
        'meta': {
          'count': 2,
          'tags': ['live', 'chat'],
        },
      });

      // Clearing twitch never affects kick.
      await twitch.clear(namespace: 'webhooks');
      expect(await twitch.get('cursor', namespace: 'webhooks'), isNull);
      expect(await twitch.get('cursor'), 'abc-123');
      expect(await kick.get('cursor'), 'kick-999');

      expect(await twitch.delete('meta'), isTrue);
      expect(await twitch.delete('meta'), isFalse);

      await store.close();

      final reopened = SqlitePluginDataStore(root);
      addTearDown(reopened.close);
      expect(
        await reopened.forPlugin(const PluginId('twitch')).get('cursor'),
        'abc-123',
      );
      expect(
        await reopened.forPlugin(const PluginId('twitch')).get('meta'),
        isNull,
      );
      expect(
        await reopened.forPlugin(const PluginId('kick')).get('cursor'),
        'kick-999',
      );
    },
  );

  test(
    'increments numeric values atomically under concurrency and rejects invalid inputs',
    () async {
      final root = await Directory.systemTemp.createTemp('plugin-data-inc-');
      addTearDown(() => root.delete(recursive: true));

      final store = SqlitePluginDataStore(root);
      addTearDown(store.close);
      final scoped = store.forPlugin(const PluginId('quotes'));

      await Future.wait([
        for (var i = 0; i < 25; i++) scoped.increment('total', 1),
      ]);
      expect(await scoped.get('total'), 25);

      await scoped.set('label', 'not-a-number');
      await expectLater(
        scoped.increment('label', 1),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        scoped.set('bad', double.nan),
        throwsA(isA<FormatException>()),
      );
      await expectLater(scoped.set('  ', 'x'), throwsA(isA<FormatException>()));
    },
  );

  test(
    'enforces owner marker when database is deleted after initialization',
    () async {
      final root = await Directory.systemTemp.createTemp('plugin-data-owner-');
      addTearDown(() => root.delete(recursive: true));

      final first = SqlitePluginDataStore(root);
      await first.forPlugin(const PluginId('obs')).set('scene', 'Intro');
      await first.close();

      await File('${root.path}/state/plugin-data.sqlite').delete();
      final second = SqlitePluginDataStore(root);
      addTearDown(second.close);
      await expectLater(
        second.forPlugin(const PluginId('obs')).get('scene'),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test(
    'in-memory plugin data store matches scoped isolation and increment contract',
    () async {
      final store = InMemoryPluginDataStore();
      final a = store.forPlugin(const PluginId('a'));
      final b = store.forPlugin(const PluginId('b'));

      await a.set('k', 1);
      await b.set('k', 2);
      expect(await a.increment('k', 4), 5);
      expect(await b.get('k'), 2);
      await a.clear();
      expect(await a.listKeys(), isEmpty);
      expect(await b.get('k'), 2);
      await store.close();
      await expectLater(b.get('k'), throwsStateError);
    },
  );
}
