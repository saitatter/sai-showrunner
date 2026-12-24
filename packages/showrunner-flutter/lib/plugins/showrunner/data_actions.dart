import 'dart:math' as math;

import '../../domain/chat/safe_regex.dart';
import '../../runtime/expression.dart';
import '../../schema/data_input.dart';
import '../registry/plugin_contract.dart';

final _random = math.Random();

const _mathSchema = DartDataInputSchema(
  label: 'Math operation',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Operation',
      key: 'operation',
      kind: DartDataInputKind.enumeration,
      options: [
        'add',
        'subtract',
        'multiply',
        'divide',
        'modulo',
        'min',
        'max',
        'clamp',
        'round',
        'floor',
        'ceil',
        'abs',
      ],
      required: true,
      defaultValue: 'add',
    ),
    DartDataInputSchema(
      label: 'A',
      key: 'a',
      kind: DartDataInputKind.number,
      required: true,
      defaultValue: 0,
    ),
    DartDataInputSchema(
      label: 'B',
      key: 'b',
      kind: DartDataInputKind.number,
      defaultValue: 0,
    ),
    DartDataInputSchema(
      label: 'Min (clamp)',
      key: 'min',
      kind: DartDataInputKind.number,
    ),
    DartDataInputSchema(
      label: 'Max (clamp)',
      key: 'max',
      kind: DartDataInputKind.number,
    ),
  ],
);

const _stringOpSchema = DartDataInputSchema(
  label: 'String operation',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Operation',
      key: 'operation',
      kind: DartDataInputKind.enumeration,
      options: [
        'trim',
        'lower',
        'upper',
        'length',
        'split',
        'join',
        'replace',
        'substring',
        'regexMatch',
      ],
      required: true,
      defaultValue: 'trim',
    ),
    DartDataInputSchema(
      label: 'Text',
      key: 'text',
      kind: DartDataInputKind.multilineText,
      defaultValue: '',
    ),
    DartDataInputSchema(
      label: 'Pattern / Separator',
      key: 'pattern',
      kind: DartDataInputKind.text,
      defaultValue: '',
    ),
    DartDataInputSchema(
      label: 'Replacement',
      key: 'replacement',
      kind: DartDataInputKind.text,
      defaultValue: '',
    ),
    DartDataInputSchema(
      label: 'Start index',
      key: 'start',
      kind: DartDataInputKind.number,
      defaultValue: 0,
    ),
    DartDataInputSchema(
      label: 'End index',
      key: 'end',
      kind: DartDataInputKind.number,
    ),
  ],
);

const _listOpSchema = DartDataInputSchema(
  label: 'List operation',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Operation',
      key: 'operation',
      kind: DartDataInputKind.enumeration,
      options: ['length', 'getAt', 'randomItem', 'contains', 'append', 'slice'],
      required: true,
      defaultValue: 'length',
    ),
    DartDataInputSchema(
      label: 'Items',
      key: 'items',
      kind: DartDataInputKind.array,
      defaultValue: <Object?>[],
    ),
    DartDataInputSchema(
      label: 'Index / Start',
      key: 'index',
      kind: DartDataInputKind.number,
      defaultValue: 0,
    ),
    DartDataInputSchema(
      label: 'End',
      key: 'end',
      kind: DartDataInputKind.number,
    ),
    DartDataInputSchema(
      label: 'Value',
      key: 'value',
      kind: DartDataInputKind.text,
    ),
  ],
);

const _mathResult = DartDataInputSchema(
  label: 'Returns',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Value',
      key: 'value',
      kind: DartDataInputKind.number,
    ),
  ],
);

const _stringOpResult = DartDataInputSchema(
  label: 'Returns',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Value',
      key: 'value',
      kind: DartDataInputKind.text,
      graphEditor: DartGraphEditorHints(dataType: 'core.any'),
    ),
    DartDataInputSchema(
      label: 'Matched',
      key: 'matched',
      kind: DartDataInputKind.boolean,
    ),
    DartDataInputSchema(
      label: 'Groups',
      key: 'groups',
      kind: DartDataInputKind.array,
    ),
  ],
);

const _listOpResult = DartDataInputSchema(
  label: 'Returns',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Value',
      key: 'value',
      kind: DartDataInputKind.text,
      graphEditor: DartGraphEditorHints(dataType: 'core.any'),
    ),
    DartDataInputSchema(
      label: 'Found',
      key: 'found',
      kind: DartDataInputKind.boolean,
    ),
    DartDataInputSchema(
      label: 'Index',
      key: 'index',
      kind: DartDataInputKind.number,
    ),
  ],
);

