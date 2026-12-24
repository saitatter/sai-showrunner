import 'package:showrunner_flutter/plugins/registry/plugin_ui_registry.dart';
import '../../persistence/viewer_data_repository.dart';
import '../../services/plugin_event_hub.dart';
import '../../services/data_service.dart';
import '../registry/plugin_registry.dart';
import 'manifest.dart';
import 'runtime.dart';
import 'ui/plugin_ui.dart';

DartVariableRuntime createPluginVariableRuntime({
  required DataService dataService,
  required DartPluginRegistry registry,
}) => DartVariableRuntime(
  directory: dataService.storage.location('variables').directory,
  repository: dataService.storage.resource(const ResourceTypeId('Variable')),
  onChanged: (id, value) => registry.updateDynamicState('variables', id, value),
  onRemoved: (id) => registry.removeDynamicState('variables', id),
);

void registerConfiguredVariables(
  DartPluginRegistry registry, {
  required DartPluginEventHub? eventHub,
  required ViewerDataRepository variablesRepository,
  required DartVariableRuntime? variableRuntime,
  required DartVariableRuntime configuredVariableRuntime,
}) {
  registry.register(
    createVariablesPlugin(
      viewerDataRepository: variablesRepository,
      eventHub: eventHub,
      variableRuntime: configuredVariableRuntime,
    ),
    onStart: configuredVariableRuntime.load,
    onStop: variableRuntime == null ? configuredVariableRuntime.close : null,
  );
  registry.registerUi(
    'variables',
    createVariablesPluginUi(
      variableRuntime: configuredVariableRuntime,
      viewerDataRepository: variablesRepository,
    ),
  );
}

void registerDefaultVariables(
  DartPluginRegistry registry, {
  required DartPluginEventHub? eventHub,
  required ViewerDataRepository variablesRepository,
}) {
  registry.register(
    createVariablesPlugin(
      viewerDataRepository: variablesRepository,
      eventHub: eventHub,
    ),
  );
  registry.registerUi(
    'variables',
    createVariablesPluginUi(viewerDataRepository: variablesRepository),
  );
}
