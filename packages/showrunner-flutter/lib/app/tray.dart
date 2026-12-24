import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../design_system/tokens/colors.dart';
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

  static const MethodChannel _trayMenuChannel = MethodChannel(
    'showrunner/tray_menu',
  );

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
    await trayManager.setContextMenu(Menu(items: _fallbackMenuItems()));
    if (!_disposed) trayManager.addListener(this);
    _initialized = true;
  }

  List<MenuItem> _fallbackMenuItems() => [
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
  ];

  List<Map<String, Object>> _themedMenuPayload() => [
    {'key': 'show', 'label': 'Show ShowRunner'},
    {'key': 'hide', 'label': 'Hide to Tray'},
    {'separator': true},
    if (onOpenWorkspace != null) ...[
      {'key': 'open.chat', 'label': 'Open Chat'},
      {'key': 'open.graph', 'label': 'Open Automations'},
      {'key': 'open.profiles', 'label': 'Open Profiles'},
      {'key': 'open.plugins', 'label': 'Open Integrations'},
      {'key': 'open.diagnostics', 'label': 'Open Diagnostics'},
      {'separator': true},
    ],
    if (onOpenLogsFolder != null) ...[
      {'key': 'open.logs', 'label': 'Open Logs Folder'},
      {'separator': true},
    ],
    {'key': 'exit', 'label': 'Quit ShowRunner', 'destructive': true},
  ];

  Map<String, int> _themedMenuColors() => {
    'background': ShowRunnerColors.surfaceOverlay.toARGB32(),
    'border': ShowRunnerColors.surfaceBorder.toARGB32(),
    'hover': ShowRunnerColors.surfaceHover.toARGB32(),
    'text': ShowRunnerColors.text.toARGB32(),
    'textHover': ShowRunnerColors.primary.toARGB32(),
    'destructive': ShowRunnerColors.error.toARGB32(),
    'destructiveHover': 0x26FF9A9A,
    'separator': ShowRunnerColors.surfaceBorder.toARGB32(),
  };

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
    try {
      await _trayMenuChannel.invokeMethod<void>('dismiss');
    } on MissingPluginException {
      // Native themed popup is unavailable in mocked/non-Windows contexts.
    } catch (_) {
      // Ignore shutdown dismissal errors.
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
    unawaited(_openContextMenu());
  }

  Future<void> _openContextMenu() async {
    if (_disposed) return;
    try {
      final selectedKey = await _trayMenuChannel.invokeMethod<String>('show', {
        'items': _themedMenuPayload(),
        'theme': _themedMenuColors(),
      });
      if (!_disposed && selectedKey != null) {
        _dispatchAction(selectedKey);
      }
      return;
    } on MissingPluginException {
      await trayManager.popUpContextMenu();
    }
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    final key = menuItem.key;
    if (key != null) _dispatchAction(key);
  }

  void _dispatchAction(String key) {
    switch (key) {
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
