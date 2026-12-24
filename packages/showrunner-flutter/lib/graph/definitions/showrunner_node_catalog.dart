import 'package:sai_nodes_core/sai_nodes_core.dart';
import 'showrunner_graph_types.dart';

/// Shelves for the nodes the app itself provides. Integrations are listed by
/// plugin instead, so [of] returns null for their nodes.
enum AutomationNodeCategory {
  logic('Logic & loops', 0xff64b5f6),
  math('Math', 0xff5aa9ff),
  text('Text', 0xff7bd88f),
  lists('Lists', 0xff4dd0e1),
  conversion('Conversion', 0xfff5b942),
  variables('Variables', 0xffffa36b),
  time('Time', 0xffc58af9),
  automations('Automations & queues', 0xff9b7bff),
  subgraphs('Subgraphs', 0xfff472b6);

  const AutomationNodeCategory(this.label, this.color);
  final String label;
  final int color;

  static AutomationNodeCategory? of(String type) {
    final contract =
        decodeContractNodeType(type, 'action') ??
        decodeContractNodeType(type, 'trigger');
    return switch (contract) {
      ('variables', _) => variables,
      ('time', _) => time,
      ('random', 'random') => math,
      ('ShowRunner', 'math') => math,
      ('ShowRunner', 'stringOp') => text,
      ('ShowRunner', 'listOp') => lists,
      ('ShowRunner', final id) when id.startsWith('convert') => conversion,
      ('ShowRunner', _) => automations,
      (_, _) => null,
      null => switch (automationNodeKind(type)) {
        'unresolved' => null,
        'variable' => variables,
        'subgraphCall' || 'parameter' => subgraphs,
        _ => logic,
      },
    };
  }
}

/// Actions that repeat another one under a second id. Documents may use either,
/// but offering both would only show the same entry twice.
final hiddenNodeTypes = {
  for (final (plugin, action) in const [
    ('ShowRunner', 'cancelQueueItem'),
    ('obs', 'refreshBrowser'),
    ('obs', 'setBrowserURL'),
    ('os', 'launchProcess'),
    ('philips-hue', 'recallScene'),
    ('sound', 'speakTTS'),
    ('twinkly', 'movie'),
    ('twitch', 'annoucement'),
    ('variables', 'set'),
  ])
    actionNodeType(plugin, action),
};

/// One operation of a multi-purpose data action, offered as its own node.
final class DataOperation {
  const DataOperation(
    this.label,
    this.inputs,
    this.resultType, {
    this.outputs = const {},
    this.inputType,
  });
  final String label;

  /// Config keys the operation reads.
  final Set<String> inputs;
  final String resultType;

  /// Result keys besides `value`.
  final Set<String> outputs;

  /// Overrides the type of the first input.
  final String? inputType;
}

Map<String, DataOperation>? dataOperationsOf(String type) =>
    _operations[decodeContractNodeType(type, 'action')];

const _number = 'core.number',
    _string = 'core.string',
    _boolean = 'core.boolean',
    _array = 'core.array',
    _any = 'core.any';

