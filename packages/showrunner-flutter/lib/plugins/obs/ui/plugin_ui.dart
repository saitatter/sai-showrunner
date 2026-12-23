import '../../registry/plugin_ui.dart';
import 'obs_dashboard_card.dart';
import 'obs_workspace.dart';

DartPluginUiContribution createObsPluginUi() => DartFlutterPluginUiContribution(
  builder: (context, host) => ObsWorkspace(
    dataService: host.dataService,
    registryFuture: host.registryFuture,
  ),
);

DartPluginDashboardContribution createObsDashboardContribution() =>
    DartPluginDashboardContribution(
      id: 'obs.connections',
      title: 'OBS',
      slot: DashboardCardSlot.top,
      order: 10,
      builder: (context, host) => ObsDashboardSection(host: host),
    );
