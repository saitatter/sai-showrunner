import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../domain/chat/command.dart';
import '../../persistence/automation_bundle_service.dart';
import '../../persistence/filesystem/atomic_file.dart';
import '../../persistence/project_backup_service.dart';
import '../../runtime/chat/command_manager.dart';
import '../../services/showrunner_data_service.dart';
import '../support/external_url.dart';

const _bundleExtension = '.showrunner-bundle.json';

/// Project backups and shareable automation bundles. Files live in visible
/// user folders, so moving them between computers needs no import dialog.
class BackupPanel extends StatefulWidget {
  const BackupPanel({
    super.key,
    required this.dataService,
    this.commands,
    this.onImported,
    this.onRestartRequested,
  });

  final ShowRunnerDataService dataService;
  final ChatCommandManager? commands;
  final VoidCallback? onImported;
  final Future<bool> Function()? onRestartRequested;

  @override
  State<BackupPanel> createState() => _BackupPanelState();
}

class _BackupPanelState extends State<BackupPanel> {
  static const _backups = ProjectBackupService();
  static const _bundles = AutomationBundleService();

  List<File> _backupFiles = const [];
  List<File> _bundleFiles = const [];
  List<String> _automations = const [];
  final _selected = <String>{};
  bool _busy = false;
  String? _message;
  bool _failed = false;

  Directory get _user => widget.dataService.userDirectory;
  Directory get _backupDirectory => Directory('${_user.path}/backups');
  Directory get _bundleDirectory => Directory('${_user.path}/exports');

  @override
  void initState() {
    super.initState();
    unawaited(_run(() async => null));
  }

  Future<List<File>> _files(Directory directory, String extension) async {
    if (!await directory.exists()) return const [];
    final files = [
      await for (final entity in directory.list(followLinks: false))
        if (entity is File && entity.path.endsWith(extension)) entity,
    ];
    return files..sort((a, b) => b.path.compareTo(a.path));
  }

