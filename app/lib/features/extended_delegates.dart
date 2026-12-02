import 'package:material_ui/material_ui.dart';

import '../core/anywhere_client.dart';
import '../core/app_routes.dart';
import 'code_git/remote_changes_sheet.dart';
import 'code_git/remote_files_sheet.dart';
import 'jump_palette/jump_palette_sheet.dart';
import 'machines/auth_prompt_dialog.dart';
import 'machines/host_key_prompt_dialog.dart';
import 'machines/machines_manager_screen.dart';
import 'new_menu/new_terminal_menu_sheet.dart';
import 'settings/settings_screen.dart';
import 'worktree/worktree_manager_sheet.dart';

export 'code_git/remote_changes_sheet.dart';
export 'code_git/remote_files_sheet.dart';
export 'jump_palette/jump_palette_sheet.dart';
export 'machines/auth_prompt_dialog.dart';
export 'machines/host_key_prompt_dialog.dart';
export 'machines/machines_manager_screen.dart';
export 'new_menu/new_terminal_menu_sheet.dart';
export 'settings/preferences_ext.dart';
export 'settings/settings_screen.dart';
export 'worktree/worktree_manager_sheet.dart';

/// Builds a complete `AnywhereExtendedDelegates` bundle wiring every extended sheet,
/// management screen, and SSH security prompt modal against [controller].
AnywhereExtendedDelegates createAnywhereExtendedDelegates({
  required AnywhereController controller,
  VoidCallback? onOpenTerminalView,
}) {
  late final AnywhereExtendedDelegates delegates;

  Future<void> showSheet(BuildContext context, Widget child) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => child,
    );
  }

  Future<void> openWorktreeFlow(
    BuildContext context, {
    required String machineId,
    required String repoPath,
    String? spaceId,
    WorktreeInitialAction initialAction = WorktreeInitialAction.none,
  }) {
    return showSheet(
      context,
      WorktreeManagerSheet(
        controller: controller,
        machineId: machineId,
        repoPath: repoPath,
        spaceId: spaceId,
        initialAction: initialAction,
        onOpenTerminalView: onOpenTerminalView,
      ),
    );
  }

  delegates = AnywhereExtendedDelegates(
    openJumpAndPalette: (
      BuildContext context, {
      bool startInPaletteMode = false,
    }) {
      return showSheet(
        context,
        JumpPaletteSheet(
          controller: controller,
          startInPaletteMode: startInPaletteMode,
          onOpenTerminalView: onOpenTerminalView,
          delegates: delegates,
        ),
      );
    },
    openNewMenu: (
      BuildContext context, {
      String? machineId,
      String? spaceId,
      String? cwd,
    }) {
      final navContext = Navigator.of(context).context;
      final snap = controller.snapshot;
      final fallbackSpace = snap != null && snap.spaces.isNotEmpty
          ? (snap.activeSpaceId != null
                ? snap.spaces
                      .where((s) => s.id == snap.activeSpaceId)
                      .firstOrNull ??
                    snap.spaces.first
                : snap.spaces.first)
          : null;
      final effectiveMachine = machineId ?? fallbackSpace?.machineId;
      final effectiveSpace = spaceId ?? fallbackSpace?.id;
      final effectiveCwd = cwd ?? fallbackSpace?.folder;

      return showSheet(
        context,
        NewTerminalMenuSheet(
          controller: controller,
          machineId: effectiveMachine,
          spaceId: effectiveSpace,
          cwd: effectiveCwd,
          onOpenTerminalView: onOpenTerminalView,
          onOpenNewWorktree:
              (effectiveMachine != null && effectiveCwd != null)
                  ? () => openWorktreeFlow(
                        navContext,
                        machineId: effectiveMachine,
                        repoPath: effectiveCwd,
                        spaceId: effectiveSpace,
                        initialAction: WorktreeInitialAction.create,
                      )
                  : null,
          onOpenExistingWorktree:
              (effectiveMachine != null && effectiveCwd != null)
                  ? () => openWorktreeFlow(
                        navContext,
                        machineId: effectiveMachine,
                        repoPath: effectiveCwd,
                        spaceId: effectiveSpace,
                        initialAction: WorktreeInitialAction.open,
                      )
                  : null,
        ),
      );
    },
    openFiles: (
      BuildContext context, {
      required String machineId,
      required String rootPath,
      String? highlightFilePath,
      int? highlightLine,
      int? highlightEndLine,
      void Function(String path)? onInsertPath,
    }) {
      return showSheet(
        context,
        RemoteFilesSheet(
          controller: controller,
          machineId: machineId,
          rootPath: rootPath,
          highlightFilePath: highlightFilePath,
          highlightLine: highlightLine,
          highlightEndLine: highlightEndLine,
          onInsertPath: onInsertPath,
        ),
      );
    },
    openChanges: (
      BuildContext context, {
      required String machineId,
      required String repoPath,
    }) {
      return showSheet(
        context,
        RemoteChangesSheet(
          controller: controller,
          machineId: machineId,
          repoPath: repoPath,
        ),
      );
    },
    openWorktreeManager: (
      BuildContext context, {
      required String machineId,
      required String repoPath,
      String? spaceId,
    }) {
      return openWorktreeFlow(
        context,
        machineId: machineId,
        repoPath: repoPath,
        spaceId: spaceId,
      );
    },
    openMachines: (BuildContext context) {
      return Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => MachinesManagerScreen(controller: controller),
        ),
      );
    },
    openSettings: (BuildContext context) {
      return Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => SettingsScreen(controller: controller),
        ),
      );
    },
    buildHostKeyPromptModal: (
      BuildContext context,
      FfiHostKeyPrompt prompt,
    ) {
      return HostKeyPromptDialog(controller: controller, prompt: prompt);
    },
    buildAuthPromptModal: (
      BuildContext context,
      FfiAuthPrompt prompt,
    ) {
      return AuthPromptDialog(controller: controller, prompt: prompt);
    },
  );

  return delegates;
}
