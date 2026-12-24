import '../services/structured_logger.dart';
import '../graph/domain/automation_document.dart';
import '../graph/definitions/graph_types.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../persistence/profile_repository.dart';
import '../schema/json.dart';
import '../schema/profile.dart';
import 'profile_runtime.dart';

typedef DartProfileActivityChanged =
    void Function(
      String profileId, {
      required bool active,
      required Iterable<JsonMap> triggers,
    });

/// Owns the application-wide profile lifecycle.
///
/// Profiles are resources, so opening the profile editor must not be required
/// for an `always` or condition-driven profile to react. Manual profiles stay
/// under explicit user control in the profile workspace.
final class DartProfileLifecycleManager {
  DartProfileLifecycleManager({
    required this.directory,
    required this.runtime,
    this.onActivityChanged,
    this.loadProfiles,
  });

  final Directory directory;
  final Future<List<ProfileCatalogEntry>> Function()? loadProfiles;
  final DartProfileRuntime runtime;
  final DartProfileActivityChanged? onActivityChanged;
  final Map<String, Profile> _profiles = {};
  final Set<String> _managedIds = {};
  Future<void>? _refreshFuture;
  bool _refreshRequested = false;
  bool _started = false;
  bool _disposed = false;
  Future<void>? _disposeFuture;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    runtime.registry.addListener(_onRegistryStateChanged);
    await refresh();
  }

  Future<void> refresh() async {
    if (_disposed) return;
    _refreshRequested = true;
    final running = _refreshFuture;
    if (running != null) return running;
    final operation = _refreshLoop();
    _refreshFuture = operation;
    try {
      await operation;
    } finally {
      if (identical(_refreshFuture, operation)) _refreshFuture = null;
    }
  }

  Future<void> dispose() => _disposeFuture ??= _dispose();
  Future<void> _dispose() async {
    _disposed = true;
    runtime.registry.removeListener(_onRegistryStateChanged);
    Object? failure;
    StackTrace? failureStack;
    Future<void> release(Future<void> Function() operation) async {
      try {
        await operation();
      } on Object catch (error, stack) {
        failure ??= error;
        failureStack ??= stack;
      }
    }

    await release(() async => await _refreshFuture);
    for (final profileId in _managedIds) {
      await release(() => runtime.disposeManagedSession(profileId));
    }
    for (final profileId in _managedIds) {
      runtime.forgetProfile(profileId);
    }
    _managedIds.clear();
    _profiles.clear();
    _notifiedActive.clear();
    _notifiedProfiles.clear();
    await release(runtime.dispose);
    if (failure != null) Error.throwWithStackTrace(failure!, failureStack!);
  }

  void _onRegistryStateChanged() {
    if (_disposed || !_started) return;
    // State changes can turn a toggle profile on or off. Reconcile the
    // in-memory catalog without rereading every profile file for each event.
    _refreshRequested = true;
    final running = _refreshFuture;
    if (running == null) {
      final operation = _reconcileLoop();
      _refreshFuture = operation;
      unawaited(_finishBackgroundRefresh(operation));
    }
  }

  Future<void> _finishBackgroundRefresh(Future<void> operation) async {
    try {
      await operation;
    } on Object catch (error, stackTrace) {
      StructuredLogger.instance.error(
        'profiles',
        'Profile refresh failed',
        error: error,
        stackTrace: stackTrace,
      );
    } finally {
      if (identical(_refreshFuture, operation)) _refreshFuture = null;
    }
  }

  Future<void> _refreshLoop() async {
    do {
      _refreshRequested = false;
      final entries =
          await (loadProfiles?.call() ??
              ProfileRepository.loadDirectory(directory));
      _profiles
        ..clear()
        ..addEntries(
          entries
              .where((entry) => entry.profile != null)
              .map((entry) => MapEntry(entry.fileName, entry.profile!)),
        );
      await _reconcileProfiles();
    } while (_refreshRequested && !_disposed);
  }

  Future<void> _reconcileLoop() async {
    do {
      _refreshRequested = false;
      await _reconcileProfiles();
    } while (_refreshRequested && !_disposed);
  }

  Future<void> _reconcileProfiles() async {
    if (_disposed) return;
    final known = {..._managedIds, ...runtime.managedProfileIds};
    for (final profileId in known.difference(_profiles.keys.toSet())) {
      final removed = runtime.boundProfile(profileId);
      await runtime.disposeManagedSession(profileId);
      if (removed != null && runtime.isActive(profileId)) {
        try {
          await runtime.deactivate(profileId, removed);
        } on Object catch (error, stackTrace) {
          StructuredLogger.instance.error(
            'profiles',
            'Removed profile "$profileId" could not be deactivated',
            error: error,
            stackTrace: stackTrace,
          );
        }
      }
      runtime.forgetProfile(profileId);
      _managedIds.remove(profileId);
      if (_notifiedActive.remove(profileId) == true) {
        onActivityChanged?.call(profileId, active: false, triggers: const []);
      }
      _notifiedProfiles.remove(profileId);
    }

    for (final entry in _profiles.entries) {
      if (_disposed) return;
      final profileId = entry.key;
      final profile = entry.value;
      try {
        final shouldManage = profile.activationMode != 'manual';
        if (!shouldManage) {
          if (_managedIds.remove(profileId)) {
            await runtime.disposeManagedSession(profileId);
            if (runtime.isActive(profileId)) {
              await runtime.deactivate(profileId, profile);
            }
            runtime.forgetProfile(profileId);
            _notifyActivity(profileId, profile, false);
          } else if (runtime.hasManagedSession(profileId)) {
            await _rebindIfChanged(profileId, profile);
          }
          continue;
        }

        _managedIds.add(profileId);
        await runtime.reconcile(profileId, profile);
        if (_disposed) return;
        // Whoever started a change still running also binds its triggers.
        if (runtime.isChanging(profileId)) continue;
        final isActive = runtime.isActive(profileId);
        if (isActive) {
          await _rebindIfChanged(profileId, profile);
        } else if (runtime.hasManagedSession(profileId)) {
          await runtime.disposeManagedSession(profileId);
        }
        _notifyActivity(profileId, profile, isActive);
      } on Object catch (error, stackTrace) {
        // A malformed or unavailable profile must not take down the global
        // lifecycle listener or prevent other profiles from reconciling.
        StructuredLogger.instance.error(
          'profiles',
          'Profile "$profileId" could not be activated',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }
  }

  /// File refreshes can replace the trigger configuration while a profile
  /// remains active. Rebind subscriptions to the new config.
  Future<void> _rebindIfChanged(String profileId, Profile profile) async {
    if (runtime.isBoundTo(profileId, profile)) return;
    await runtime.replaceManagedSession(profileId, profile);
  }

  void _notifyActivity(String profileId, Profile profile, bool active) {
    final notified = _notifiedProfiles[profileId];
    _notifiedProfiles[profileId] = profile;
    if (_notifiedActive[profileId] == active &&
        notified != null &&
        (identical(notified, profile) ||
            jsonEncode(notified.triggers) == jsonEncode(profile.triggers))) {
      return;
    }
    _notifiedActive[profileId] = active;
    onActivityChanged?.call(
      profileId,
      active: active,
      triggers: [
        for (final group in profile.triggers)
          for (final node in AutomationDocument.fromJson(
            Map<String, Object?>.from(group['automation'] as Map),
          ).graph.spaces[mainAutomationSpace]!.nodes.values)
            if (decodeContractNodeType(node.type, 'trigger')
                case final contract?)
              {
                'id': node.id,
                'profileTriggerId': group['id'],
                'plugin': contract.$1,
                'trigger': contract.$2,
                'config': node.data['config'] ?? {},
              },
      ],
    );
  }

  final Map<String, bool> _notifiedActive = {};
  final Map<String, Profile> _notifiedProfiles = {};
}
