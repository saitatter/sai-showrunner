import 'dart:async';

import '../../persistence/document_revision.dart';
import '../../schema/identifiers.dart';
import '../../components/data_inputs/numeric_input_formatter.dart';

import 'package:flutter/material.dart';

import '../../design_system/brand_icons.dart';
import '../../schema/resource.dart';
import '../../plugins/twitch/account_runtime.dart';
import '../../plugins/youtube/auth_service.dart';
import '../../services/oauth_token.dart';
import '../../services/showrunner_data_service.dart';
import 'obs_setup_persistence.dart';

class SetupWorkspace extends StatefulWidget {
  const SetupWorkspace({
    super.key,
    required this.dataService,
    required this.onOpenPlugin,
    this.onCompleted,
  });

  final ShowRunnerDataService dataService;
  final ValueChanged<String> onOpenPlugin;
  final VoidCallback? onCompleted;

  @override
  State<SetupWorkspace> createState() => _SetupWorkspaceState();
}

class _SetupWorkspaceState extends State<SetupWorkspace> {
  static const _steps = <String>['twitch', 'youtube', 'obs', 'done'];

  final _clientIdController = TextEditingController();
  final _clientSecretController = TextEditingController();
  final _hostController = TextEditingController();
  final _portController = TextEditingController();
  final _passwordController = TextEditingController();
  final _settings = <String, Map<String, dynamic>>{};
  final _settingsRevisions = <String, DocumentRevision>{};
  final _obsPersistence = const ObsSetupPersistence();
  String? _obsResourceId;
  DocumentRevision? _obsResourceRevision;
  int _stepIndex = 0;
  bool _loading = true;
  bool _saving = false;
  bool _testingObs = false;
  bool? _obsTestPassed;
  Object? _obsTestError;
  Object? _error;
  Future<List<ResourceData?>>? _twitchAccountsFuture;
  bool _twitchAccountsReady = false;
  String? _twitchAccountBusy;
  Completer<void>? _twitchAuthCancel;
  Object? _twitchAccountError;
  bool _youtubeAuthBusy = false;
  Completer<void>? _youtubeAuthCancel;
  Object? _youtubeAuthError;

  String get _pluginId => _steps[_stepIndex];
  bool get _isDone => _pluginId == 'done';

  void _cancelPendingOAuth() {
    if (_twitchAuthCancel != null && !_twitchAuthCancel!.isCompleted) {
      _twitchAuthCancel!.complete();
    }
    _twitchAuthCancel = null;
    if (_youtubeAuthCancel != null && !_youtubeAuthCancel!.isCompleted) {
      _youtubeAuthCancel!.complete();
    }
    _youtubeAuthCancel = null;
  }

  @override
  void initState() {
    super.initState();
    _loadStep();
  }