List<DartActionContract> createShowRunnerDataActions() => [
  ActionSpec<RuntimeMap, RuntimeMap>(
    pluginId: const PluginId('ShowRunner'),
    actionId: const ActionId('math'),
    displayName: 'Math Operation',
    configSchema: _mathSchema,
    resultSchema: _mathResult,
    invoke: (config, _) async => _runMath(config),
  ),
  ActionSpec<RuntimeMap, RuntimeMap>(
    pluginId: const PluginId('ShowRunner'),
    actionId: const ActionId('stringOp'),
    displayName: 'Text Operation',
    configSchema: _stringOpSchema,
    resultSchema: _stringOpResult,
    invoke: (config, _) => _runStringOp(config),
  ),
  ActionSpec<RuntimeMap, RuntimeMap>(
    pluginId: const PluginId('ShowRunner'),
    actionId: const ActionId('listOp'),
    displayName: 'List Operation',
    configSchema: _listOpSchema,
    resultSchema: _listOpResult,
    invoke: (config, _) async => _runListOp(config),
  ),
];

double _num(Object? value, [double fallback = 0]) {
  final parsed = value is num ? value.toDouble() : double.tryParse('$value');
  if (parsed == null || !parsed.isFinite) return fallback;
  return parsed;
}

RuntimeMap _runMath(RuntimeMap config) {
  final op = '${config['operation'] ?? 'add'}'.trim();
  final a = _num(config['a']);
  final b = _num(config['b']);
  final double result;
  switch (op) {
    case 'add':
      result = a + b;
    case 'subtract':
      result = a - b;
    case 'multiply':
      result = a * b;
    case 'divide':
      if (b == 0) throw ArgumentError('Cannot divide by zero.');
      result = a / b;
    case 'modulo':
      if (b == 0) throw ArgumentError('Cannot modulo by zero.');
      result = a % b;
    case 'min':
      result = math.min(a, b);
    case 'max':
      result = math.max(a, b);
    case 'clamp':
      final lo = _num(config['min'], a);
      final hi = _num(config['max'], a);
      result = a.clamp(math.min(lo, hi), math.max(lo, hi)).toDouble();
    case 'round':
      result = a.roundToDouble();
    case 'floor':
      result = a.floorToDouble();
    case 'ceil':
      result = a.ceilToDouble();
    case 'abs':
      result = a.abs();
    default:
      throw ArgumentError('Unsupported math operation: $op');
  }
  if (!result.isFinite) {
    throw const FormatException('Math result must be finite.');
  }
  return {'value': wholeNumber(result), 'operation': op};
}

Future<RuntimeMap> _runStringOp(RuntimeMap config) async {
  final op = '${config['operation'] ?? 'trim'}'.trim();
  final rawText = config['text'];
  final text = rawText == null ? '' : '$rawText';
  final pattern = '${config['pattern'] ?? ''}';
  final replacement = '${config['replacement'] ?? ''}';
  switch (op) {
    case 'trim':
      return {'value': text.trim()};
    case 'lower':
      return {'value': text.toLowerCase()};
    case 'upper':
      return {'value': text.toUpperCase()};
    case 'length':
      return {'value': text.length};
    case 'split':
      return {'value': text.split(pattern)};
    case 'join':
      final items = rawText is List ? rawText.map((e) => '$e') : [text];
      return {'value': items.join(pattern)};
    case 'replace':
      return {'value': text.replaceAll(pattern, replacement)};
    case 'substring':
      final start = _num(config['start']).toInt().clamp(0, text.length);
      final rawEnd = config['end'];
      final end = rawEnd == null
          ? text.length
          : _num(
              rawEnd,
              text.length.toDouble(),
            ).toInt().clamp(start, text.length);
      return {'value': text.substring(start, end)};
    case 'regexMatch':
      final match = await findChatRegex(pattern, text);
      final rawGroups = match?['groups'] as List? ?? const [];
      return {
        'matched': match != null,
        'value': rawGroups.isNotEmpty ? (rawGroups.first ?? '') : '',
        'groups': rawGroups.length > 1
            ? rawGroups.sublist(1)
            : const <String?>[],
      };
    default:
      throw ArgumentError('Unsupported string operation: $op');
  }
}

RuntimeMap _runListOp(RuntimeMap config) {
  final op = '${config['operation'] ?? 'length'}'.trim();
  final raw = config['items'];
  final items = raw is List ? List<Object?>.from(raw) : <Object?>[];
  switch (op) {
    case 'length':
      return {'value': items.length};
    case 'getAt':
      final index = _num(config['index']).toInt();
      final inBounds = index >= 0 && index < items.length;
      return {'value': inBounds ? items[index] : null, 'found': inBounds};
    case 'randomItem':
      if (items.isEmpty) return {'value': null, 'found': false};
      final index = _random.nextInt(items.length);
      return {'value': items[index], 'index': index, 'found': true};
    case 'contains':
      return {'value': items.contains(config['value'])};
    case 'append':
      return {
        'value': [...items, config['value']],
      };
    case 'slice':
      final start = _num(config['index']).toInt().clamp(0, items.length);
      final rawEnd = config['end'];
      final end = rawEnd == null
          ? items.length
          : _num(
              rawEnd,
              items.length.toDouble(),
            ).toInt().clamp(start, items.length);
      return {'value': items.sublist(start, end)};
    default:
      throw ArgumentError('Unsupported list operation: $op');
  }
}
