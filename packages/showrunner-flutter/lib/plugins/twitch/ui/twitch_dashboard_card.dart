import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../design_system/brand_icons.dart';
import '../../../design_system/dashboard_card.dart';
import '../../../design_system/workspace_notice.dart';
import '../../../schema/resource.dart';
import '../../../services/showrunner_data_service.dart';
import '../../registry/plugin_dashboard_contract.dart';
import '../../registry/plugin_registry.dart';
import '../../runtime/provider_event_workers.dart';
import '../account_runtime.dart';
import '../channel_runtime.dart';
import 'twitch_channel_view_controller.dart';

class TwitchDashboardSection extends StatefulWidget {
  const TwitchDashboardSection({
    super.key,
    required this.host,
    this.settingsLoader,
  });

  final DartPluginDashboardContext host;
  final Future<Map<String, dynamic>> Function()? settingsLoader;

  @override
  State<TwitchDashboardSection> createState() => _TwitchDashboardSectionState();
}

class _TwitchDashboardSectionState extends State<TwitchDashboardSection> {
  late Future<Map<String, dynamic>> _settingsFuture;
  late TwitchChannelViewController _channel;

  @override
  void initState() {
    super.initState();
    _installChannel();
    _settingsFuture = _loadSettings(autoRefresh: widget.settingsLoader == null);
  }

  Future<Map<String, dynamic>> _loadSettings({bool autoRefresh = false}) async {
    final settings =
        await (widget.settingsLoader?.call() ??
            loadTwitchChannelSettings(widget.host.dataService));
    if (autoRefresh &&
        mounted &&
        settings['accessToken']?.toString().trim().isNotEmpty == true) {
      unawaited(_channel.refresh());
    }
    return settings;
  }

  void _installChannel() {
    final service = TwitchChannelInfoService(
      dataService: widget.host.dataService,
    );
    _channel = TwitchChannelViewController(load: service.load);
  }

  @override
  void didUpdateWidget(covariant TwitchDashboardSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final refreshChanged =
        oldWidget.host.refreshRevision != widget.host.refreshRevision;
    if (oldWidget.host.dataService != widget.host.dataService ||
        oldWidget.settingsLoader != widget.settingsLoader ||
        refreshChanged) {
      _settingsFuture = _loadSettings(
        autoRefresh: refreshChanged || widget.settingsLoader == null,
      );
    }
    if (oldWidget.host.dataService.userDirectory.absolute.path !=
        widget.host.dataService.userDirectory.absolute.path) {
      _channel.dispose();
      _installChannel();
    }
  }

  @override
  void dispose() {
    _channel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: _settingsFuture,
    builder: (context, snapshot) {
      final settings = snapshot.data ?? const <String, dynamic>{};
      return ValueListenableBuilder<TwitchChannelView>(
        valueListenable: _channel,
        builder: (context, view, _) => TwitchDashboardCard(
          key: ValueKey(widget.host.dataService.userDirectory.absolute.path),
          settings: settings,
          dataService: widget.host.dataService,
          registryFuture: widget.host.registryFuture,
          snapshot: view.snapshot,
          error: view.failed
              ? 'Channel details could not be refreshed. Check the connection and retry.'
              : null,
          loading: view.loading,
          providerEvents: widget.host.providerEvents,
          onRefresh: _channel.refresh,
        ),
      );
    },
  );
}

class TwitchDashboardCard extends StatefulWidget {
  const TwitchDashboardCard({
    super.key,
    required this.settings,
    required this.dataService,
    required this.registryFuture,
    required this.snapshot,
    required this.error,
    required this.loading,
    required this.providerEvents,
    required this.onRefresh,
  });

  final Map<String, dynamic> settings;
  final ShowRunnerDataService dataService;
  final Future<DartPluginRegistry> registryFuture;
  final TwitchChannelSnapshot? snapshot;
  final Object? error;
  final bool loading;
  final ProviderEventRuntime providerEvents;
  final Future<void> Function() onRefresh;

  @override
  State<TwitchDashboardCard> createState() => _TwitchDashboardCardState();
}

class _TwitchDashboardCardState extends State<TwitchDashboardCard> {
  late final TwitchAccountAuthService _accountAuthService;
  late final TextEditingController _titleController;
  late final TextEditingController _categoryController;
  late final FocusNode _titleFocus;
  late final FocusNode _categoryFocus;
  Future<List<ResourceData?>>? _accountsFuture;
  final _tags = <String>[];
  String? _categoryId;
  String? _accountBusy;
  Object? _accountError;
  Object? _streamInfoError;
  bool _savingStreamInfo = false;

  @override
  void initState() {
    super.initState();
    _accountAuthService = TwitchAccountAuthService(
      dataService: widget.dataService,
    );
    _titleController = TextEditingController();
    _categoryController = TextEditingController();
    _titleFocus = FocusNode();
    _categoryFocus = FocusNode();
    _syncSnapshot(widget.snapshot);
    _reloadAccounts();
  }

