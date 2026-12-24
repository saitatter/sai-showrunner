import 'dart:math' as math;

import '../../persistence/plugin_data_store.dart';
import '../../runtime/expression.dart';
import '../../schema/data_input.dart';
import '../../services/plugin_event_hub.dart';
import '../registry/plugin_contract.dart';

final _random = math.Random();
const _quotesNamespace = 'quotes';
const _metaNamespace = 'meta';

const _addQuoteSchema = DartDataInputSchema(
  label: 'Add quote',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Quote text',
      key: 'text',
      kind: DartDataInputKind.multilineText,
      required: true,
    ),
    DartDataInputSchema(
      label: 'Author / Added by',
      key: 'author',
      kind: DartDataInputKind.text,
    ),
    DartDataInputSchema(
      label: 'Category / Game',
      key: 'game',
      kind: DartDataInputKind.text,
    ),
  ],
);

const _quoteIdSchema = DartDataInputSchema(
  label: 'Quote ID',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Quote number',
      key: 'id',
      kind: DartDataInputKind.number,
      required: true,
    ),
  ],
);

const _emptyQuoteSchema = DartDataInputSchema(
  label: 'Quotes',
  kind: DartDataInputKind.object,
);

DartPluginManifest createQuotesPlugin({
  ScopedPluginDataStore? store,
  DartPluginEventHub? eventHub,
}) {
  final storage =
      store ?? InMemoryPluginDataStore().forPlugin(const PluginId('quotes'));
  return DartPluginManifest(
    id: const PluginId('quotes'),
    name: 'Quotes',
    actions: [
      ActionSpec<RuntimeMap, RuntimeMap>(
        pluginId: const PluginId('quotes'),
        actionId: const ActionId('addQuote'),
        displayName: 'Add Quote',
        configSchema: _addQuoteSchema,
        invoke: (config, context) async {
          final text = '${config['text'] ?? ''}'.trim();
          if (text.isEmpty) {
            throw ArgumentError.value(
              config['text'],
              'text',
              'Quote text is required.',
            );
          }
          final author = '${config['author'] ?? ''}'.trim();
          final nextId = (await storage.increment(
            'lastId',
            1,
            namespace: _metaNamespace,
          )).toInt();
          final quote = <String, dynamic>{
            'id': nextId,
            'text': text,
            // The editor stores an untouched field as an empty string.
            'author': author.isNotEmpty
                ? author
                : '${context.contextState['viewerName'] ?? ''}'.trim(),
            'game': '${config['game'] ?? ''}'.trim(),
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          };
          await storage.set('$nextId', quote, namespace: _quotesNamespace);
          eventHub?.emit('quoteAdded', quote);
          return quote;
        },
      ),
      ActionSpec<RuntimeMap, RuntimeMap>(
        pluginId: const PluginId('quotes'),
        actionId: const ActionId('getQuote'),
        displayName: 'Get Quote',
        configSchema: _quoteIdSchema,
        invoke: (config, _) async {
          final id = _parseQuoteId(config['id']);
          if (id == null) return {'found': false};
          final raw = await storage.get('$id', namespace: _quotesNamespace);
          if (raw is! Map) return {'id': id, 'found': false};
          return {'found': true, ...Map<String, dynamic>.from(raw)};
        },
      ),
      ActionSpec<RuntimeMap, RuntimeMap>(
        pluginId: const PluginId('quotes'),
        actionId: const ActionId('randomQuote'),
        displayName: 'Get Random Quote',
        configSchema: _emptyQuoteSchema,
        invoke: (_, _) async {
          final all = await storage.getAll(namespace: _quotesNamespace);
          if (all.isEmpty) return {'found': false};
          final keys = all.keys.toList();
          final chosen = all[keys[_random.nextInt(keys.length)]];
          if (chosen is! Map) return {'found': false};
          return {'found': true, ...Map<String, dynamic>.from(chosen)};
        },
      ),
      ActionSpec<RuntimeMap, RuntimeMap>(
        pluginId: const PluginId('quotes'),
        actionId: const ActionId('deleteQuote'),
        displayName: 'Delete Quote',
        configSchema: _quoteIdSchema,
        invoke: (config, _) async {
          final id = _parseQuoteId(config['id']);
          if (id == null) return {'deleted': false};
          final deleted = await storage.delete(
            '$id',
            namespace: _quotesNamespace,
          );
          return {'id': id, 'deleted': deleted};
        },
      ),
      ActionSpec<RuntimeMap, RuntimeMap>(
        pluginId: const PluginId('quotes'),
        actionId: const ActionId('listQuotes'),
        displayName: 'List Quotes',
        configSchema: _emptyQuoteSchema,
        invoke: (_, _) async {
          final all = await storage.getAll(namespace: _quotesNamespace);
          final quotes =
              [
                for (final value in all.values)
                  if (value is Map) Map<String, dynamic>.from(value),
              ]..sort(
                (a, b) =>
                    ((a['id'] as int?) ?? 0).compareTo((b['id'] as int?) ?? 0),
              );
          return {'quotes': quotes, 'count': quotes.length};
        },
      ),
    ],
    triggers: [
      TriggerSpec<RuntimeMap, RuntimeMap>(
        pluginId: const PluginId('quotes'),
        triggerId: const TriggerId('quoteAdded'),
        displayName: 'Quote Added',
        configSchema: _emptyQuoteSchema,
        listen: () => eventHub?.stream('quoteAdded') ?? const Stream.empty(),
      ),
    ],
  );
}

int? _parseQuoteId(Object? raw) {
  final parsed = raw is num ? raw.toInt() : int.tryParse('${raw ?? ''}'.trim());
  return parsed != null && parsed > 0 ? parsed : null;
}
