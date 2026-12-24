import '../../schema/data_input.dart';
import '../../persistence/viewer_data_repository.dart';
import '../../runtime/expression.dart';
import '../../services/plugin_event_hub.dart';
import 'resources.dart';
import '../registry/plugin_contract.dart';
import 'contracts.dart';
import 'runtime.dart';

const _variableSchema = DartDataInputSchema(
  label: 'Variable',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Variable',
      key: 'variable',
      kind: DartDataInputKind.text,
      required: true,
    ),
    DartDataInputSchema(
      label: 'Value',
      key: 'value',
      kind: DartDataInputKind.multilineText,
    ),
  ],
);

const _providerField = DartDataInputSchema(
  label: 'Provider',
  key: 'provider',
  kind: DartDataInputKind.enumeration,
  options: ['', 'twitch', 'youtube', 'kick'],
);

const _viewerVariableSchema = DartDataInputSchema(
  label: 'Viewer variable',
  kind: DartDataInputKind.object,
  fields: [
    _providerField,
    DartDataInputSchema(
      label: 'Viewer',
      key: 'viewer',
      kind: DartDataInputKind.object,
      required: true,
      fields: [
        DartDataInputSchema(
          label: 'ID',
          key: 'id',
          kind: DartDataInputKind.text,
          required: true,
        ),
        DartDataInputSchema(
          label: 'Display name',
          key: 'displayName',
          kind: DartDataInputKind.text,
        ),
      ],
    ),
    DartDataInputSchema(
      label: 'Variable',
      key: 'variable',
      kind: DartDataInputKind.text,
      required: true,
    ),
    DartDataInputSchema(
      label: 'Value',
      key: 'value',
      kind: DartDataInputKind.multilineText,
    ),
  ],
);

const _viewerLookupSchema = DartDataInputSchema(
  label: 'Viewer variable lookup',
  kind: DartDataInputKind.object,
  fields: [
    _providerField,
    DartDataInputSchema(
      label: 'Viewer',
      key: 'viewer',
      kind: DartDataInputKind.object,
      required: true,
      fields: [
        DartDataInputSchema(
          label: 'ID',
          key: 'id',
          kind: DartDataInputKind.text,
          required: true,
        ),
        DartDataInputSchema(
          label: 'Display name',
          key: 'displayName',
          kind: DartDataInputKind.text,
        ),
      ],
    ),
    DartDataInputSchema(
      label: 'Variable',
      key: 'variable',
      kind: DartDataInputKind.text,
      required: true,
    ),
  ],
);

const _viewerOffsetSchema = DartDataInputSchema(
  label: 'Viewer variable offset',
  kind: DartDataInputKind.object,
  fields: [
    _providerField,
    DartDataInputSchema(
      label: 'Viewer',
      key: 'viewer',
      kind: DartDataInputKind.object,
      required: true,
      fields: [
        DartDataInputSchema(
          label: 'ID',
          key: 'id',
          kind: DartDataInputKind.text,
          required: true,
        ),
        DartDataInputSchema(
          label: 'Display name',
          key: 'displayName',
          kind: DartDataInputKind.text,
        ),
      ],
    ),
    DartDataInputSchema(
      label: 'Variable',
      key: 'variable',
      kind: DartDataInputKind.text,
      required: true,
    ),
    DartDataInputSchema(
      label: 'Offset',
      key: 'offset',
      kind: DartDataInputKind.number,
      required: true,
    ),
  ],
);

const _viewerDataChangedTriggerSchema = DartDataInputSchema(
  label: 'Viewer variable changed',
  kind: DartDataInputKind.object,
  fields: [
    _providerField,
    DartDataInputSchema(
      label: 'Variable',
      key: 'variable',
      kind: DartDataInputKind.text,
    ),
  ],
);

const _offsetVariableSchema = DartDataInputSchema(
  label: 'Variable offset',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Variable',
      key: 'variable',
      kind: DartDataInputKind.text,
      required: true,
    ),
    DartDataInputSchema(
      label: 'Offset',
      key: 'offset',
      kind: DartDataInputKind.number,
      required: true,
    ),
    DartDataInputSchema(
      label: 'Clamp',
      key: 'clamp',
      kind: DartDataInputKind.object,
      fields: [
        DartDataInputSchema(
          label: 'Minimum',
          key: 'min',
          kind: DartDataInputKind.number,
        ),
        DartDataInputSchema(
          label: 'Maximum',
          key: 'max',
          kind: DartDataInputKind.number,
        ),
      ],
    ),
  ],
);