  @override
  void didUpdateWidget(covariant TwitchDashboardCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snapshot != widget.snapshot) {
      _syncSnapshot(widget.snapshot);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _categoryController.dispose();
    _titleFocus.dispose();
    _categoryFocus.dispose();
    super.dispose();
  }

  void _syncSnapshot(TwitchChannelSnapshot? snapshot) {
    if (snapshot == null) return;
    if (!_titleFocus.hasFocus) {
      _titleController.text = snapshot.channelTitle;
    }
    if (!_categoryFocus.hasFocus) {
      _categoryController.text = snapshot.categoryName;
      _categoryId = snapshot.categoryId;
    }
    if (!_categoryFocus.hasFocus && snapshot.tags.isNotEmpty) {
      _tags
        ..clear()
        ..addAll(snapshot.tags);
    }
  }

  void _reloadAccounts() {
    final future = Future.wait([
      _accountAuthService.loadAccount('channel'),
      _accountAuthService.loadAccount('bot'),
    ]);
    if (mounted) {
      setState(() {
        _accountsFuture = future;
      });
    } else {
      _accountsFuture = future;
    }
  }

  bool _accountAuthenticated(ResourceData? account) {
    final config = account?.config ?? const <String, dynamic>{};
    return config['accessToken']?.toString().trim().isNotEmpty == true &&
        config['twitchId']?.toString().trim().isNotEmpty == true;
  }

  Future<void> _signIn(String accountId) async {
    setState(() {
      _accountBusy = accountId;
      _accountError = null;
    });
    try {
      await _accountAuthService.authorizeAccount(accountId);
      _reloadAccounts();
      if (accountId == 'channel') await widget.onRefresh();
    } catch (error) {
      if (mounted) setState(() => _accountError = error);
    } finally {
      if (mounted) setState(() => _accountBusy = null);
    }
  }

  Future<void> _saveStreamInfo() async {
    setState(() {
      _savingStreamInfo = true;
      _streamInfoError = null;
    });
    try {
      final settings = await loadTwitchChannelSettings(widget.dataService);
      final registry = await widget.registryFuture;
      await registry.invokeActionKey(
        const ActionKey(
          plugin: PluginId('twitch'),
          action: ActionId('setStreamInfo'),
        ),
        {
          'broadcasterId': settings['broadcasterId'],
          if (_titleController.text.trim().isNotEmpty)
            'title': _titleController.text.trim(),
          if (_categoryController.text.trim().isNotEmpty)
            'categoryId': _categoryId ?? _categoryController.text.trim(),
          if (_tags.isNotEmpty) 'tags': List<String>.from(_tags),
        },
      );
      await widget.onRefresh();
    } catch (error) {
      if (mounted) setState(() => _streamInfoError = error);
    } finally {
      if (mounted) setState(() => _savingStreamInfo = false);
    }
  }

