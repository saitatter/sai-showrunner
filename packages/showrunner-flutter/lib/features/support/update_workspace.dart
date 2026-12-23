import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../schema/update.dart';
import '../../services/update_artifact_service.dart';
import '../../services/update_check_service.dart';
import '../../services/update_install_service.dart';
import 'external_url.dart';
import 'release_notes_view.dart';
import 'update_status_view.dart';

class UpdateWorkspace extends StatefulWidget {
  const UpdateWorkspace({
    super.key,
    this.updateService,
    this.artifactService,
    this.installService,
    this.onRestartRequested,
    this.downloadDirectory,
    this.rollbackDirectory,
    this.dataDirectory,
  });

  final UpdateCheckService? updateService;
  final UpdateArtifactService? artifactService;
  final UpdateInstallService? installService;
  final Future<bool> Function()? onRestartRequested;
  final Directory? downloadDirectory;
  final Directory? rollbackDirectory;
  final Directory? dataDirectory;

  @override
  State<UpdateWorkspace> createState() => _UpdateWorkspaceState();
}

class _UpdateWorkspaceState extends State<UpdateWorkspace> {
  late final UpdateCheckService _updateService;
  late UpdateInfo _updateInfo;
  bool _checking = false;
  bool _downloading = false;
  bool _installing = false;
  bool _rollbackAvailable = false;
  File? _downloadedArtifact;
  Object? _downloadError;

