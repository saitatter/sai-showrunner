import '../../../features/resources/editor_registry.dart';
import '../../../features/resources/workspace.dart';
import '../../registry/plugin_ui.dart';
import '../manifest.dart';

DartPluginUiContribution createStreamPlansPluginUi({
  required DartStreamPlanRuntime runtime,
}) => DartFlutterPluginUiContribution(
  builder: (context, host) => ResourcesWorkspace(
    dataService: host.dataService,
    editorRegistry: createDefaultResourceEditorRegistry(),
    registryFuture: host.registryFuture,
    streamPlanRuntime: runtime,
    resourceType: 'StreamPlan',
  ),
);