const _operations = <(String, String), Map<String, DataOperation>>{
  ('ShowRunner', 'math'): {
    'add': DataOperation('Add', {'a', 'b'}, _number),
    'subtract': DataOperation('Subtract', {'a', 'b'}, _number),
    'multiply': DataOperation('Multiply', {'a', 'b'}, _number),
    'divide': DataOperation('Divide', {'a', 'b'}, _number),
    'modulo': DataOperation('Remainder', {'a', 'b'}, _number),
    'min': DataOperation('Minimum', {'a', 'b'}, _number),
    'max': DataOperation('Maximum', {'a', 'b'}, _number),
    'clamp': DataOperation('Clamp', {'a', 'min', 'max'}, _number),
    'round': DataOperation('Round', {'a'}, _number),
    'floor': DataOperation('Round down', {'a'}, _number),
    'ceil': DataOperation('Round up', {'a'}, _number),
    'abs': DataOperation('Absolute value', {'a'}, _number),
  },
  ('ShowRunner', 'stringOp'): {
    'trim': DataOperation('Trim text', {'text'}, _string),
    'lower': DataOperation('Lowercase', {'text'}, _string),
    'upper': DataOperation('Uppercase', {'text'}, _string),
    'length': DataOperation('Text length', {'text'}, _number),
    'split': DataOperation('Split text', {'text', 'pattern'}, _array),
    'join': DataOperation(
      'Join text',
      {'text', 'pattern'},
      _string,
      inputType: _any,
    ),
    'replace': DataOperation('Replace text', {
      'text',
      'pattern',
      'replacement',
    }, _string),
    'substring': DataOperation('Substring', {'text', 'start', 'end'}, _string),
    'regexMatch': DataOperation(
      'Match pattern',
      {'text', 'pattern'},
      _string,
      outputs: {'matched', 'groups'},
    ),
  },
  ('ShowRunner', 'listOp'): {
    'length': DataOperation('List length', {'items'}, _number),
    'getAt': DataOperation(
      'Get list item',
      {'items', 'index'},
      _any,
      outputs: {'found'},
    ),
    'randomItem': DataOperation(
      'Random list item',
      {'items'},
      _any,
      outputs: {'index', 'found'},
    ),
    'contains': DataOperation('List contains', {'items', 'value'}, _boolean),
    'append': DataOperation('Append to list', {'items', 'value'}, _array),
    'slice': DataOperation('Slice list', {'items', 'index', 'end'}, _array),
  },
};

/// Narrows a data action to its chosen operation: the card is named after it
/// and shows only what it reads and returns. Connected ports always stay.
final class DataOperationNodeDefinition implements NodeDefinition {
  DataOperationNodeDefinition(this._base, this._operations);
  final DeclarativeNodeDefinition _base;
  final Map<String, DataOperation> _operations;

  DataOperation? _operation(GraphNode node) => switch (node.data['config']) {
    {'operation': final String operation} => _operations[operation],
    _ => null,
  };

  @override
  String get type => _base.type;
  @override
  String label(NodeDefinitionContext context) =>
      _operation(context.node)?.label ?? _base.label(context);
  @override
  NodeVisualStyle style(NodeVisualContext context) => _base.style(context);
  @override
  NodeStructure resolve(NodeResolutionContext context) {
    final structure = _base.resolve(context);
    final node = context.node;
    final operation = _operation(node);
    if (operation == null) return structure;
    final connections = context.indexes.connectionIdsByPort;
    bool connected(String port) =>
        connections[PortRef(nodeId: node.id, portId: port)]?.isNotEmpty ??
        false;
    bool shown(ResolvedPort port) {
      if (connected(port.id)) return true;
      if (port.id.startsWith('config:')) {
        return operation.inputs.contains(port.id.substring(7));
      }
      if (port.id.startsWith('result:')) {
        final key = port.id.substring(7);
        return key == 'value' || operation.outputs.contains(key);
      }
      return port.id != 'result';
    }

    ResolvedPort typed(ResolvedPort port) {
      final type = port.id == 'result:value'
          ? operation.resultType
          : port.id == 'config:${operation.inputs.first}'
          ? operation.inputType
          : null;
      return type == null
          ? port
          : ResolvedPort(
              id: port.id,
              direction: port.direction,
              kind: port.kind,
              label: port.label,
              dataType: type,
              maxConnections: port.maxConnections,
              metadata: port.metadata,
            );
    }

    return NodeStructure(
      ports: structure.ports.where(shown).map(typed),
      fields: structure.fields.where(
        (field) =>
            field.dataPath.last == 'operation' ||
            operation.inputs.contains(field.dataPath.last),
      ),
      constraints: structure.constraints,
    );
  }
}