const _variableResult = DartDataInputSchema(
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
      label: 'Variable',
      key: 'variable',
      kind: DartDataInputKind.text,
    ),
  ],
);

const _offsetVariableResult = DartDataInputSchema(
  label: 'Returns',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      label: 'Value',
      key: 'value',
      kind: DartDataInputKind.number,
    ),
    DartDataInputSchema(
      label: 'Variable',
      key: 'variable',
      kind: DartDataInputKind.text,
    ),
  ],
);

const _viewerVariableResult = DartDataInputSchema(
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
      label: 'Viewer',
      key: 'viewer',
      kind: DartDataInputKind.text,
    ),
    DartDataInputSchema(
      label: 'Provider',
      key: 'provider',
      kind: DartDataInputKind.text,
    ),
  ],
);

const _viewerLookupResult = DartDataInputSchema(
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
      label: 'Viewer',
      key: 'viewer',
      kind: DartDataInputKind.text,
    ),
    DartDataInputSchema(
      label: 'Provider',
      key: 'provider',
      kind: DartDataInputKind.text,
    ),
  ],
);

DartPluginManifest createVariablesPlugin({
  ViewerDataRepository? viewerDataRepository,
  DartPluginEventHub? eventHub,
  DartVariableRuntime? variableRuntime,
}) {
  final repository = viewerDataRepository ?? InMemoryViewerDataRepository();
  return DartPluginManifest(
    id: PluginId('variables'),
    name: 'Variables',
    resources: variablesResourceContracts,
    actions: [
      ActionSpec<VariableValueConfig, RuntimeMap>(
        pluginId: PluginId('variables'),
        actionId: ActionId('set'),
        displayName: 'Set Variable',
        resultSchema: _variableResult,
        configSchema: _variableSchema,
        configCodec: variableValueConfigCodec,
        invoke: (config, context) =>
            _setVariable(config, context, variableRuntime),
      ),
      ActionSpec<VariableOffsetConfig, RuntimeMap>(
        pluginId: PluginId('variables'),
        actionId: ActionId('offset'),
        displayName: 'Add to Variable',
        resultSchema: _offsetVariableResult,
        configSchema: _offsetVariableSchema,
        configCodec: variableOffsetConfigCodec,
        invoke: (config, context) =>
            _offsetVariable(config, context, variableRuntime),
      ),
      ActionSpec<VariableValueConfig, RuntimeMap>(
        pluginId: PluginId('variables'),
        actionId: ActionId('setVariable'),
        displayName: 'Set Variable',
        resultSchema: _variableResult,
        configSchema: _variableSchema,
        configCodec: variableValueConfigCodec,
        invoke: (config, context) =>
            _setVariable(config, context, variableRuntime),
      ),
      ActionSpec<VariableNameConfig, RuntimeMap>(
        pluginId: PluginId('variables'),
        actionId: ActionId('getVariable'),
        displayName: 'Get Variable',
        resultSchema: _variableResult,
        configSchema: const DartDataInputSchema(
          label: 'Variable',
          kind: DartDataInputKind.object,
          fields: [
            DartDataInputSchema(
              label: 'Variable',
              key: 'variable',
              kind: DartDataInputKind.text,
              required: true,
            ),
          ],
        ),
        configCodec: variableNameConfigCodec,
        invoke: (config, context) =>
            _getVariable(config, context, variableRuntime),
      ),
      ActionSpec<VariableNameConfig, RuntimeMap>(
        pluginId: PluginId('variables'),
        actionId: ActionId('resetVariable'),
        displayName: 'Reset Variable',
        resultSchema: _variableResult,
        configSchema: const DartDataInputSchema(
          label: 'Variable',
          kind: DartDataInputKind.object,
          fields: [
            DartDataInputSchema(
              label: 'Variable',
              key: 'variable',
              kind: DartDataInputKind.text,
              required: true,
            ),
          ],
        ),
        configCodec: variableNameConfigCodec,
        invoke: (config, context) =>
            _resetVariable(config, context, variableRuntime),
      ),
      ActionSpec<ViewerVariableValueConfig, RuntimeMap>(
        pluginId: PluginId('variables'),
        actionId: ActionId('setViewerVar'),
        displayName: 'Set Viewer Variable',
        resultSchema: _viewerVariableResult,
        configSchema: _viewerVariableSchema,
        configCodec: viewerVariableValueConfigCodec,
        invoke: (config, context) =>
            _setViewerVar(config, context, repository, eventHub),
      ),
      ActionSpec<ViewerVariableLookupConfig, RuntimeMap>(
        pluginId: PluginId('variables'),
        actionId: ActionId('getViewerVar'),
        displayName: 'Get Viewer Variable',
        resultSchema: _viewerLookupResult,
        configSchema: _viewerLookupSchema,
        configCodec: viewerVariableLookupConfigCodec,
        invoke: (config, context) => _getViewerVar(config, context, repository),
      ),
      ActionSpec<ViewerVariableOffsetConfig, RuntimeMap>(
        pluginId: PluginId('variables'),
        actionId: ActionId('offsetViewerVar'),
        displayName: 'Add to Viewer Variable',
        resultSchema: _viewerVariableResult,
        configSchema: _viewerOffsetSchema,
        configCodec: viewerVariableOffsetConfigCodec,
        invoke: (config, context) =>
            _offsetViewerVar(config, context, repository, eventHub),
      ),
    ],
    triggers: [
      TriggerSpec<ViewerVariableChangedTriggerConfig, RuntimeMap>(
        pluginId: PluginId('variables'),
        triggerId: TriggerId('viewerDataChanged'),
        displayName: 'Viewer Variable Changed',
        configSchema: _viewerDataChangedTriggerSchema,
        configCodec: viewerVariableChangedTriggerConfigCodec,
        listen: () => eventHub == null
            ? const Stream<RuntimeMap>.empty()
            : eventHub.stream('viewerDataChanged'),
        matches: (config, event) {
          final provider = config.provider.trim().toLowerCase();
          if (provider.isNotEmpty &&
              event['provider']?.toString().toLowerCase() != provider) {
            return false;
          }
          final variable = config.variable.trim();
          if (variable.isNotEmpty &&
              event['variable']?.toString() != variable) {
            return false;
          }
          return true;
        },
      ),
    ],
  );
}