  /// Runs one operation at a time, then refreshes the listed files. The
  /// returned text is shown as the result.
  Future<void> _run(Future<String?> Function() operation) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    String? message;
    var failed = false;
    try {
      message = await operation();
    } on FormatException catch (error) {
      message = error.message;
      failed = true;
    } catch (_) {
      message = 'The operation failed. Check storage access and retry.';
      failed = true;
    }
    try {
      final backups = await _files(_backupDirectory, projectBackupExtension);
      final bundles = await _files(_bundleDirectory, _bundleExtension);
      final automations = await widget.dataService.storage.listAutomations();
      if (!mounted) return;
      _backupFiles = backups;
      _bundleFiles = bundles;
      _automations = [
        for (final entry in automations)
          if (entry.isValid) entry.fileName,
      ];
      _selected.retainAll(_automations);
    } on FileSystemException {
      message ??= 'Backup folders could not be read.';
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = message;
      _failed = failed;
    });
  }

  String get _stamp =>
      DateTime.now().toIso8601String().split('.').first.replaceAll(':', '-');

  Future<String?> _createBackup() async {
    final file = File(
      '${_backupDirectory.path}/showrunner-$_stamp$projectBackupExtension',
    );
    final manifest = await _backups.createBackup(_user, file);
    return 'Saved ${manifest.entries.length} files to ${_name(file)}.';
  }

  Future<String?> _restore(File file) async {
    final manifest = await _backups.inspectBackup(file);
    if (!mounted ||
        !await _confirm(
          'Restore this backup?',
          '${manifest.entries.length} files from ${manifest.createdAtUtc} will '
              'replace the current ones the next time ShowRunner starts. '
              'Replaced files are kept in the backups folder. Accounts must be '
              'reconnected if their sign-in is not stored on this computer.',
          'Restore and close',
        )) {
      return null;
    }
    await _backups.scheduleRestore(file, _user);
    final closing = await widget.onRestartRequested?.call() ?? false;
    return closing
        ? null
        : 'The backup will be restored the next time ShowRunner starts.';
  }

  Future<String?> _export() async {
    final names = _selected.toList()..sort();
    final commandIds = [
      for (final command in widget.commands?.commands ?? const <ChatCommand>[])
        if (names.contains(command.automationFile)) command.id,
    ];
    final bundle = await _bundles.exportBundle(
      _user,
      automationFiles: names,
      commandIds: commandIds,
    );
    final file = File(
      '${_bundleDirectory.path}/automations-$_stamp$_bundleExtension',
    );
    await writeAtomicText(file, _bundles.encodeBundle(bundle));
    return 'Exported ${names.length} automations and ${commandIds.length} '
        'commands to ${_name(file)}. Review it for private text before sharing.';
  }

  Future<String?> _import(File file) async {
    final bundle = await _bundles.readBundle(file);
    final preview = await _bundles.previewImport(_user, bundle);
    final added = preview.newAutomations.length;
    final commands = preview.newCommands.length;
    final skipped =
        preview.conflictingAutomations.length +
        preview.conflictingCommands.length;
    if (!mounted ||
        !await _confirm(
          'Import automations?',
          '$added new automations and $commands new commands will be added. '
              '$skipped existing items are kept unchanged. Automations can run '
              'local actions: only import files you trust. Imported commands '
              'stay disabled until you enable them.',
          'Import',
        )) {
      return null;
    }
    final manager = widget.commands;
    final result = await _bundles.importBundle(
      _user,
      bundle,
      saveCommand: manager?.save,
    );
    widget.onImported?.call();
    return 'Imported ${result.importedAutomations.length} automations and '
        '${result.importedCommands.length} disabled commands.';
  }

  Future<bool> _confirm(String title, String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Text(text),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<String?> _openFolder(Directory directory) async {
    await directory.create(recursive: true);
    await openSupportExternalUrl(directory.absolute.uri);
    return null;
  }

  static String _name(File file) => file.uri.pathSegments.last;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_message != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            children: [
              Icon(
                _failed ? Icons.error_outline : Icons.check_circle_outline,
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(_message!)),
            ],
          ),
        ),
      _section(
        'Project backup',
        'Everything in the project except sign-ins, media files and logs. '
            'To restore on another computer, copy a backup into its folder.',
        [
          FilledButton.icon(
            onPressed: _busy ? null : () => _run(_createBackup),
            icon: const Icon(Icons.save_outlined, size: 16),
            label: const Text('Create backup'),
          ),
          _folderButton(_backupDirectory, 'Open backups folder'),
        ],
      ),
      for (final file in _backupFiles)
        _fileRow(file, Icons.archive_outlined, 'Restore', _restore),
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Divider(height: 1),
      ),
      _section(
        'Share automations',
        'Export selected automations with the chat commands that run them, or '
            'import a bundle placed in the exports folder.',
        [
          FilledButton.icon(
            onPressed: _busy || _selected.isEmpty ? null : () => _run(_export),
            icon: const Icon(Icons.upload_outlined, size: 16),
            label: const Text('Export selected'),
          ),
          _folderButton(_bundleDirectory, 'Open exports folder'),
        ],
      ),
      for (final fileName in _automations)
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(fileName),
          value: _selected.contains(fileName),
          onChanged: _busy
              ? null
              : (selected) => setState(
                  () => selected == true
                      ? _selected.add(fileName)
                      : _selected.remove(fileName),
                ),
        ),
      for (final file in _bundleFiles)
        _fileRow(file, Icons.inventory_2_outlined, 'Import', _import),
    ],
  );

  Widget _section(String title, String description, List<Widget> actions) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: const Color(0xfff4f6fb),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              description,
              style: const TextStyle(color: Color(0xff9aa3ba), fontSize: 13),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ),
      );

  Widget _folderButton(Directory directory, String label) =>
      OutlinedButton.icon(
        onPressed: _busy ? null : () => _run(() => _openFolder(directory)),
        icon: const Icon(Icons.folder_open, size: 16),
        label: Text(label),
      );

  Widget _fileRow(
    File file,
    IconData icon,
    String action,
    Future<String?> Function(File file) run,
  ) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, size: 18),
    title: Text(_name(file), overflow: TextOverflow.ellipsis),
    trailing: TextButton(
      onPressed: _busy ? null : () => _run(() => run(file)),
      child: Text(action),
    ),
  );
}
