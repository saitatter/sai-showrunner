import 'twitch_chat_activity.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'twitch_reward_dialog.dart';

import '../../registry/plugin_registry.dart';
import '../../runtime/provider_event_workers.dart';
import '../../../runtime/expression.dart';
import '../../../services/showrunner_data_service.dart';
import '../../../schema/resource.dart';
import '../../../features/resources/duration_field.dart';
import '../channel_runtime.dart';
import '../channel_points.dart';
import '../account_runtime.dart';
import '../../../design_system/controls/controls.dart';

part 'twitch_workspace_sections.dart';

class TwitchWorkspace extends StatefulWidget {
  const TwitchWorkspace({
    super.key,
    required this.providerEvents,
    required this.registryFuture,
    required this.dataService,
  });

  final ProviderEventRuntime providerEvents;
  final Future<DartPluginRegistry> registryFuture;
  final ShowRunnerDataService dataService;

  @override
  State<TwitchWorkspace> createState() => _TwitchWorkspaceState();
}

class _TwitchWorkspaceState extends State<TwitchWorkspace> {
  late final TwitchChatActivityController _chatActivity;
  late Future<bool> _healthFuture;
  late final TextEditingController _messageController;
  late final TextEditingController _markerController;
  late final TextEditingController _viewerController;
  late final TextEditingController _reasonController;
  late final TextEditingController _streamTitleController;
  late final TextEditingController _categoryController;
  late final TextEditingController _tagsController;
  late final TextEditingController _predictionTitleController;
  late final TextEditingController _predictionOutcomesController;
  late final TextEditingController _pollTitleController;
  late final TextEditingController _pollChoicesController;
  late final TextEditingController _announcementController;
  late final TextEditingController _shoutoutController;
  late final TextEditingController _raidTargetController;
  late final TwitchChannelInfoService _channelInfoService;
  late final TwitchChannelPointService _channelPointService;
  late final TwitchAccountAuthService _accountAuthService;
  TwitchChannelSnapshot? _channelSnapshot;
  Future<List<ResourceData?>>? _accountsFuture;
  Future<List<TwitchChannelPointReward>>? _rewardsFuture;
  Object? _channelInfoError;
  bool _channelInfoLoading = true;
  int _timeoutSeconds = 60;
  int _adDuration = 30;
  int _predictionDuration = 30;
  int _pollDuration = 30;
  String _announcementColor = 'primary';
  Object? _error;
  Object? _accountError;
  String? _accountBusy;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _messageController = TextEditingController();
    _markerController = TextEditingController();
    _viewerController = TextEditingController();
    _reasonController = TextEditingController();
    _streamTitleController = TextEditingController();
    _categoryController = TextEditingController();
    _tagsController = TextEditingController();
    _predictionTitleController = TextEditingController();
    _predictionOutcomesController = TextEditingController();
    _pollTitleController = TextEditingController();
    _pollChoicesController = TextEditingController();
    _announcementController = TextEditingController();
    _shoutoutController = TextEditingController();
    _raidTargetController = TextEditingController();
    _channelInfoService = TwitchChannelInfoService(
      dataService: widget.dataService,
    );
    _channelPointService = TwitchChannelPointService(
      dataService: widget.dataService,
    );
    _accountAuthService = TwitchAccountAuthService(
      dataService: widget.dataService,
    );
    _reloadAccounts();
    unawaited(_refreshChannelInfo());
    _reloadRewards();
    _chatActivity = TwitchChatActivityController(
      widget.providerEvents.eventHub.stream('chat'),
    );
    _healthFuture = _loadHealth();
  }

  Future<bool> _loadHealth() => widget.registryFuture.then(
    (registry) => registry.checkHealthId(const PluginId('twitch')),
  );
  @override
  void didUpdateWidget(TwitchWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.registryFuture != widget.registryFuture) {
      _healthFuture = _loadHealth();
    }
    if (oldWidget.providerEvents != widget.providerEvents) {
      _chatActivity.configure(widget.providerEvents.eventHub.stream('chat'));
    }
  }

  @override
  void dispose() {
    _chatActivity.dispose();
    _messageController.dispose();
    _markerController.dispose();
    _viewerController.dispose();
    _reasonController.dispose();
    _streamTitleController.dispose();
    _categoryController.dispose();
    _tagsController.dispose();
    _predictionTitleController.dispose();
    _predictionOutcomesController.dispose();
    _pollTitleController.dispose();
    _pollChoicesController.dispose();
    _announcementController.dispose();
    _shoutoutController.dispose();
    _raidTargetController.dispose();
    super.dispose();
  }

  Future<void> _invoke(String actionId, RuntimeMap config) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final registry = await widget.registryFuture;
      final settings = await loadTwitchChannelSettings(widget.dataService);
      await registry.invokeActionKey(
        ActionKey(plugin: const PluginId('twitch'), action: ActionId(actionId)),
        {
          ...config,
          'broadcasterId': settings['broadcasterId'],
          'moderatorId': settings['moderatorId'],
        },
      );
    } catch (error) {
      _error = error;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _toggleTwitch(bool connect) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (connect) {
        await widget.providerEvents.startTwitch();
      } else {
        await widget.providerEvents.stopTwitch();
      }
    } catch (error) {
      _error = error;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _refreshChannelInfo() async {
    if (mounted) {
      setState(() {
        _channelInfoLoading = true;
        _channelInfoError = null;
      });
    }
    try {
      final snapshot = await _channelInfoService.load();
      if (mounted) setState(() => _channelSnapshot = snapshot);
    } catch (error) {
      if (mounted) setState(() => _channelInfoError = error);
    } finally {
      if (mounted) setState(() => _channelInfoLoading = false);
    }
  }

  void _reloadRewards() {
    _rewardsFuture = _channelPointService.list();
    if (mounted) setState(() {});
  }

  void _reloadAccounts() {
    _accountsFuture = Future.wait([
      _accountAuthService.loadAccount('channel'),
      _accountAuthService.loadAccount('bot'),
    ]);
    if (mounted) setState(() {});
  }

  Future<void> _signInAccount(String accountId) async {
    setState(() {
      _accountBusy = accountId;
      _accountError = null;
    });
    try {
      await _accountAuthService.authorizeAccount(accountId);
      _reloadAccounts();
    } catch (error) {
      if (mounted) setState(() => _accountError = error);
    } finally {
      if (mounted) setState(() => _accountBusy = null);
    }
  }

  Future<void> _createReward() async {
    final draft = await showDialog<TwitchChannelPointRewardDraft>(
      context: context,
      builder: (context) => const TwitchChannelPointRewardDialog(),
    );
    if (draft == null || !mounted) return;
    await _runRewardOperation(() => _channelPointService.create(draft));
  }

  Future<void> _editReward(TwitchChannelPointReward reward) async {
    final draft = await showDialog<TwitchChannelPointRewardDraft>(
      context: context,
      builder: (context) => TwitchChannelPointRewardDialog(reward: reward),
    );
    if (draft == null || !mounted) return;
    await _runRewardOperation(
      () => _channelPointService.update(reward.id, draft),
    );
  }

  Future<void> _deleteReward(TwitchChannelPointReward reward) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete channel point reward?'),
        content: Text('Delete “${reward.title}” from Twitch?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runRewardOperation(() => _channelPointService.delete(reward.id));
  }

  Future<void> _runRewardOperation(Future<Object?> Function() operation) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await operation();
      _reloadRewards();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.providerEvents,
    builder: (context, _) => ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Twitch', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('EventSub connection and chat activity.'),
        const SizedBox(height: 24),
        _buildAccountSection(context),
        const SizedBox(height: 16),
        FutureBuilder<bool>(
          future: _healthFuture,
          builder: (context, snapshot) {
            final state = widget.providerEvents.twitchState;
            final running = state == ProviderWorkerState.running;
            final reconnecting = state == ProviderWorkerState.reconnecting;
            final statusIcon = switch (state) {
              ProviderWorkerState.starting => Icons.sync,
              ProviderWorkerState.running => Icons.check_circle,
              ProviderWorkerState.reconnecting => Icons.sync_problem,
              ProviderWorkerState.error => Icons.error_outline,
              ProviderWorkerState.stopped => Icons.pause_circle,
            };
            final statusColor = switch (state) {
              ProviderWorkerState.running => Colors.green,
              ProviderWorkerState.reconnecting => Colors.orange,
              ProviderWorkerState.error => Theme.of(context).colorScheme.error,
              _ => null,
            };
            final statusText = switch (state) {
              ProviderWorkerState.starting => 'Starting EventSub connection...',
              ProviderWorkerState.running => 'Running',
              ProviderWorkerState.reconnecting =>
                'Reconnecting (attempt ${widget.providerEvents.twitchReconnectAttempts})',
              ProviderWorkerState.error =>
                'Error: ${widget.providerEvents.twitchLastError ?? 'Connection failed.'}',
              ProviderWorkerState.stopped =>
                snapshot.hasError
                    ? 'Not configured: ${snapshot.error}'
                    : 'Stopped or not configured.',
            };
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(statusIcon, color: statusColor),
                      title: const Text('EventSub'),
                      subtitle: Text(statusText),
                    ),
                    if (widget
                        .providerEvents
                        .twitchSubscriptionErrors
                        .isNotEmpty)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: const Icon(
                          Icons.warning_amber,
                          color: Colors.orange,
                        ),
                        title: const Text('Some event types are unavailable'),
                        subtitle: Text(
                          widget.providerEvents.twitchSubscriptionErrors.join(
                            '\n',
                          ),
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed:
                            _busy || state == ProviderWorkerState.starting
                            ? null
                            : reconnecting
                            ? null
                            : running
                            ? () => _toggleTwitch(false)
                            : () => _toggleTwitch(true),
                        icon: Icon(
                          running
                              ? Icons.stop_circle_outlined
                              : Icons.play_circle_outline,
                        ),
                        label: Text(
                          running
                              ? 'Disconnect EventSub'
                              : reconnecting
                              ? 'Reconnecting EventSub'
                              : state == ProviderWorkerState.starting
                              ? 'Starting EventSub'
                              : 'Connect EventSub',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _buildChannelSnapshot(context),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _buildChannelPointRewards(context),
          ),
        ),
        TwitchChatSummary(activity: _chatActivity),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Channel controls',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _messageController,
                  decoration: const InputDecoration(labelText: 'Chat message'),
                  onChanged: (_) => setState(() {}),
                ),
                FilledButton.icon(
                  onPressed: _busy || _messageController.text.trim().isEmpty
                      ? null
                      : () => _invoke('chat', {
                          'message': _messageController.text.trim(),
                        }),
                  icon: const Icon(Icons.send),
                  label: const Text('Send chat'),
                ),
                TextField(
                  controller: _markerController,
                  decoration: const InputDecoration(
                    labelText: 'Marker comment',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                OutlinedButton.icon(
                  onPressed: _busy || _markerController.text.trim().isEmpty
                      ? null
                      : () => _invoke('streamMarker', {
                          'markerName': _markerController.text.trim(),
                        }),
                  icon: const Icon(Icons.flag_outlined),
                  label: const Text('Place marker'),
                ),
                TextField(
                  controller: _viewerController,
                  decoration: const InputDecoration(labelText: 'Viewer ID'),
                  onChanged: (_) => setState(() {}),
                ),
                DurationValueField(
                  label: 'Timeout duration',
                  initialSeconds: _timeoutSeconds,
                  onChanged: (seconds) =>
                      setState(() => _timeoutSeconds = seconds),
                ),
                TextField(
                  controller: _reasonController,
                  decoration: const InputDecoration(labelText: 'Reason'),
                  onChanged: (_) => setState(() {}),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _busy || _viewerController.text.trim().isEmpty
                          ? null
                          : () => _invoke('timeout', {
                              'viewerId': _viewerController.text.trim(),
                              'duration': _timeoutSeconds,
                              if (_reasonController.text.trim().isNotEmpty)
                                'reason': _reasonController.text.trim(),
                            }),
                      icon: const Icon(Icons.timer_outlined),
                      label: const Text('Timeout'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy || _viewerController.text.trim().isEmpty
                          ? null
                          : () => _invoke('ban', {
                              'viewerId': _viewerController.text.trim(),
                              if (_reasonController.text.trim().isNotEmpty)
                                'reason': _reasonController.text.trim(),
                            }),
                      icon: const Icon(Icons.block),
                      label: const Text('Ban'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy || _viewerController.text.trim().isEmpty
                          ? null
                          : () => _invoke('unban', {
                              'viewerId': _viewerController.text.trim(),
                            }),
                      icon: const Icon(Icons.lock_open_outlined),
                      label: const Text('Unban'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Stream controls',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _streamTitleController,
                  decoration: const InputDecoration(labelText: 'Stream title'),
                  onChanged: (_) => setState(() {}),
                ),
                TextField(
                  controller: _categoryController,
                  decoration: const InputDecoration(labelText: 'Category ID'),
                  onChanged: (_) => setState(() {}),
                ),
                TextField(
                  controller: _tagsController,
                  decoration: const InputDecoration(labelText: 'Tags'),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed:
                          _busy ||
                              (_streamTitleController.text.trim().isEmpty &&
                                  _categoryController.text.trim().isEmpty &&
                                  _tagsController.text.trim().isEmpty)
                          ? null
                          : () => _invoke('setStreamInfo', {
                              if (_streamTitleController.text.trim().isNotEmpty)
                                'title': _streamTitleController.text.trim(),
                              if (_categoryController.text.trim().isNotEmpty)
                                'categoryId': _categoryController.text.trim(),
                              if (_tagsController.text.trim().isNotEmpty)
                                'tags': _commaSeparated(_tagsController.text),
                            }),
                      icon: const Icon(Icons.edit_note),
                      label: const Text('Update stream info'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _invoke('createClip', const {}),
                      icon: const Icon(Icons.content_cut),
                      label: const Text('Create clip'),
                    ),
                    SizedBox(
                      width: 180,
                      child: SrDropdownField<int>(
                        initialValue: _adDuration,
                        decoration: const InputDecoration(
                          labelText: 'Ad duration',
                        ),
                        items: [30, 60, 90, 120, 150, 180]
                            .map(
                              (seconds) => DropdownMenuItem(
                                value: seconds,
                                child: Text('$seconds seconds'),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _adDuration = value);
                          }
                        },
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _invoke('runAd', {'duration': _adDuration}),
                      icon: const Icon(Icons.ads_click),
                      label: const Text('Run ad'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _invoke('snoozeAds', const {}),
                      icon: const Icon(Icons.notifications_off_outlined),
                      label: const Text('Snooze ads'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Polls and predictions',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _predictionTitleController,
                  decoration: const InputDecoration(
                    labelText: 'Prediction title',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                TextField(
                  controller: _predictionOutcomesController,
                  decoration: const InputDecoration(
                    labelText: 'Prediction outcomes',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                DurationValueField(
                  label: 'Prediction duration',
                  initialSeconds: _predictionDuration,
                  onChanged: (seconds) =>
                      setState(() => _predictionDuration = seconds),
                ),
                OutlinedButton.icon(
                  onPressed:
                      _busy ||
                          _predictionTitleController.text.trim().isEmpty ||
                          _commaSeparated(
                                _predictionOutcomesController.text,
                              ).length <
                              2
                      ? null
                      : () => _invoke('createPrediction', {
                          'title': _predictionTitleController.text.trim(),
                          'duration': _predictionDuration,
                          'outcomes': _commaSeparated(
                            _predictionOutcomesController.text,
                          ),
                        }),
                  icon: const Icon(Icons.casino_outlined),
                  label: const Text('Create prediction'),
                ),
                const Divider(height: 24),
                TextField(
                  controller: _pollTitleController,
                  decoration: const InputDecoration(labelText: 'Poll title'),
                  onChanged: (_) => setState(() {}),
                ),
                TextField(
                  controller: _pollChoicesController,
                  decoration: const InputDecoration(labelText: 'Poll choices'),
                  onChanged: (_) => setState(() {}),
                ),
                DurationValueField(
                  label: 'Poll duration',
                  initialSeconds: _pollDuration,
                  onChanged: (seconds) =>
                      setState(() => _pollDuration = seconds),
                ),
                OutlinedButton.icon(
                  onPressed:
                      _busy ||
                          _pollTitleController.text.trim().isEmpty ||
                          _commaSeparated(_pollChoicesController.text).length <
                              2
                      ? null
                      : () => _invoke('createPoll', {
                          'title': _pollTitleController.text.trim(),
                          'duration': _pollDuration,
                          'choices': _commaSeparated(
                            _pollChoicesController.text,
                          ),
                        }),
                  icon: const Icon(Icons.poll_outlined),
                  label: const Text('Create poll'),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Community actions',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _announcementController,
                  decoration: const InputDecoration(labelText: 'Announcement'),
                  onChanged: (_) => setState(() {}),
                ),
                SrDropdownField<String>(
                  initialValue: _announcementColor,
                  decoration: const InputDecoration(
                    labelText: 'Announcement color',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'primary', child: Text('Primary')),
                    DropdownMenuItem(value: 'blue', child: Text('Blue')),
                    DropdownMenuItem(value: 'green', child: Text('Green')),
                    DropdownMenuItem(value: 'orange', child: Text('Orange')),
                    DropdownMenuItem(value: 'purple', child: Text('Purple')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _announcementColor = value);
                    }
                  },
                ),
                OutlinedButton.icon(
                  onPressed:
                      _busy || _announcementController.text.trim().isEmpty
                      ? null
                      : () => _invoke('announcement', {
                          'message': _announcementController.text.trim(),
                          'color': _announcementColor,
                        }),
                  icon: const Icon(Icons.campaign_outlined),
                  label: const Text('Make announcement'),
                ),
                TextField(
                  controller: _shoutoutController,
                  decoration: const InputDecoration(labelText: 'Streamer ID'),
                  onChanged: (_) => setState(() {}),
                ),
                OutlinedButton.icon(
                  onPressed: _busy || _shoutoutController.text.trim().isEmpty
                      ? null
                      : () => _invoke('shoutout', {
                          'streamer': _shoutoutController.text.trim(),
                        }),
                  icon: const Icon(Icons.campaign),
                  label: const Text('Shoutout'),
                ),
                TextField(
                  controller: _raidTargetController,
                  decoration: const InputDecoration(
                    labelText: 'Raid target ID',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed:
                          _busy || _raidTargetController.text.trim().isEmpty
                          ? null
                          : () => _invoke('startRaid', {
                              'target': _raidTargetController.text.trim(),
                            }),
                      icon: const Icon(Icons.celebration_outlined),
                      label: const Text('Start raid'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _invoke('cancelRaid', const {}),
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text('Cancel raid'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_error != null)
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: ListTile(
              leading: const Icon(Icons.error_outline),
              title: const Text('Twitch action error'),
              subtitle: Text('$_error'),
            ),
          ),
        TwitchChatHistory(activity: _chatActivity),
      ],
    ),
  );
}

List<String> _commaSeparated(String value) => value
    .split(',')
    .map((item) => item.trim())
    .where((item) => item.isNotEmpty)
    .toList();
