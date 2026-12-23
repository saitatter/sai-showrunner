import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/persistence/plugin_data_store.dart';
import 'package:showrunner_flutter/plugins/quotes/manifest.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';

void main() {
  test('an empty author falls back to the viewer who triggered it', () async {
    final root = await Directory.systemTemp.createTemp('quotes-author-');
    addTearDown(() => root.delete(recursive: true));
    final db = SqlitePluginDataStore(root);
    addTearDown(db.close);
    final registry = DartPluginRegistry()
      ..register(
        createQuotesPlugin(store: db.forPlugin(const PluginId('quotes'))),
      );
    await registry.start();
    addTearDown(registry.close);

    Future<Object?> author(String configured) async =>
        ((await registry.invokeAction('quotes', 'addQuote', {
              'text': 'GG',
              'author': configured,
            }, context: EvaluationContext(contextState: {'viewerName': 'Ada'})))
            as RuntimeMap)['author'];

    expect(await author(' '), 'Ada');
    expect(await author('Sai'), 'Sai');
  });

  test(
    'Quotes plugin persists quotes in SQLite PluginDataStore and emits quoteAdded',
    () async {
      final root = await Directory.systemTemp.createTemp('quotes-plugin-');
      addTearDown(() => root.delete(recursive: true));

      final db = SqlitePluginDataStore(root);
      addTearDown(db.close);
      final hub = DartPluginEventHub();
      addTearDown(hub.dispose);

      final manifest = createQuotesPlugin(
        store: db.forPlugin(const PluginId('quotes')),
        eventHub: hub,
      );
      final registry = DartPluginRegistry()..register(manifest);
      await registry.start();
      addTearDown(registry.close);

      final events = <RuntimeMap>[];
      final sub = manifest.triggers.single.listenFromRuntime().listen(
        events.add,
      );
      addTearDown(sub.cancel);

      final first =
          await registry.invokeAction('quotes', 'addQuote', {
                'text': 'Ship it!',
                'author': 'Sai',
                'game': 'Coding',
              }, context: EvaluationContext())
              as RuntimeMap;
      final second =
          await registry.invokeAction('quotes', 'addQuote', {
                'text': 'GG WP',
                'author': 'Viewer',
              }, context: EvaluationContext())
              as RuntimeMap;
      await Future<void>.delayed(Duration.zero);

      expect(first['id'], 1);
      expect(second['id'], 2);
      expect(events, hasLength(2));

      final fetched =
          await registry.invokeAction('quotes', 'getQuote', {
                'id': 1,
              }, context: EvaluationContext())
              as RuntimeMap;
      expect(fetched['found'], isTrue);
      expect(fetched['text'], 'Ship it!');

      final random =
          await registry.invokeAction(
                'quotes',
                'randomQuote',
                {},
                context: EvaluationContext(),
              )
              as RuntimeMap;
      expect(random['found'], isTrue);
      expect(const {'Ship it!', 'GG WP'}, contains(random['text']));

      final listed =
          await registry.invokeAction(
                'quotes',
                'listQuotes',
                {},
                context: EvaluationContext(),
              )
              as RuntimeMap;
      expect(listed['count'], 2);

      final deleted =
          await registry.invokeAction('quotes', 'deleteQuote', {
                'id': 1,
              }, context: EvaluationContext())
              as RuntimeMap;
      expect(deleted, {'id': 1, 'deleted': true});
    },
  );
}
