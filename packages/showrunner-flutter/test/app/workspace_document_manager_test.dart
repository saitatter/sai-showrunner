import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/app/workspace_document_manager.dart';
import 'package:showrunner_flutter/app/workspace_registry.dart';

void main() {
  test('opens and selects each workspace once', () {
    final manager = WorkspaceDocumentManager();

    manager.open(WorkspaceIds.profiles);
    manager.open(WorkspaceIds.profiles);
    expect(manager.openWorkspaces, [WorkspaceIds.graph, WorkspaceIds.profiles]);
    expect(manager.select(WorkspaceIds.profiles), isTrue);
    expect(manager.selectedWorkspace, WorkspaceIds.profiles);
    expect(manager.select(WorkspaceIds.profiles), isFalse);
  });

  test('closes the active workspace and selects its predecessor', () {
    final manager = WorkspaceDocumentManager(
      initial: [WorkspaceIds.graph, WorkspaceIds.profiles, WorkspaceIds.about],
    );
    manager.select(WorkspaceIds.profiles);

    expect(manager.close(WorkspaceIds.profiles), isTrue);
    expect(manager.openWorkspaces, [WorkspaceIds.graph, WorkspaceIds.about]);
    expect(manager.selectedWorkspace, WorkspaceIds.graph);
    expect(manager.close(WorkspaceIds.graph), isTrue);
    expect(manager.openWorkspaces, [WorkspaceIds.about]);
    expect(manager.selectedWorkspace, WorkspaceIds.about);
    expect(manager.close(WorkspaceIds.about), isFalse);
  });

  test('closes other workspaces without losing the active one', () {
    final manager = WorkspaceDocumentManager(
      initial: [WorkspaceIds.graph, WorkspaceIds.profiles, WorkspaceIds.about],
    );
    manager.select(WorkspaceIds.about);

    expect(manager.closeOthers(), isTrue);
    expect(manager.openWorkspaces, [WorkspaceIds.about]);
    expect(manager.selectedWorkspace, WorkspaceIds.about);
    expect(manager.closeOthers(), isFalse);
  });

  test('closes others around an explicit workspace', () {
    final manager = WorkspaceDocumentManager(
      initial: [WorkspaceIds.graph, WorkspaceIds.profiles, WorkspaceIds.about],
    );
    manager.select(WorkspaceIds.graph);

    expect(manager.closeOthers(WorkspaceIds.profiles), isTrue);
    expect(manager.openWorkspaces, [WorkspaceIds.profiles]);
    expect(manager.selectedWorkspace, WorkspaceIds.profiles);
  });

  test('restores a valid selection and falls back to the first workspace', () {
    final manager = WorkspaceDocumentManager();

    manager.restore(
      openWorkspaces: [
        WorkspaceIds.profiles,
        WorkspaceIds.profiles,
        WorkspaceIds.about,
      ],
      selected: WorkspaceIds.about,
    );
    expect(manager.openWorkspaces, [WorkspaceIds.profiles, WorkspaceIds.about]);
    expect(manager.selectedWorkspace, WorkspaceIds.about);
    expect(manager.toSettings(), {
      'openWorkspaceTabs': ['workspace.profiles', 'workspace.about'],
      'selectedWorkspace': 'workspace.about',
    });

    manager.restore(openWorkspaces: const [], selected: WorkspaceIds.updates);
    expect(manager.openWorkspaces, [WorkspaceIds.graph]);
    expect(manager.selectedWorkspace, WorkspaceIds.graph);
  });
}
