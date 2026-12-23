import '../../registry/plugin_ui.dart';
import 'youtube_dashboard_card.dart';
import 'youtube_workspace.dart';

DartPluginUiContribution createYouTubePluginUi() =>
    DartFlutterPluginUiContribution(
      builder: (context, host) => YouTubeWorkspace(
        dataService: host.dataService,
        providerEvents: host.providerEvents,
        registryFuture: host.registryFuture,
      ),
    );

DartPluginDashboardContribution createYouTubeDashboardContribution() =>
    DartPluginDashboardContribution(
      id: 'youtube.live',
      title: 'YouTube',
      slot: DashboardCardSlot.main,
      order: 30,
      shownByDefault: false,
      builder: (context, host) => YouTubeDashboardCard(host: host),
    );
