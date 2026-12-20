import '../../../features/resources/editor_registry.dart';
import '../../../features/resources/workspace.dart';
import '../../registry/plugin_ui.dart';

DartPluginUiContribution createDashboardsPluginUi() =>
    DartFlutterPluginUiContribution(
      builder: (context, host) => ResourcesWorkspace(
        dataService: host.dataService,
        editorRegistry: createDefaultResourceEditorRegistry(),
        registryFuture: host.registryFuture,
        resourceType: 'Dashboard',
      ),
    );
