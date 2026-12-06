import 'package:material_ui/material_ui.dart';

import '../features/code_git/remote_changes_sheet.dart';
import '../features/code_git/remote_files_sheet.dart';
import '../features/jump_palette/jump_palette_sheet.dart';
import '../features/machines/machines_manager_screen.dart';
import '../features/new_menu/new_terminal_menu_sheet.dart';
import '../features/settings/settings_screen.dart';
import '../features/worktree/worktree_manager_sheet.dart';
import '../ui/anywhere_ui.dart';
import 'anywhere_client.dart';
import 'snapshot_queries.dart';

/// Concrete navigation router owned by [AnywhereShell] and exposed to
/// descendants via [AnywhereRouterScope].
class AnywhereRouter {
  AnywhereRouter({
    required this.controller,
    this.onOpenTerminal,
    this.onOpenActiveTerminal,
    this.onOpenSpaceOverview,
    this.onOpenMachines,
  });

  final AnywhereController controller;
  final void Function(String machineId, String terminalAddr, String? paneId)?
      onOpenTerminal;
  final VoidCallback? onOpenActiveTerminal;
  final void Function(FfiSpaceSnapshot space, {String? tabId})?
      onOpenSpaceOverview;

  /// Optional in-place handler for switching to the top-level Machines tab.
  /// Returning `true` skips pushing a standalone [MachinesManagerScreen].
  final bool Function()? onOpenMachines;

  static AnywhereRouter of(BuildContext context) {
    final router = maybeOf(context);
    assert(router != null, 'No AnywhereRouterScope found in widget tree');
    return router!;
  }

  static AnywhereRouter? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<AnywhereRouterScope>()
        ?.router;
  }

  void openActiveTerminal() => onOpenActiveTerminal?.call();

  void openTerminal(String machineId, String terminalAddr, [String? paneId]) {
    onOpenTerminal?.call(machineId, terminalAddr, paneId);
  }

  void openSpaceOverview(FfiSpaceSnapshot space, {String? tabId}) {
    onOpenSpaceOverview?.call(space, tabId: tabId);
  }

  Future<void> openJumpAndPalette(
    BuildContext context, {
    bool startInPaletteMode = false,
  }) {
    return showHerdrSheet<void>(
      context: context,
      builder: (_) => AnywhereRouterScope(
        router: this,
        child: JumpPaletteSheet(
          controller: controller,
          startInPaletteMode: startInPaletteMode,
          onOpenTerminalView: openActiveTerminal,
        ),
      ),
    );
  }

  Future<void> openNewMenu(
    BuildContext context, {
    String? machineId,
    String? spaceId,
    String? cwd,
  }) {
    final navContext = Navigator.of(context).context;
    final fallbackSpace = resolveActiveSpace(controller.snapshot);
    final effectiveMachine = machineId ?? fallbackSpace?.machineId;
    final effectiveSpace = spaceId ?? fallbackSpace?.id;
    final effectiveCwd = cwd ?? fallbackSpace?.folder;

    return showHerdrSheet<void>(
      context: context,
      builder: (_) => AnywhereRouterScope(
        router: this,
        child: NewTerminalMenuSheet(
          controller: controller,
          machineId: effectiveMachine,
          spaceId: effectiveSpace,
          cwd: effectiveCwd,
          onOpenTerminalView: openActiveTerminal,
          onOpenNewWorktree: (effectiveMachine != null && effectiveCwd != null)
              ? () => openWorktreeManager(
                    navContext,
                    machineId: effectiveMachine,
                    repoPath: effectiveCwd,
                    spaceId: effectiveSpace,
                    initialAction: WorktreeInitialAction.create,
                  )
              : null,
          onOpenExistingWorktree:
              (effectiveMachine != null && effectiveCwd != null)
                  ? () => openWorktreeManager(
                        navContext,
                        machineId: effectiveMachine,
                        repoPath: effectiveCwd,
                        spaceId: effectiveSpace,
                        initialAction: WorktreeInitialAction.open,
                      )
                  : null,
        ),
      ),
    );
  }

  Future<void> openFiles(
    BuildContext context, {
    required String machineId,
    required String rootPath,
    String? highlightFilePath,
    int? highlightLine,
    int? highlightEndLine,
    void Function(String path)? onInsertPath,
  }) {
    return showHerdrSheet<void>(
      context: context,
      builder: (_) => AnywhereRouterScope(
        router: this,
        child: RemoteFilesSheet(
          controller: controller,
          machineId: machineId,
          rootPath: rootPath,
          highlightFilePath: highlightFilePath,
          highlightLine: highlightLine,
          highlightEndLine: highlightEndLine,
          onInsertPath: onInsertPath,
        ),
      ),
    );
  }

  Future<void> openChanges(
    BuildContext context, {
    required String machineId,
    required String repoPath,
  }) {
    return showHerdrSheet<void>(
      context: context,
      builder: (_) => AnywhereRouterScope(
        router: this,
        child: RemoteChangesSheet(
          controller: controller,
          machineId: machineId,
          repoPath: repoPath,
        ),
      ),
    );
  }

  Future<void> openWorktreeManager(
    BuildContext context, {
    required String machineId,
    required String repoPath,
    String? spaceId,
    WorktreeInitialAction initialAction = WorktreeInitialAction.none,
  }) {
    return showHerdrSheet<void>(
      context: context,
      builder: (_) => AnywhereRouterScope(
        router: this,
        child: WorktreeManagerSheet(
          controller: controller,
          machineId: machineId,
          repoPath: repoPath,
          spaceId: spaceId,
          initialAction: initialAction,
          onOpenTerminalView: openActiveTerminal,
        ),
      ),
    );
  }

  Future<void> openMachines(BuildContext context) {
    if (onOpenMachines?.call() == true) {
      return Future<void>.value();
    }
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AnywhereRouterScope(
          router: this,
          child: MachinesManagerScreen(controller: controller),
        ),
      ),
    );
  }

  Future<void> openSettings(BuildContext context) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AnywhereRouterScope(
          router: this,
          child: SettingsScreen(controller: controller),
        ),
      ),
    );
  }
}

/// Provides an [AnywhereRouter] to descendant views and modal routes.
class AnywhereRouterScope extends InheritedWidget {
  const AnywhereRouterScope({
    super.key,
    required this.router,
    required super.child,
  });

  final AnywhereRouter router;

  @override
  bool updateShouldNotify(covariant AnywhereRouterScope oldWidget) {
    return !identical(oldWidget.router, router);
  }
}
