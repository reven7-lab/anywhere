import 'package:material_ui/material_ui.dart';

import 'anywhere_client.dart';

/// Shared navigation & modal callback contract between the core shell
/// (Inbox, Spaces, Terminal, Overview) and extended screens/dialogs
/// (Jump/Command Palette, New Menu, Files/Changes, Worktree, Machines, Settings).
@immutable
class AnywhereExtendedDelegates {
  const AnywhereExtendedDelegates({
    this.openJumpAndPalette,
    this.openNewMenu,
    this.openFiles,
    this.openChanges,
    this.openWorktreeManager,
    this.openMachines,
    this.openSettings,
    this.buildHostKeyPromptModal,
    this.buildAuthPromptModal,
  });

  final Future<void> Function(
    BuildContext context, {
    bool startInPaletteMode,
  })? openJumpAndPalette;

  final Future<void> Function(
    BuildContext context, {
    String? machineId,
    String? spaceId,
    String? cwd,
  })? openNewMenu;

  final Future<void> Function(
    BuildContext context, {
    required String machineId,
    required String rootPath,
    String? highlightFilePath,
    int? highlightLine,
    int? highlightEndLine,
    void Function(String path)? onInsertPath,
  })? openFiles;

  final Future<void> Function(
    BuildContext context, {
    required String machineId,
    required String repoPath,
  })? openChanges;

  final Future<void> Function(
    BuildContext context, {
    required String machineId,
    required String repoPath,
    String? spaceId,
  })? openWorktreeManager;

  final Future<void> Function(BuildContext context)? openMachines;

  final Future<void> Function(BuildContext context)? openSettings;

  final Widget Function(
    BuildContext context,
    FfiHostKeyPrompt prompt,
  )? buildHostKeyPromptModal;

  final Widget Function(
    BuildContext context,
    FfiAuthPrompt prompt,
  )? buildAuthPromptModal;
}