  @override
  void dispose() {
    _cancelPendingOAuth();
    _clientIdController.dispose();
    _clientSecretController.dispose();
    _hostController.dispose();
    _portController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadStep() async {
    if (_isDone) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final settings = await widget.dataService.loadPluginSettings(_pluginId);
      _settings[_pluginId] = settings;
      _settingsRevisions[_pluginId] = DocumentRevision.of(settings);
      if (_pluginId == 'obs') {
        _obsTestPassed = null;
        _obsTestError = null;
        await _loadObsResource(settings);
      } else {
        _fillControllers(settings);
        if (_pluginId == 'twitch') _reloadTwitchAccounts();
      }
    } catch (error) {
      _error = error;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadObsResource(Map<String, dynamic> settings) async {
    final selected = await _obsPersistence.loadSelected(
      repository: widget.dataService.storage.resource(
        const ResourceTypeId('OBSConnection'),
      ),
      settings: settings,
    );
    _obsResourceId = selected?.id;
    _obsResourceRevision = selected == null
        ? null
        : DocumentRevision.of(selected.toJson());
    _fillControllers({...settings, ...?selected?.config});
  }

  void _fillControllers(Map<String, dynamic> settings) {
    _clientIdController.text = settings['clientId']?.toString() ?? '';
    _clientSecretController.text = settings['clientSecret']?.toString() ?? '';
    _hostController.text = settings['host']?.toString() ?? '127.0.0.1';
    _portController.text = settings['port']?.toString() ?? '4455';
    _passwordController.text = settings['password']?.toString() ?? '';
  }

  bool get _ready {
    if (_pluginId == 'obs') {
      final port = int.tryParse(_portController.text.trim());
      return _hostController.text.trim().isNotEmpty &&
          port != null &&
          port > 0 &&
          port <= 65535;
    }
    if (_pluginId == 'twitch') return _twitchAccountsReady;
    if (_pluginId == 'youtube') return _youtubeReady;
    final settings = _settings[_pluginId] ?? const <String, dynamic>{};
    return (_clientIdController.text.trim().isNotEmpty &&
            _clientSecretController.text.trim().isNotEmpty) ||
        settings['accessToken']?.toString().isNotEmpty == true ||
        settings['refreshToken']?.toString().isNotEmpty == true;
  }

  bool get _youtubeReady {
    final settings = _settings['youtube'] ?? const <String, dynamic>{};
    return settings['accessToken']?.toString().trim().isNotEmpty == true ||
        settings['refreshToken']?.toString().trim().isNotEmpty == true;
  }

  void _reloadTwitchAccounts() {
    final auth = TwitchAccountAuthService(dataService: widget.dataService);
    final future = Future.wait([
      auth.loadAccount('channel'),
      auth.loadAccount('bot'),
    ]);
    _twitchAccountsFuture = future;
    future.then((accounts) {
      if (!mounted) return;
      setState(() {
        _twitchAccountsReady = accounts.every(_isAuthenticated);
      });
    });
    if (mounted) setState(() {});
  }

  static bool _isAuthenticated(ResourceData? account) {
    final config = account?.config ?? const <String, dynamic>{};
    return config['accessToken']?.toString().isNotEmpty == true &&
        config['twitchId']?.toString().isNotEmpty == true;
  }

  Future<void> _signInTwitchAccount(String accountId) async {
    _cancelPendingOAuth();
    final cancel = Completer<void>();
    _twitchAuthCancel = cancel;
    setState(() {
      _twitchAccountBusy = accountId;
      _twitchAccountError = null;
    });
    try {
      final current = <String, dynamic>{...?_settings['twitch']};
      current['clientId'] = twitchPublicClientId;
      await widget.dataService.savePluginSettings(
        'twitch',
        current,
        expectedRevision: _settingsRevisions['twitch'],
      );
      _settingsRevisions['twitch'] = DocumentRevision.of(current);
      _settings['twitch'] = current;
      await TwitchAccountAuthService(
        dataService: widget.dataService,
      ).authorizeAccount(accountId, cancel: cancel.future);
      _reloadTwitchAccounts();
    } on OAuthAuthorizationCancelledException {
      // User cancelled waiting for the browser callback.
    } catch (error) {
      if (mounted) setState(() => _twitchAccountError = error);
    } finally {
      if (identical(_twitchAuthCancel, cancel)) {
        _twitchAuthCancel = null;
      }
      if (mounted && _twitchAccountBusy == accountId) {
        setState(() => _twitchAccountBusy = null);
      }
    }
  }

  void _cancelTwitchSignIn() {
    if (_twitchAuthCancel != null && !_twitchAuthCancel!.isCompleted) {
      _twitchAuthCancel!.complete();
    }
    if (mounted) {
      setState(() {
        _twitchAccountBusy = null;
        _twitchAccountError = null;
      });
    }
  }

  Future<void> _connectYouTube() async {
    _cancelPendingOAuth();
    final cancel = Completer<void>();
    _youtubeAuthCancel = cancel;
    setState(() {
      _youtubeAuthBusy = true;
      _youtubeAuthError = null;
    });
    try {
      final current = <String, dynamic>{...?_settings['youtube']};
      current['clientId'] = _clientIdController.text.trim();
      current['clientSecret'] = _clientSecretController.text;
      await widget.dataService.savePluginSettings(
        'youtube',
        current,
        expectedRevision: _settingsRevisions['youtube'],
      );
      _settingsRevisions['youtube'] = DocumentRevision.of(current);
      final connected = await YouTubeAuthService(
        dataService: widget.dataService,
      ).connect(cancel: cancel.future);
      _settings['youtube'] = connected;
      _settingsRevisions['youtube'] = DocumentRevision.of(connected);
    } on OAuthAuthorizationCancelledException {
      // User cancelled waiting for the browser callback.
    } catch (error) {
      if (mounted) setState(() => _youtubeAuthError = error);
    } finally {
      if (identical(_youtubeAuthCancel, cancel)) {
        _youtubeAuthCancel = null;
      }
      if (mounted) setState(() => _youtubeAuthBusy = false);
    }
  }

  void _cancelYouTubeSignIn() {
    if (_youtubeAuthCancel != null && !_youtubeAuthCancel!.isCompleted) {
      _youtubeAuthCancel!.complete();
    }
    if (mounted) {
      setState(() {
        _youtubeAuthBusy = false;
        _youtubeAuthError = null;
      });
    }
  }

  Future<void> _saveStep() async {
    if (_isDone) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final current = <String, dynamic>{...?_settings[_pluginId]};
      if (_pluginId == 'obs') {
        final host = _hostController.text.trim();
        final port = int.tryParse(_portController.text.trim()) ?? 4455;
        final saved = await _obsPersistence.save(
          repository: widget.dataService.storage.resource(
            const ResourceTypeId('OBSConnection'),
          ),
          expectedRevision: _obsResourceRevision,
          resourceId: _obsResourceId,
          host: host,
          port: port,
          password: _passwordController.text,
        );
        _obsResourceId = saved.id;
        _obsResourceRevision = DocumentRevision.of(saved.toJson());
        current['obsDefault'] = saved.id;
      } else if (_pluginId == 'twitch') {
        current['clientId'] = twitchPublicClientId;
      } else {
        current['clientId'] = _clientIdController.text.trim();
        current['clientSecret'] = _clientSecretController.text;
      }
      await widget.dataService.savePluginSettings(
        _pluginId,
        current,
        expectedRevision: _settingsRevisions[_pluginId],
      );
      _settingsRevisions[_pluginId] = DocumentRevision.of(current);
      _settings[_pluginId] = current;
      _stepIndex++;
      if (_isDone) await _markComplete();
      if (_stepIndex < _steps.length) await _loadStep();
    } catch (error) {
      _error = error;
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _testObsConnection() async {
    final host = _hostController.text.trim();
    final port = int.tryParse(_portController.text.trim());
    if (host.isEmpty || port == null || port < 1 || port > 65535) {
      setState(() {
        _obsTestPassed = false;
        _obsTestError = StateError('Enter a valid OBS host and port first.');
      });
      return;
    }
    setState(() {
      _testingObs = true;
      _obsTestPassed = null;
      _obsTestError = null;
    });
    try {
      await const ObsSetupConnectionTester().verify(
        host: host,
        port: port,
        password: _passwordController.text,
      );
      if (mounted) setState(() => _obsTestPassed = true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _obsTestPassed = false;
          _obsTestError = error;
        });
      }
    } finally {
      if (mounted) setState(() => _testingObs = false);
    }
  }

  Future<void> _skip() async {
    if (_stepIndex >= _steps.length - 1) return;
    _cancelPendingOAuth();
    setState(() => _stepIndex++);
    if (_isDone) {
      await _markComplete();
    } else {
      await _loadStep();
    }
  }

  Future<void> _markComplete() async {
    await widget.dataService.updatePluginSettings('showrunner-flutter', {
      'setupCompleted': true,
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return DecoratedBox(
      decoration: const BoxDecoration(color: _SetupPalette.canvas),
      child: ListView(
        padding: const EdgeInsets.all(28),
        children: [
          Text(
            'First-run setup',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: _SetupPalette.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _isDone
                ? 'Setup complete. You can manage integrations from Plugins.'
                : 'Configure the providers ShowRunner uses for chat, automation, and OBS control.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: _SetupPalette.textSecondary,
            ),
          ),
          const SizedBox(height: 24),
          _StepIndicator(current: _stepIndex),
          const SizedBox(height: 24),
          if (_isDone)
            _DoneStep(
              onOpenPlugins: () => widget.onOpenPlugin('twitch'),
              onCompleted: widget.onCompleted,
            )
          else
            _buildProviderStep(context),
        ],
      ),
    );
  }

  Widget _buildProviderStep(BuildContext context) {
    final providerName = _pluginId == 'obs'
        ? 'OBS Studio'
        : _pluginId == 'twitch'
        ? 'Twitch'
        : 'YouTube';
    final description = _pluginId == 'obs'
        ? 'ShowRunner connects through the OBS WebSocket server.'
        : _pluginId == 'twitch'
        ? 'Configure Twitch and sign in to the channel and bot accounts.'
        : 'Connect a YouTube channel in your browser to enable live chat, Super Chat, and memberships.';
    final accentColor = _pluginId == 'obs'
        ? const Color(0xff60a5fa)
        : _pluginId == 'twitch'
        ? const Color(0xffa970ff)
        : const Color(0xffff4d4f);
    return Container(
      decoration: BoxDecoration(
        color: _SetupPalette.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _SetupPalette.panelBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.35),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: _providerIcon,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        providerName,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: _SetupPalette.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        description,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: _SetupPalette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (_pluginId == 'obs') ...[
              TextField(
                controller: _hostController,
                decoration: const InputDecoration(
                  labelText: 'Server host',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _portController,
                inputFormatters: const [
                  NumericInputFormatter(decimal: false, signed: false),
                ],
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Server port',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Server password',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _testingObs ? null : _testObsConnection,
                    icon: _testingObs
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync),
                    label: const Text('Test connection'),
                  ),
                  const SizedBox(width: 12),
                  if (_obsTestPassed == true)
                    const Text(
                      'Connected and responding.',
                      style: TextStyle(color: Colors.green),
                    ),
                  if (_obsTestPassed == false)
                    Expanded(
                      child: Text(
                        'Connection failed: $_obsTestError',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ] else if (_pluginId == 'twitch') ...[
              Text(
                'Sign in to both your channel account and your bot account. '
                'If you do not use a separate bot, sign in the channel account twice.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: _SetupPalette.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              _buildTwitchAccounts(context),
              if (_twitchAccountError != null) ...[
                const SizedBox(height: 10),
                Text(
                  'Twitch sign-in error: $_twitchAccountError',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              _SetupStatusBanner(
                ready: _ready,
                title: _ready
                    ? 'Both accounts are connected'
                    : 'Sign-in is still required',
                subtitle: 'The sign-in buttons open Twitch in your browser.',
              ),
            ] else if (_pluginId == 'youtube') ...[
              if (youtubeBundledClientId.isEmpty)
                TextField(
                  controller: _clientIdController,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'OAuth client ID',
                    border: OutlineInputBorder(),
                  ),
                )
              else
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.verified_outlined),
                  title: Text('ShowRunner YouTube OAuth client'),
                  subtitle: Text(
                    'This build includes the OAuth client. Connect in your browser.',
                  ),
                ),
              if (youtubeBundledClientId.isEmpty) const SizedBox(height: 12),
              if (youtubeBundledClientSecret.isEmpty)
                TextField(
                  controller: _clientSecretController,
                  onChanged: (_) => setState(() {}),
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'OAuth client secret (optional with PKCE)',
                    border: OutlineInputBorder(),
                  ),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: _youtubeAuthBusy ? null : _connectYouTube,
                    icon: _youtubeAuthBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.login),
                    label: Text(
                      _youtubeAuthBusy
                          ? 'Waiting for browser...'
                          : 'Connect YouTube',
                    ),
                  ),
                  if (_youtubeAuthBusy) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _SetupPalette.textPrimary,
                        side: const BorderSide(
                          color: _SetupPalette.controlBorder,
                        ),
                      ),
                      onPressed: _cancelYouTubeSignIn,
                      icon: const Icon(Icons.close, size: 16),
                      label: const Text('Cancel'),
                    ),
                  ],
                  const SizedBox(width: 12),
                  if (_youtubeReady)
                    const Text(
                      'Connected',
                      style: TextStyle(color: Colors.green),
                    ),
                ],
              ),
              if (_youtubeAuthError != null) ...[
                const SizedBox(height: 8),
                Text(
                  'YouTube sign-in error: $_youtubeAuthError',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 14),
              _SetupStatusBanner(
                ready: _youtubeReady,
                title: _youtubeReady
                    ? 'YouTube channel is connected'
                    : 'Authorization is still required',
                subtitle: _youtubeReady
                    ? (_settings['youtube']?['channelName']?.toString() ??
                          'Browser authorization completed.')
                    : 'The Connect YouTube button opens Google in your browser.',
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                'Setup error: $_error',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 22),
            Row(
              children: [
                if (_stepIndex > 0)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _SetupPalette.textPrimary,
                      side: const BorderSide(
                        color: _SetupPalette.controlBorder,
                      ),
                    ),
                    onPressed: _saving
                        ? null
                        : () {
                            _cancelPendingOAuth();
                            setState(() => _stepIndex--);
                            _loadStep();
                          },
                    child: const Text('Back'),
                  ),
                const Spacer(),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _SetupPalette.textPrimary,
                    side: const BorderSide(color: _SetupPalette.controlBorder),
                  ),
                  onPressed: _saving ? null : _skip,
                  child: const Text('Skip'),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    disabledBackgroundColor: _SetupPalette.disabledSurface,
                    disabledForegroundColor: _SetupPalette.disabledText,
                  ),
                  onPressed: _saving || !_ready ? null : _saveStep,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.arrow_forward),
                  label: Text(
                    _stepIndex == _steps.length - 2
                        ? 'Finish'
                        : 'Save and continue',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTwitchAccounts(BuildContext context) =>
      FutureBuilder<List<ResourceData?>>(
        future: _twitchAccountsFuture,
        builder: (context, snapshot) {
          final accounts = snapshot.data ?? const <ResourceData?>[null, null];
          return Column(
            children: [
              _buildTwitchAccountCard(
                context,
                accountId: 'channel',
                title: 'Channel account',
                description: 'Used for channel control and EventSub.',
                icon: Icons.live_tv,
                account: accounts.isNotEmpty ? accounts[0] : null,
              ),
              const SizedBox(height: 8),
              _buildTwitchAccountCard(
                context,
                accountId: 'bot',
                title: 'Bot account',
                description: 'Used to send chat messages and bot events.',
                icon: Icons.smart_toy_outlined,
                account: accounts.length > 1 ? accounts[1] : null,
              ),
            ],
          );
        },
      );

  Widget _buildTwitchAccountCard(
    BuildContext context, {
    required String accountId,
    required String title,
    required String description,
    required IconData icon,
    required ResourceData? account,
  }) {
    final config = account?.config ?? const <String, dynamic>{};
    final authenticated =
        config['accessToken']?.toString().isNotEmpty == true &&
        config['twitchId']?.toString().isNotEmpty == true;
    final busy = _twitchAccountBusy == accountId;
    final badgeColor = authenticated
        ? _SetupPalette.success
        : accountId == 'channel'
        ? const Color(0xffa970ff)
        : const Color(0xfffbbf24);
    return Container(
      decoration: BoxDecoration(
        color: _SetupPalette.itemSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: authenticated
              ? _SetupPalette.success.withValues(alpha: 0.45)
              : _SetupPalette.itemBorder,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: accountId == 'channel'
                ? TwitchBrandIcon(color: badgeColor)
                : Icon(icon, color: badgeColor),
          ),
          title: Text(
            title,
            style: const TextStyle(
              color: _SetupPalette.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            authenticated
                ? (config['name']?.toString().trim().isNotEmpty == true
                      ? config['name'].toString()
                      : 'Connected')
                : description,
            style: TextStyle(
              color: authenticated
                  ? _SetupPalette.success
                  : _SetupPalette.textSecondary,
            ),
          ),
          trailing: busy
              ? OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _SetupPalette.textPrimary,
                    backgroundColor: _SetupPalette.disabledSurface,
                    side: const BorderSide(color: _SetupPalette.controlBorder),
                  ),
                  onPressed: _cancelTwitchSignIn,
                  icon: const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  label: const Text('Cancel'),
                )
              : OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: authenticated
                        ? _SetupPalette.textPrimary
                        : Theme.of(context).colorScheme.primary,
                    backgroundColor: authenticated
                        ? Colors.transparent
                        : Theme.of(
                            context,
                          ).colorScheme.primary.withValues(alpha: 0.1),
                    side: BorderSide(
                      color: authenticated
                          ? _SetupPalette.controlBorder
                          : Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: 0.55),
                    ),
                  ),
                  onPressed: () => _signInTwitchAccount(accountId),
                  icon: const Icon(Icons.login, size: 18),
                  label: Text(authenticated ? 'Sign in again' : 'Sign in'),
                ),
        ),
      ),
    );
  }

  Widget get _providerIcon => switch (_pluginId) {
    'obs' => const ObsBrandIcon(),
    'twitch' => const TwitchBrandIcon(),
    'youtube' => const YoutubeBrandIcon(),
    _ => const Icon(Icons.extension_outlined),
  };
}

