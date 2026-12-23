import '../../../features/resources/editor_registry.dart';
import '../../../features/resources/workspace.dart';
import '../../../schema/resource.dart';
import '../../registry/plugin_ui.dart';
import '../manifest.dart';
import 'stream_plan_dashboard_card.dart';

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

DartPluginDashboardContribution createStreamPlanDashboardContribution({
  required DartStreamPlanRuntime runtime,
  Future<List<ResourceData>> Function()? plansLoader,
}) => DartPluginDashboardContribution(
  id: 'stream-plans.active',
  title: 'Stream Plan',
  slot: DashboardCardSlot.main,
  order: 20,
  builder: (context, host) => StreamPlanDashboardSection(
    host: host,
    runtime: runtime,
    plansLoader: plansLoader,
  ),
);
