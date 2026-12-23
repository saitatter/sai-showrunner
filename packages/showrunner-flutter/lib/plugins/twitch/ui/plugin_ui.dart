import '../../registry/plugin_ui.dart';
import 'twitch_dashboard_card.dart';
import 'twitch_workspace.dart';

DartPluginUiContribution createTwitchPluginUi() =>
    DartFlutterPluginUiContribution(
      builder: (context, host) => TwitchWorkspace(
        providerEvents: host.providerEvents,
        registryFuture: host.registryFuture,
        dataService: host.dataService,
      ),
    );

DartPluginDashboardContribution createTwitchDashboardContribution({
  Future<Map<String, dynamic>> Function()? settingsLoader,
}) => DartPluginDashboardContribution(
  id: 'twitch.channel',
  title: 'Twitch',
  slot: DashboardCardSlot.main,
  order: 10,
  builder: (context, host) =>
      TwitchDashboardSection(host: host, settingsLoader: settingsLoader),
);