Future<RuntimeMap> _resetVariable(
  VariableNameConfig config,
  EvaluationContext context,
  DartVariableRuntime? variableRuntime,
) async {
  final variable = config.variable;
  if (variableRuntime != null) {
    await variableRuntime.reload();
    final definition = variableRuntime.definitionOf(variable);
    if (definition == null) {
      return {'variable': variable, 'value': null, 'reset': false};
    }
    final reset = await variableRuntime.resetValue(variable);
    _setContextVariable(context, definition.id, reset);
    return {'variable': definition.id, 'value': reset, 'reset': true};
  }
  return {'variable': variable, 'value': null, 'reset': false};
}

Future<RuntimeMap> _setVariable(
  VariableValueConfig config,
  EvaluationContext context,
  DartVariableRuntime? variableRuntime,
) async {
  final variable = config.variable;
  final value = config.value;
  if (variableRuntime != null) {
    await variableRuntime.reload();
    final definition = variableRuntime.definitionOf(variable);
    if (definition == null) {
      return {'variable': variable, 'value': null, 'updated': false};
    }
    final updated = await variableRuntime.setValue(variable, value);
    _setContextVariable(context, definition.id, updated);
    return {'variable': definition.id, 'value': updated, 'updated': true};
  }
  if (variable.isNotEmpty) {
    _setContextVariable(context, variable, value);
  }
  return {'variable': variable, 'value': value};
}

Future<RuntimeMap> _getVariable(
  VariableNameConfig config,
  EvaluationContext context,
  DartVariableRuntime? variableRuntime,
) async {
  final variable = config.variable;
  if (variableRuntime != null) {
    await variableRuntime.reload();
    final definition = variableRuntime.definitionOf(variable);
    if (definition == null) return {'variable': variable, 'value': null};
    final value = definition.currentValue;
    _setContextVariable(context, definition.id, value);
    return {'variable': definition.id, 'value': value};
  }
  final value = _contextVariable(context, variable);
  return {'variable': variable, 'value': value};
}