  @override
  void initState() {
    super.initState();
    _updateService =
        widget.updateService ??
        UpdateCheckService(currentVersion: showRunnerFlutterVersion);
    _updateInfo =
        _updateService.lastResult ??
        const UpdateInfo(
          currentVersion: showRunnerFlutterVersion,
          latestVersion: showRunnerFlutterVersion,
          hasUpdate: false,
        );
    unawaited(_refreshRollbackAvailability());
    if (_updateInfo.checkedAt == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_checkUpdate());
      });
    }
  }

  Future<void> _refreshRollbackAvailability() async {
    final directory = widget.rollbackDirectory;
    if (directory == null) return;
    final available = await File('${directory.path}/manifest.json').exists();
    final failure = File('${directory.path}-error.txt');
    String? message;
    try {
      if (await failure.exists()) message = await failure.readAsString();
    } on FileSystemException {
      message = 'See the update folder for details.';
    }
    if (!mounted) return;
    setState(() {
      _rollbackAvailable = available;
      if (message != null) {
        _downloadError ??= 'The last update was not installed. $message';
      }
    });
  }

  Future<void> _checkUpdate() async {
    setState(() => _checking = true);
    final result = await _updateService.check(force: true);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _updateInfo = result;
    });
  }

  Future<void> _openRelease() async {
    final url = _updateInfo.downloadUrl;
    if (url.isNotEmpty) await openSupportExternalUrl(Uri.parse(url));
  }

  Future<void> _downloadArtifact() async {
    if (_updateInfo.artifactUrl.isEmpty ||
        !_updateInfo.hasValidArtifactDigest ||
        _downloading) {
      return;
    }
    setState(() {
      _downloading = true;
      _downloadError = null;
      _downloadedArtifact = null;
    });
    try {
      final artifact =
          await (widget.artifactService ?? const UpdateArtifactService())
              .download(
                _updateInfo,
                directory:
                    widget.downloadDirectory ??
                    Directory(
                      '${Directory.systemTemp.path}/ShowRunner-updates',
                    ),
              );
      if (!mounted) return;
      setState(() {
        _downloadedArtifact = artifact;
        _updateInfo = _updateInfo.copyWith(
          status: UpdateStatus.downloaded,
          downloaded: true,
        );
      });
      _updateService.remember(_updateInfo);
    } catch (error) {
      if (mounted) setState(() => _downloadError = error);
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _installDownloadedArtifact() async {
    final artifact = _downloadedArtifact;
    if (artifact == null || _installing || !Platform.isWindows) return;
    final rollbackDirectory = widget.rollbackDirectory;
    if (rollbackDirectory == null) {
      setState(() => _downloadError = 'Rollback storage is unavailable.');
      return;
    }
    setState(() {
      _installing = true;
      _downloadError = null;
    });
    try {
      final executable = File(Platform.resolvedExecutable);
      final pending =
          await (widget.installService ?? const UpdateInstallService()).install(
            artifact,
            executable: executable,
            installDirectory: executable.parent,
            rollbackDirectory: rollbackDirectory,
            dataDirectory: widget.dataDirectory,
            backupVersion: _updateInfo.currentVersion,
            newVersion: normalizeVersion(_updateInfo.latestVersion),
          );
      final restarted = await widget.onRestartRequested?.call() ?? true;
      if (!restarted) await pending.cancel();
      if (!restarted && mounted) {
        setState(() {
          _installing = false;
          _downloadError = 'Restart canceled.';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _installing = false;
          _downloadError = error;
        });
      }
    }
  }

  Future<void> _downloadAndInstall() async {
    await _downloadArtifact();
    if (mounted && _downloadedArtifact != null && Platform.isWindows) {
      await _installDownloadedArtifact();
    }
  }

  Future<void> _rollbackInstalledUpdate() async {
    final directory = widget.rollbackDirectory;
    if (directory == null || _installing || !Platform.isWindows) return;
    setState(() {
      _installing = true;
      _downloadError = null;
    });
    try {
      final executable = File(Platform.resolvedExecutable);
      final pending =
          await (widget.installService ?? const UpdateInstallService())
              .rollback(
                executable: executable,
                installDirectory: executable.parent,
                rollbackDirectory: directory,
                dataDirectory: widget.dataDirectory,
              );
      final restarted = await widget.onRestartRequested?.call() ?? true;
      if (!restarted) await pending.cancel();
      if (!restarted && mounted) {
        setState(() {
          _installing = false;
          _downloadError = 'Restart canceled.';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _installing = false;
          _downloadError = error;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = updateStatusView(_updateInfo, checking: _checking);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: SizedBox(
              key: const ValueKey('update-workspace-content'),
              width: double.infinity,
              child: _updateHeader(context),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: SizedBox(
              width: double.infinity,
              child: Card(
                color: Colors.transparent,
                elevation: 0,
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _updateStatusPanel(context, status),
                      const SizedBox(height: 16),
                      _releaseNotesPanel(context),
                      if (_updateInfo.downloadUrl.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: _openRelease,
                            icon: const Icon(Icons.open_in_new),
                            label: const Text('Open release page'),
                          ),
                        ),
                      ],
                      if (_updateInfo.artifactUrl.isNotEmpty &&
                          _updateInfo.hasValidArtifactDigest) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: _downloading ? null : _downloadArtifact,
                            icon: _downloading
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.download),
                            label: Text(
                              _downloading
                                  ? 'Downloading...'
                                  : 'Download Windows ZIP',
                            ),
                          ),
                        ),
                      ],
                      if (_updateInfo.artifactUrl.isNotEmpty &&
                          !_updateInfo.hasValidArtifactDigest) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'Download unavailable: this release has no valid SHA-256 checksum.',
                          style: TextStyle(color: Color(0xffffc857)),
                        ),
                      ],
                      if (_downloadedArtifact != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Downloaded to ${_downloadedArtifact!.path}',
                          style: const TextStyle(
                            color: Colors.lightGreenAccent,
                          ),
                        ),
                        if (Platform.isWindows) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              onPressed: _installing
                                  ? null
                                  : _installDownloadedArtifact,
                              icon: _installing
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.restart_alt),
                              label: Text(
                                _installing
                                    ? 'Preparing restart...'
                                    : 'Install and Restart',
                              ),
                            ),
                          ),
                        ],
                      ],
                      if (Platform.isWindows &&
                          widget.rollbackDirectory != null &&
                          _rollbackAvailable) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: _installing
                                ? null
                                : _rollbackInstalledUpdate,
                            icon: _installing
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.undo),
                            label: Text(
                              _installing
                                  ? 'Preparing rollback...'
                                  : 'Rollback previous version',
                            ),
                          ),
                        ),
                      ],
                      if (_downloadError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Download failed: $_downloadError',
                          style: const TextStyle(color: Colors.orangeAccent),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _updateHeader(BuildContext context) {
    final actions = Wrap(
      alignment: WrapAlignment.end,
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: _checking || !_updateInfo.canCheckForUpdates
              ? null
              : _checkUpdate,
          icon: _checking
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh),
          label: const Text('Check for updates'),
        ),
        if (_updateInfo.hasUpdate &&
            Platform.isWindows &&
            _updateInfo.artifactUrl.isNotEmpty)
          FilledButton.icon(
            onPressed: _downloading || _installing ? null : _downloadAndInstall,
            icon: const Icon(Icons.download),
            label: const Text('Update and restart'),
          ),
      ],
    );
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Updates', style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 4),
        Text('Current version: v${_updateInfo.currentVersion}'),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 640
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [title, const SizedBox(height: 12), actions],
            )
          : Row(
              key: const ValueKey('update-header-row'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: title),
                actions,
              ],
            ),
    );
  }

  Widget _updateStatusPanel(BuildContext context, UpdateStatusView status) {
    final color = switch (status.tone) {
      UpdateStatusTone.current => Colors.green.shade400,
      UpdateStatusTone.available => Theme.of(context).colorScheme.primary,
      UpdateStatusTone.error => Theme.of(context).colorScheme.error,
      UpdateStatusTone.muted => Theme.of(context).colorScheme.outline,
    };
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(6),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        status.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        status.detail,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Latest version',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Text(
                      status.latestVersionLabel,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: SizedBox(width: 4, child: ColoredBox(color: color)),
          ),
        ],
      ),
    );
  }

  Widget _releaseNotesPanel(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(6),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Release Notes',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (_updateInfo.checkedAt case final checkedAt?)
                Text(
                  _checkedAtLabel(checkedAt),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
        Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant),
        SizedBox(
          height: 416,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: _updateInfo.releaseNotes.isEmpty
                ? Text(
                    'Release notes will appear here after checking for updates.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  )
                : ReleaseNotesView(
                    source: _updateInfo.releaseNotes,
                    onOpenLink: openSupportExternalUrl,
                  ),
          ),
        ),
      ],
    ),
  );

  String _checkedAtLabel(String checkedAt) {
    final parsed = DateTime.tryParse(checkedAt)?.toLocal();
    if (parsed == null) return '';
    final date = MaterialLocalizations.of(context).formatShortDate(parsed);
    final time = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(TimeOfDay.fromDateTime(parsed));
    return 'Last checked $date, $time';
  }
}