  Future<void> _addTag() async {
    final controller = TextEditingController();
    try {
      final tag = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Add Twitch tag'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Tag'),
            onSubmitted: (value) => Navigator.of(context).pop(value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(controller.text),
              child: const Text('Add'),
            ),
          ],
        ),
      );
      final normalized = tag?.trim() ?? '';
      if (normalized.isNotEmpty && mounted && !_tags.contains(normalized)) {
        setState(() => _tags.add(normalized));
      }
    } finally {
      controller.dispose();
    }
  }

  bool _channelConfigured(ResourceData? account) =>
      _accountAuthenticated(account) ||
      (widget.settings['accessToken']?.toString().trim().isNotEmpty == true &&
          widget.settings['broadcasterId']?.toString().trim().isNotEmpty ==
              true);

  bool _botConfigured(ResourceData? account) =>
      _accountAuthenticated(account) ||
      widget.settings['moderatorId']?.toString().trim().isNotEmpty == true;

  @override
  Widget build(BuildContext context) => DashboardCard(
    iconWidget: const TwitchBrandIcon(size: 18),
    title: 'Twitch',
    child: FutureBuilder<List<ResourceData?>>(
      future: _accountsFuture,
      builder: (context, snapshot) {
        final accounts = snapshot.data ?? const <ResourceData?>[null, null];
        final channelConfigured = _channelConfigured(
          accounts.isNotEmpty ? accounts[0] : null,
        );
        final botConfigured = _botConfigured(
          accounts.length > 1 ? accounts[1] : null,
        );
        return LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 380;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_accountError != null)
                  WorkspaceNotice(
                    message:
                        'Twitch sign-in failed. Check the account connection and retry.',
                    icon: Icons.error_outline,
                    color: Theme.of(context).colorScheme.error,
                  ),
                if (!channelConfigured)
                  WorkspaceNotice(
                    stacked: narrow,
                    message: 'ShowRunner needs your Twitch account to run',
                    icon: Icons.cancel_outlined,
                    color: Theme.of(context).colorScheme.error,
                    action: _accountButton(
                      context,
                      accountId: 'channel',
                      label: 'Sign into Channel',
                    ),
                  ),
                if (!botConfigured)
                  WorkspaceNotice(
                    stacked: narrow,
                    message:
                        'ShowRunner needs a bot account to run. You can use a separate bot account or just sign into your channel again.',
                    icon: Icons.cancel_outlined,
                    color: Theme.of(context).colorScheme.error,
                    action: _accountButton(
                      context,
                      accountId: 'bot',
                      label: 'Sign into Bot',
                    ),
                  ),
                if (channelConfigured) _buildChannelStats(context),
                _buildStreamInfo(context, wide: constraints.maxWidth >= 560),
              ],
            );
          },
        );
      },
    ),
  );

  Widget _accountButton(
    BuildContext context, {
    required String accountId,
    required String label,
  }) {
    final busy = _accountBusy == accountId;
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: Theme.of(context).colorScheme.error,
        foregroundColor: Theme.of(context).colorScheme.onError,
      ),
      onPressed: busy ? null : () => _signIn(accountId),
      child: busy
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(label),
    );
  }

  Widget _buildChannelStats(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: DashboardStatItem(
            label: 'Channel',
            value: widget.snapshot?.broadcasterName.isNotEmpty == true
                ? widget.snapshot!.broadcasterName
                : 'Configured',
          ),
        ),
        Expanded(
          child: DashboardStatItem(
            label: widget.snapshot?.isLive == true ? 'LIVE' : 'Offline',
            value: widget.snapshot?.viewerCount?.toString() ?? '--',
          ),
        ),
        IconButton(
          tooltip: 'Refresh Twitch channel',
          onPressed: widget.loading ? null : () => widget.onRefresh(),
          icon: widget.loading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh),
        ),
      ],
    ),
  );

  /// The fields share a line when [wide].
  Widget _buildStreamInfo(BuildContext context, {required bool wide}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Flex(
        direction: wide ? Axis.horizontal : Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            flex: wide ? 3 : 0,
            child: TextField(
              controller: _titleController,
              focusNode: _titleFocus,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
          ),
          const SizedBox.square(dimension: 8),
          Flexible(
            flex: wide ? 2 : 0,
            child: TextField(
              controller: _categoryController,
              focusNode: _categoryFocus,
              decoration: const InputDecoration(labelText: 'Category'),
            ),
          ),
        ],
      ),
      if (_tags.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final tag in _tags)
              _TwitchTagChip(
                label: tag,
                onDeleted: () => setState(() => _tags.remove(tag)),
              ),
          ],
        ),
      ],
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: _addTag,
        icon: const Icon(Icons.add, size: 16),
        label: const Text('Add Tag'),
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton(
          onPressed: _savingStreamInfo ? null : _saveStreamInfo,
          child: _savingStreamInfo
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ),
      if (_streamInfoError != null)
        Text(
          'Failed to update Twitch info. Check permissions and retry.',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      if (widget.error != null)
        Text(
          'Channel refresh failed: ${widget.error}',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ListenableBuilder(
        listenable: widget.providerEvents,
        builder: (context, _) => Text(
          widget.providerEvents.twitchState.label,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ],
  );
}

class _TwitchTagChip extends StatefulWidget {
  const _TwitchTagChip({required this.label, required this.onDeleted});

  final String label;
  final VoidCallback onDeleted;

  @override
  State<_TwitchTagChip> createState() => _TwitchTagChipState();
}

class _TwitchTagChipState extends State<_TwitchTagChip> {
  bool _deleteHovered = false;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: const Color(0xff1e222e),
      borderRadius: BorderRadius.circular(4),
      border: Border.all(
        color: _deleteHovered
            ? const Color(0x88f87171)
            : const Color(0xff383e52),
      ),
    ),
    padding: const EdgeInsets.only(left: 10, right: 4, top: 4, bottom: 4),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.label,
          style: const TextStyle(color: Color(0xffe4e8f2), fontSize: 13),
        ),
        const SizedBox(width: 6),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _deleteHovered = true),
          onExit: (_) => setState(() => _deleteHovered = false),
          child: GestureDetector(
            onTap: widget.onDeleted,
            behavior: HitTestBehavior.opaque,
            child: Tooltip(
              message: 'Remove tag',
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 100),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: _deleteHovered
                      ? const Color(0x38ef4444)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.close,
                  size: 14,
                  color: _deleteHovered
                      ? const Color(0xfff87171)
                      : const Color(0xff9aa3ba),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