abstract final class _SetupPalette {
  static const canvas = Color(0xff14161c);
  static const panel = Color(0xff1b1f29);
  static const panelBorder = Color(0xff343a4d);
  static const itemSurface = Color(0xff232836);
  static const itemBorder = Color(0xff3c4358);
  static const controlBorder = Color(0xff525b75);
  static const trackInactive = Color(0xff474f66);
  static const stepInactiveSurface = Color(0xff282d3d);
  static const stepInactiveBorder = Color(0xff59627d);
  static const disabledSurface = Color(0xff2a2f3d);
  static const disabledText = Color(0xff8c95ad);
  static const textPrimary = Color(0xfff4f6fb);
  static const textSecondary = Color(0xffb5bdd2);
  static const infoSurface = Color(0xff1f2536);
  static const infoBorder = Color(0xff424c6b);
  static const infoIcon = Color(0xff93c5fd);
  static const success = Color(0xff34d399);
  static const successSurface = Color(0xff142c24);
}

class _SetupStatusBanner extends StatelessWidget {
  const _SetupStatusBanner({
    required this.ready,
    required this.title,
    required this.subtitle,
  });

  final bool ready;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: ready ? _SetupPalette.successSurface : _SetupPalette.infoSurface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: ready
            ? _SetupPalette.success.withValues(alpha: 0.45)
            : _SetupPalette.infoBorder,
      ),
    ),
    child: Row(
      children: [
        Icon(
          ready ? Icons.check_circle : Icons.info_outline,
          color: ready ? _SetupPalette.success : _SetupPalette.infoIcon,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: ready
                      ? _SetupPalette.success
                      : _SetupPalette.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  color: _SetupPalette.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.current});

  static const _labels = <String>['Twitch', 'YouTube', 'OBS Studio', 'Done'];

  final int current;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < _labels.length; index++) ...[
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: index < current
                      ? _SetupPalette.success
                      : index == current
                      ? primary
                      : _SetupPalette.stepInactiveSurface,
                  border: Border.all(
                    color: index < current
                        ? _SetupPalette.success
                        : index == current
                        ? primary
                        : _SetupPalette.stepInactiveBorder,
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: index < current
                    ? const Icon(
                        Icons.check,
                        size: 18,
                        color: Color(0xff0b1f17),
                      )
                    : Text(
                        '${index + 1}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: index == current
                              ? onPrimary
                              : _SetupPalette.textPrimary,
                        ),
                      ),
              ),
              const SizedBox(height: 6),
              Text(
                _labels[index],
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: index == current
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: index <= current
                      ? _SetupPalette.textPrimary
                      : _SetupPalette.textSecondary,
                ),
              ),
            ],
          ),
          if (index < _labels.length - 1)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 15, left: 8, right: 8),
                child: Container(
                  height: 3,
                  decoration: BoxDecoration(
                    color: index < current
                        ? _SetupPalette.success
                        : _SetupPalette.trackInactive,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _DoneStep extends StatelessWidget {
  const _DoneStep({required this.onOpenPlugins, this.onCompleted});

  final VoidCallback onOpenPlugins;
  final VoidCallback? onCompleted;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: _SetupPalette.panel,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _SetupPalette.panelBorder),
    ),
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          const Icon(
            Icons.check_circle,
            color: _SetupPalette.success,
            size: 52,
          ),
          const SizedBox(height: 12),
          Text(
            'Setup complete',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: _SetupPalette.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Provider settings are saved. Open Plugins to authorize Twitch or YouTube and verify each connection.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _SetupPalette.textSecondary),
          ),
          const SizedBox(height: 22),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _SetupPalette.textPrimary,
                  side: const BorderSide(color: _SetupPalette.controlBorder),
                ),
                onPressed: onOpenPlugins,
                icon: const Icon(Icons.extension_outlined),
                label: const Text('Open Plugins'),
              ),
              if (onCompleted != null)
                FilledButton.icon(
                  onPressed: onCompleted,
                  icon: const Icon(Icons.arrow_forward),
                  label: const Text('Get started'),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