Future<RuntimeMap> _offsetVariable(
  VariableOffsetConfig config,
  EvaluationContext context,
  DartVariableRuntime? variableRuntime,
) async {
  final variable = config.variable;
  if (variableRuntime != null) {
    await variableRuntime.reload();
    final definition = variableRuntime.definitionOf(variable);
    final offset = config.offset;
    if (definition == null || offset is! num) {
      return {
        'variable': variable,
        'value': definition?.currentValue,
        'updated': false,
      };
    }
    final updated = await variableRuntime.offsetValue(
      definition.id,
      offset,
      minimum: config.minimum,
      maximum: config.maximum,
    );
    _setContextVariable(context, definition.id, updated);
    return {'variable': definition.id, 'value': updated, 'updated': true};
  }
  final current = _contextVariable(context, variable);
  final offset = config.offset;
  if (variable.isEmpty || current is! num || offset is! num) {
    return {'variable': variable, 'value': current};
  }
  var value = current + offset;
  final minimum = config.minimum;
  final maximum = config.maximum;
  if (minimum != null && value < minimum) value = minimum;
  if (maximum != null && value > maximum) value = maximum;
  _setContextVariable(context, variable, value);
  return {'variable': variable, 'value': value};
}

dynamic _contextVariable(EvaluationContext context, String variable) {
  if (context.contextState.containsKey(variable)) {
    return context.contextState[variable];
  }
  final variables = context.contextState['variables'];
  if (variables is Map && variables.containsKey(variable)) {
    return variables[variable];
  }
  return context.locals[variable];
}

void _setContextVariable(
  EvaluationContext context,
  String variable,
  dynamic value,
) {
  context.contextState[variable] = value;
  final state = context.contextState['variables'];
  // Registry snapshots may expose an immutable map. The execution context
  // owns its updated values without mutating that shared snapshot.
  context.contextState['variables'] = <String, dynamic>{
    if (state is Map)
      for (final entry in state.entries) '${entry.key}': entry.value,
    variable: value,
  };
}

String _resolveViewerProvider(String configured, EvaluationContext context) {
  final explicit = configured.trim().toLowerCase();
  if (explicit.isNotEmpty) return explicit;
  final fromContext = context.contextState['platform']
      ?.toString()
      .trim()
      .toLowerCase();
  if (fromContext != null && fromContext.isNotEmpty) return fromContext;
  return 'twitch';
}

Future<RuntimeMap> _getViewerVar(
  ViewerVariableLookupConfig config,
  EvaluationContext context,
  ViewerDataRepository repository,
) async {
  final variable = _requiredConfigString(config.variable, 'variable');
  final provider = _resolveViewerProvider(config.provider, context);
  final row = await repository.loadViewer(provider, config.viewer);
  final value = row.values[variable];
  return {
    'provider': row.provider,
    'viewer': row.viewer.id,
    'variable': variable,
    'value': value,
    'found': row.values.containsKey(variable),
  };
}

Future<RuntimeMap> _setViewerVar(
  ViewerVariableValueConfig config,
  EvaluationContext context,
  ViewerDataRepository repository,
  DartPluginEventHub? eventHub,
) async {
  final variable = _requiredConfigString(config.variable, 'variable');
  final provider = _resolveViewerProvider(config.provider, context);
  final viewer = config.viewer;
  final row = await repository.setViewerValue(
    provider,
    viewer,
    variable,
    config.value,
  );
  eventHub?.emit('viewerDataChanged', {
    'provider': row.provider,
    'id': row.viewer.id,
    'displayName': row.viewer.displayName,
    'variable': variable,
    'value': row.values[variable],
    'values': row.values,
  });
  return {
    'provider': row.provider,
    'viewer': row.viewer.id,
    'variable': variable,
    'value': row.values[variable],
  };
}

Future<RuntimeMap> _offsetViewerVar(
  ViewerVariableOffsetConfig config,
  EvaluationContext context,
  ViewerDataRepository repository,
  DartPluginEventHub? eventHub,
) async {
  final variable = _requiredConfigString(config.variable, 'variable');
  final rawOffset = config.offset;
  if (rawOffset == null) {
    throw ArgumentError.value(
      rawOffset,
      'offset',
      'Viewer variable offsets must be numbers.',
    );
  }
  final provider = _resolveViewerProvider(config.provider, context);
  final viewer = config.viewer;
  final row = await repository.offsetViewerValue(
    provider,
    viewer,
    variable,
    rawOffset,
  );
  eventHub?.emit('viewerDataChanged', {
    'provider': row.provider,
    'id': row.viewer.id,
    'displayName': row.viewer.displayName,
    'variable': variable,
    'value': row.values[variable],
    'values': row.values,
  });
  return {
    'provider': row.provider,
    'viewer': row.viewer.id,
    'variable': variable,
    'value': row.values[variable],
  };
}

String _requiredConfigString(String rawValue, String key) {
  final value = rawValue.trim();
  if (value.isEmpty) throw ArgumentError.value(rawValue, key);
  return value;
}
