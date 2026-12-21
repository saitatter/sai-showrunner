import 'dart:async';
import 'dart:io';

import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'workspace_registry.dart';

/// Owns the Windows tray icon and keeps tray actions outside the page widget.
final class ShowRunnerTrayController with TrayListener {
  ShowRunnerTrayController({
    required this.onShowRequested,
    required this.onExitRequested,
    this.onHideRequested,
    this.onOpenWorkspace,
    this.onOpenLogsFolder,
  });

  final Future<void> Function() onShowRequested;
  final Future<void> Function() onExitRequested;
  final Future<void> Function()? onHideRequested;
  final FutureOr<void> Function(WorkspaceId workspace)? onOpenWorkspace;
  final FutureOr<void> Function()? onOpenLogsFolder;
  bool _initialized = false;
  bool _hasIcon = false;
  bool _disposed = false;
  Future<void>? _starting;
  Future<void>? _stopping;

  Future<void> initialize() {
    if (_disposed) {
      return Future.error(StateError('Tray controller is closed.'));
    }
    return _starting ??= _initialize();
  }

  Future<void> _initialize() async {
    if (!Platform.isWindows || _initialized) return;
    await trayManager.setIcon('assets/app_icon.ico');
    _hasIcon = true;
    await trayManager.setToolTip('ShowRunner');
    await trayManager.setContextMenu(
      Menu(
        items: [
          MenuItem(key: 'show', label: 'Show ShowRunner'),
          MenuItem(key: 'hide', label: 'Hide to Tray'),
          MenuItem.separator(),
          if (onOpenWorkspace != null) ...[
            MenuItem(key: 'open.chat', label: 'Open Chat'),
            MenuItem(key: 'open.graph', label: 'Open Automations'),
            MenuItem(key: 'open.profiles', label: 'Open Profiles'),
            MenuItem(key: 'open.plugins', label: 'Open Integrations'),
            MenuItem(key: 'open.diagnostics', label: 'Open Diagnostics'),
            MenuItem.separator(),
          ],
          if (onOpenLogsFolder != null) ...[
            MenuItem(key: 'open.logs', label: 'Open Logs Folder'),
            MenuItem.separator(),
          ],
          MenuItem(key: 'exit', label: 'Quit ShowRunner'),
        ],
      ),
    );
    if (!_disposed) trayManager.addListener(this);
    _initialized = true;
  }

  Future<void> dispose() {
    _disposed = true;
    return _stopping ??= _dispose();
  }

  Future<void> _dispose() async {
    try {
      await _starting;
    } catch (_) {
      /* Initialization errors remain with the initialize caller. */
    }
    trayManager.removeListener(this);
    if (_hasIcon) await trayManager.destroy();
    _initialized = false;
    _hasIcon = false;
  }

  @override
  void onTrayIconMouseDown() {
    unawaited(onShowRequested());
  }

  @override
  void onTrayIconRightMouseDown() {
    unawaited(trayManager.popUpContextMenu());
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show':
        unawaited(onShowRequested());
      case 'hide':
        unawaited((onHideRequested ?? hideWindow)());
      case 'open.chat':
        unawaited(_openWorkspace(WorkspaceIds.chat));
      case 'open.graph':
        unawaited(_openWorkspace(WorkspaceIds.graph));
      case 'open.profiles':
        unawaited(_openWorkspace(WorkspaceIds.profiles));
      case 'open.plugins':
        unawaited(_openWorkspace(WorkspaceIds.plugins));
      case 'open.diagnostics':
        unawaited(_openWorkspace(WorkspaceIds.diagnostics));
      case 'open.logs':
        unawaited(Future<void>.sync(() => onOpenLogsFolder?.call()));
      case 'exit':
        unawaited(onExitRequested());
    }
  }

  Future<void> _openWorkspace(WorkspaceId workspace) async {
    await onShowRequested();
    await onOpenWorkspace?.call(workspace);
  }

  Future<void> hideWindow() async {
    await initialize();
    await windowManager.hide();
  }

  Future<void> showWindow() async {
    await windowManager.show();
    await windowManager.focus();
  }
}
