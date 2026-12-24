import '../../persistence/document_revision.dart';
import '../../services/data_service.dart';
import '../../runtime/profile_runtime.dart';
import '../../runtime/expression.dart';
import '../../schema/profile.dart';
import '../navigation/workspace_navigation_controller.dart';

final class ProfileActivationWorkflow {
  const ProfileActivationWorkflow(this.dataService, this.runtime);
  final DataService dataService;
  final Future<DartProfileRuntime> Function() runtime;
  Future<bool> run(
    String requestedProfileId,
    String activation,
    EvaluationContext context,
  ) async {
    final profileId = requestedProfileId.endsWith('.yaml')
        ? requestedProfileId.substring(0, requestedProfileId.length - 5)
        : requestedProfileId;
    if (!WorkspaceNavigationSnapshot.isSafeResourceId(profileId)) return false;
    // The runtime knows profiles by file name, like the lifecycle manager.
    final fileName = '$profileId.yaml';
    final repository = dataService.storage.profile(fileName);
    final profile = await repository.load();
    if (profile == null) return false;
    final runtime = await this.runtime();
    final nextMode = switch (activation) {
      'true' => 'always',
      'false' => 'manual',
      'toggle-active' => runtime.isActive(fileName) ? 'manual' : 'always',
      _ => 'toggle',
    };
    final updated = Profile(
      name: profile.name,
      activationMode: nextMode,
      triggers: profile.triggers,
      activationCondition: profile.activationCondition,
      activationAutomation: profile.activationAutomation,
      deactivationAutomation: profile.deactivationAutomation,
      extra: profile.extra,
    );
    if (updated.activationMode != profile.activationMode) {
      await repository.save(
        updated,
        expectedRevision: DocumentRevision.of(profile.toJson()),
      );
    }
    final desired = runtime.shouldBeActive(updated, context: context);
    await runtime.setManagedActive(
      fileName,
      updated,
      active: desired,
      context: context,
    );
    return desired;
  }
}
