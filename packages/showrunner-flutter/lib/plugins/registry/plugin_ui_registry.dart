import 'flutter_plugin_ui_contract.dart';
import 'plugin_dashboard_contract.dart';
import 'plugin_registry.dart';

export 'plugin_dashboard_contract.dart';

/// Flutter-owned contributions are attached to a host registry's lifetime.
/// The runtime registry has no dependency on Widget/BuildContext contracts.
final _stores = Expando<Map<PluginId, DartPluginUiContribution>>();
final _dashboardStores =
    Expando<Map<PluginId, List<DartPluginDashboardContribution>>>();

extension FlutterPluginRegistry on DartPluginRegistry {
  void registerUi(String pluginId, DartPluginUiContribution contribution) {
    if (isClosed) throw StateError('Plugin registry is closing.');
    final id = PluginId(pluginId);
    if (findPlugin(pluginId) == null) {
      throw ArgumentError('Cannot register UI for unknown plugin: $pluginId');
    }
    var store = _stores[this];
    if (store == null) {
      store = <PluginId, DartPluginUiContribution>{};
      final owned = store;
      addCloseCallback(() async => owned.clear());
      _stores[this] = store;
    }
    if (store.containsKey(id)) {
      throw ArgumentError('Plugin UI is registered more than once: $pluginId');
    }
    store[id] = contribution;
  }

  DartPluginUiContribution? uiFor(String pluginId) =>
      uiForId(PluginId(pluginId));
  DartPluginUiContribution? uiForId(PluginId pluginId) =>
      _stores[this]?[pluginId];

  void registerDashboardWidget(
    String pluginId,
    DartPluginDashboardContribution contribution,
  ) {
    if (isClosed) throw StateError('Plugin registry is closing.');
    final id = PluginId(pluginId);
    if (findPlugin(pluginId) == null) {
      throw ArgumentError(
        'Cannot register dashboard widget for unknown plugin: $pluginId',
      );
    }
    var store = _dashboardStores[this];
    if (store == null) {
      store = <PluginId, List<DartPluginDashboardContribution>>{};
      final owned = store;
      addCloseCallback(() async => owned.clear());
      _dashboardStores[this] = store;
    }
    final list = store.putIfAbsent(
      id,
      () => <DartPluginDashboardContribution>[],
    );
    if (list.any((existing) => existing.id == contribution.id)) {
      throw ArgumentError(
        'Dashboard widget ${contribution.id} is registered more than once for $pluginId',
      );
    }
    list.add(contribution);
  }

  /// Contributions with their owner, in default order within [slot].
  List<(PluginId, DartPluginDashboardContribution)> dashboardWidgetsForSlot(
    DashboardCardSlot slot,
  ) {
    final items = [
      for (final MapEntry(key: plugin, value: entries)
          in (_dashboardStores[this] ?? const {}).entries)
        for (final item in entries)
          if (item.slot == slot) (plugin, item),
    ];
    items.sort((a, b) => a.$2.order.compareTo(b.$2.order));
    return List.unmodifiable(items);
  }
}
