// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonSave => 'Save';

  @override
  String get commonClose => 'Close';

  @override
  String get commonBack => 'Back';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonRename => 'Rename';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonConnect => 'Connect';

  @override
  String get commonDisconnect => 'Disconnect';

  @override
  String get commonEdit => 'Edit';

  @override
  String get commonAdd => 'Add';

  @override
  String get commonOpen => 'Open';

  @override
  String get commonCopy => 'Copy';

  @override
  String get commonApply => 'Apply';

  @override
  String get commonSettings => 'Settings';

  @override
  String get commonNew => 'New';

  @override
  String get navInbox => 'Inbox';

  @override
  String get navSpaces => 'Spaces';

  @override
  String navInboxUnread(int count) {
    return 'Inbox, $count unread';
  }

  @override
  String get settingsLanguage => 'Language';

  @override
  String get languageSystem => 'System';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageChinese => '简体中文';

  @override
  String get themeSystem => 'System';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeLight => 'Light';

  @override
  String get statusNeedsYou => 'Needs you';

  @override
  String get statusDone => 'Done';

  @override
  String get statusWorking => 'Working';

  @override
  String get statusIdle => 'Idle';

  @override
  String get statusPinned => 'Pinned';

  @override
  String get ageNow => 'now';

  @override
  String ageSeconds(int n) {
    return '${n}s';
  }

  @override
  String ageMinutes(int n) {
    return '${n}m';
  }

  @override
  String ageHours(int n) {
    return '${n}h';
  }

  @override
  String ageDays(int n) {
    return '${n}d';
  }

  @override
  String ageMonths(int n) {
    return '${n}mo';
  }

  @override
  String get keybarDirectKeyboard => 'Direct keyboard';

  @override
  String get composeClose => 'Close compose';

  @override
  String get composeOpen => 'Compose prompt';

  @override
  String get keybarEscape => 'Escape';

  @override
  String get keybarControl => 'Control modifier';

  @override
  String get keybarAlt => 'Alt modifier';

  @override
  String get keybarTab => 'Tab';

  @override
  String get keybarShiftTab => 'Shift+Tab';

  @override
  String get keybarArrowsAndMacros => 'Arrow keys and macros';

  @override
  String get keybarLeft => 'Left arrow';

  @override
  String get keybarDown => 'Down arrow';

  @override
  String get keybarUp => 'Up arrow';

  @override
  String get keybarRight => 'Right arrow';

  @override
  String keybarRunMacro(String name) {
    return 'Run macro $name';
  }

  @override
  String get keybarReturn => 'Return';

  @override
  String keybarAnswer(int n) {
    return 'Answer $n';
  }

  @override
  String get keybarDeclineEscape => 'Decline with Escape';

  @override
  String get composeReply => 'Reply';

  @override
  String get composeVoiceDisabled => 'Voice dictation is disabled in Settings.';

  @override
  String get composeMicPermission =>
      'Microphone permission required for dictation.';

  @override
  String composeRemoveAttachment(String name) {
    return 'Remove $name';
  }

  @override
  String get composeHint => 'Write a message...';

  @override
  String get composePaste => 'Paste clipboard';

  @override
  String get composeAttachImage => 'Attach image';

  @override
  String get composeVoice => 'Voice dictation';

  @override
  String get composeSend => 'Send prompt';

  @override
  String get composeListening => 'Listening...';

  @override
  String get composeDraftSaved => 'Draft saved';

  @override
  String get terminalLinkDetected => 'Link detected';

  @override
  String get terminalCopyUrl => 'Copy URL';

  @override
  String get terminalToggleSidebar => 'Toggle sidebar';

  @override
  String get terminalPaneOverview => 'Multi-pane overview';

  @override
  String get terminalActions => 'Terminal actions';

  @override
  String get terminalSwitchObserve => 'Switch to Observe';

  @override
  String get terminalSwitchFitPhone => 'Switch to Fit Phone';

  @override
  String get terminalSearch => 'Search';

  @override
  String get terminalCopyMode => 'Copy Mode';

  @override
  String get terminalFiles => 'Files';

  @override
  String get terminalChanges => 'Changes';

  @override
  String get terminalWorktrees => 'Worktrees';

  @override
  String get terminalCommandPalette => 'Command Palette';

  @override
  String get terminalPasteImage => 'Paste Image';

  @override
  String get terminalReconnect => 'Reconnect';

  @override
  String get terminalScrollToBottom => 'Scroll to Bottom';

  @override
  String get terminalSearchHint => 'Search terminal...';

  @override
  String get terminalPreviousMatch => 'Previous match';

  @override
  String get terminalNextMatch => 'Next match';

  @override
  String get terminalCloseSearch => 'Close search';

  @override
  String get terminalSelectionStart => 'Drag selection start';

  @override
  String get terminalSelectionEnd => 'Drag selection end';

  @override
  String get terminalSelectLine => 'Select Line';

  @override
  String get terminalSelectAll => 'Select All';

  @override
  String get terminalExpandSelection => 'Expand';

  @override
  String get terminalClearSelection => 'Clear';

  @override
  String get overviewRenamePane => 'Rename Pane';

  @override
  String get overviewPaneName => 'Pane name';

  @override
  String get overviewRenameTab => 'Rename Tab';

  @override
  String get overviewTabName => 'Tab name';

  @override
  String get overviewRenameSpace => 'Rename Space';

  @override
  String get overviewSpaceName => 'Space name';

  @override
  String get overviewSwap => 'Swap';

  @override
  String get overviewSplitHorizontal => 'Split horizontal';

  @override
  String get overviewSplitVertical => 'Split vertical';

  @override
  String get overviewClosePane => 'Close pane';

  @override
  String get overviewNoPanes => 'No panes in this tab.';

  @override
  String get overviewSpaceFallback => 'Space';

  @override
  String get overviewNewTerminal => 'New terminal';

  @override
  String get overviewSpaceActions => 'Space actions';

  @override
  String get overviewNewTab => 'New tab';

  @override
  String get overviewLongPressRename => 'Long press to rename';

  @override
  String get spacesRecentClosedTabsTitle => 'Recent Closed Tabs';

  @override
  String get spacesCloseRecentTabs => 'Close recent tabs';

  @override
  String get spacesNoRecentTabs => 'No recently closed tabs.';

  @override
  String get spacesReopen => 'Reopen';

  @override
  String get spacesColorEmoji => 'Color & Leading Emoji';

  @override
  String get spacesMoveUp => 'Move Up';

  @override
  String get spacesMoveDown => 'Move Down';

  @override
  String get spacesDeleteSpace => 'Delete Space';

  @override
  String spacesDeleteTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String get spacesDeleteBody =>
      'This removes the Space and closes its tabs on the remote Core.';

  @override
  String get spacesRecentClosedTabs => 'Recent closed tabs';

  @override
  String get spacesRebuiltConnect => 'rebuilt · Connect';

  @override
  String get spacesLingerDisabled => 'Linger disabled';

  @override
  String get spacesFullDiskAccess => 'Full Disk Access needed';

  @override
  String get spacesWorktree => 'worktree';

  @override
  String spacesTabCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tabs',
      one: '1 tab',
    );
    return '$_temp0';
  }

  @override
  String spacesPaneCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count panes',
      one: '1 pane',
    );
    return '$_temp0';
  }

  @override
  String get spacesColorEmojiTitle => 'Space Color & Leading Emoji';

  @override
  String get spacesEmojiLabel => 'Optional Leading Emoji';

  @override
  String get spacesEmojiHint => 'Leave blank for monogram';

  @override
  String get shellWelcomeHeadline => 'Your agents,\nwherever you are.';

  @override
  String get shellWelcomeBody =>
      'See which agents need you, read what they did and answer them, over direct SSH.';

  @override
  String get shellConnectMachine => 'Connect a machine';

  @override
  String get shellTryDemo => 'Try the demo';

  @override
  String get shellSortInbox => 'Sort inbox';

  @override
  String get shellSelectToInspect => 'Select a Space or Agent to inspect';

  @override
  String shellUnread(String label, int count) {
    return '$label, $count unread';
  }

  @override
  String get shellJumpAndSearch => 'Jump and search';

  @override
  String get shellJumpHint => 'Jump to a terminal…';

  @override
  String get sidebarAddMachine => 'Add machine';

  @override
  String get sidebarBackToSpaces => 'Back to Spaces';

  @override
  String get sidebarBackToTabs => 'Back to Tabs';

  @override
  String get inboxPin => 'Pin';

  @override
  String get inboxUnpin => 'Unpin';

  @override
  String get inboxMarkRead => 'Mark Read';

  @override
  String get inboxMarkUnread => 'Mark Unread';

  @override
  String get inboxWakeTab => 'Wake Tab';

  @override
  String get inboxSettleTab => 'Settle Tab';

  @override
  String get inboxInterruptEsc => 'Interrupt (Esc)';

  @override
  String get inboxInterrupt => 'Interrupt';

  @override
  String inboxPeekSubAgents(int count) {
    return 'Peek Sub-agents ($count)';
  }

  @override
  String get inboxEmptyTitle => 'All agents are quiet';

  @override
  String get inboxEmptyBody =>
      'Active coding agents across connected machines appear here.';

  @override
  String subAgentCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sub-agents',
      one: '1 sub-agent',
    );
    return '$_temp0';
  }

  @override
  String inboxSubAgentsNeedYou(int count) {
    return '$count needs you';
  }

  @override
  String inboxSubAgentsWorking(int count) {
    return '$count working';
  }

  @override
  String get subAgentClose => 'Close sub-agents';

  @override
  String get subAgentKept => 'Kept';

  @override
  String get subAgentParked => 'Parked';

  @override
  String get subAgentPeek => 'Peek';

  @override
  String get subAgentKeep => 'Keep';

  @override
  String get subAgentPark => 'Park';

  @override
  String get uiNeedsAttention => 'Needs attention';

  @override
  String uiAttentionCount(int count) {
    return '$count needs attention';
  }

  @override
  String get uiExitDemo => 'Exit demo';

  @override
  String get uiDemo => 'Demo';

  @override
  String get alertDismiss => 'Dismiss alert';

  @override
  String get jumpSearchCommandsHint => 'Search commands...';

  @override
  String get jumpSearchHint => 'Jump to a terminal...';

  @override
  String get jumpClearSearch => 'Clear search';

  @override
  String get jumpGroupCommands => 'COMMANDS';

  @override
  String get jumpGroupMatches => 'MATCHES';

  @override
  String get jumpLoading => 'Space loading...';

  @override
  String get jumpMachineKind => 'Machine';

  @override
  String get jumpSpaceKind => 'Space';

  @override
  String get jumpNoMatches => 'No matching terminals, spaces, or sub-agents.';

  @override
  String get paletteZoomIn => 'Zoom In Terminal';

  @override
  String get paletteZoomOut => 'Zoom Out Terminal';

  @override
  String get paletteZoomReset => 'Reset Terminal Zoom';

  @override
  String paletteZoomResetSubtitle(String size) {
    return 'Reset font size to $size sp';
  }

  @override
  String paletteSwitchTheme(String theme) {
    return 'Switch Theme: $theme';
  }

  @override
  String get paletteAppearance => 'Appearance';

  @override
  String get paletteNextAgent => 'Next Actionable Agent';

  @override
  String get paletteNextAgentSubtitle => 'Jump to next item in Inbox order';

  @override
  String get palettePrevAgent => 'Previous Actionable Agent';

  @override
  String get palettePrevAgentSubtitle => 'Jump to previous item in Inbox order';

  @override
  String get paletteDemoEnable => 'Enable Demo Mode';

  @override
  String get paletteDemoDisable => 'Disable Demo Mode';

  @override
  String get paletteDemoSubtitle => 'Toggle interactive offline demo spaces';

  @override
  String get paletteOpenMachines => 'Open Machines';

  @override
  String get paletteOpenMachinesSubtitle =>
      'SSH profiles, Jump Hosts, credentials & readiness';

  @override
  String get paletteOpenSettings => 'Open Settings';

  @override
  String get paletteOpenSettingsSubtitle =>
      'Appearance, Ghostty themes, font, key bar & dictation';

  @override
  String get paletteNewTerminal => 'New Terminal / Agent';

  @override
  String get paletteNewTerminalSubtitle =>
      'Launch installed agent, template, command, or Space';

  @override
  String get paletteOpenFiles => 'Open Remote Files';

  @override
  String get paletteOpenFilesSubtitle => 'Browse active Space directory';

  @override
  String get paletteOpenChanges => 'Open Remote Changes & Commit';

  @override
  String get paletteOpenChangesSubtitle => 'Inspect git status, diff & commit';

  @override
  String get paletteWorktrees => 'Manage Git Worktrees';

  @override
  String get paletteWorktreesSubtitle =>
      'New, open, or remove linked worktrees';

  @override
  String get paletteReopenTab => 'Reopen Recent Tab';

  @override
  String get paletteReopenTabSubtitle => 'Restore the most recently closed Tab';

  @override
  String get paletteNoMatches => 'No matching commands.';

  @override
  String get paletteSwitchToJump => 'Switch to Jump';

  @override
  String get paletteSwitchToCommands => 'Switch to Commands';

  @override
  String get newMenuConnectFirst =>
      'Connect a Machine first to discover Agents and Templates.';

  @override
  String get newMenuTitle => 'New Terminal / Agent';

  @override
  String get newMenuNoMachine => 'No connected Machine';

  @override
  String get newMenuStale => 'Stale';

  @override
  String get newMenuCached => 'Cached';

  @override
  String get newMenuRefresh => 'Refresh installed agents and templates';

  @override
  String get newMenuActionFailed => 'Action failed';

  @override
  String get newMenuLoading => 'Loading cached agents and templates...';

  @override
  String get newMenuDefaultShell => 'Default Shell (Terminal)';

  @override
  String newMenuDefaultShellSubtitle(String folder) {
    return 'Open default login shell in $folder';
  }

  @override
  String get newMenuInstalledAgents => 'Installed Agents';

  @override
  String get newMenuNoInstalledAgents =>
      'No installed agent CLIs reported on this Machine.';

  @override
  String get newMenuNotDetected => 'Not Detected on Machine';

  @override
  String get newMenuTemplates => 'Templates';

  @override
  String get newMenuNoTemplates =>
      'No agent Templates configured on this Machine.';

  @override
  String get newMenuCustomCommand => 'Custom Command';

  @override
  String get newMenuCommand => 'Command';

  @override
  String get newMenuCommandHint => 'e.g. zsh, claude, or cargo test';

  @override
  String get newMenuCommandRequired => 'Enter a command to launch';

  @override
  String get newMenuWorkingDirectory => 'Working Directory (optional)';

  @override
  String get newMenuLaunch => 'Launch Terminal';

  @override
  String get newMenuSpaceActions => 'Space & Worktree Actions';

  @override
  String get newMenuNewSpace => 'New Space';

  @override
  String get newMenuNewWorktree => 'New Worktree';

  @override
  String get newMenuOpenWorktree => 'Open Worktree';

  @override
  String get newMenuInstalled => 'Installed';

  @override
  String get newMenuNotInstalled => 'Not Installed';

  @override
  String get newMenuSpaceName => 'Space Name';

  @override
  String get newMenuSpaceNameHint => 'e.g. billing-api';

  @override
  String get newMenuRequired => 'Required';

  @override
  String get newMenuRemoteFolder => 'Remote Folder';

  @override
  String get newMenuEmoji => 'Leading Emoji (optional)';

  @override
  String get newMenuEmojiHelper => 'Optional user-chosen Space avatar badge';

  @override
  String get newMenuIdentityTone => 'Identity tone';

  @override
  String newMenuSpaceColor(String color) {
    return 'Space color $color';
  }

  @override
  String get newMenuCreateSpace => 'Create Space';

  @override
  String get worktreeAttached => 'Attached worktree as nested Space.';

  @override
  String worktreeCreated(String name) {
    return 'Created worktree $name and nested Space.';
  }

  @override
  String worktreeRemoved(String name) {
    return 'Removed worktree $name.';
  }

  @override
  String get worktreeTitle => 'Git Worktrees';

  @override
  String get worktreeRefresh => 'Refresh worktrees';

  @override
  String get worktreeNew => 'New Worktree';

  @override
  String get worktreeOpenByPath => 'Open by Path';

  @override
  String get worktreeOperationFailed => 'Worktree operation failed';

  @override
  String get worktreeSection => 'Worktrees';

  @override
  String get worktreeLoading => 'Loading worktrees...';

  @override
  String get worktreeEmpty => 'No git worktrees found for this folder.';

  @override
  String get worktreeMain => 'Main';

  @override
  String get worktreeLinked => 'Linked';

  @override
  String get worktreeLocked => 'Locked';

  @override
  String get worktreeLockedTitle => 'Locked worktree';

  @override
  String worktreeLockReason(String reason) {
    return 'Lock reason: $reason';
  }

  @override
  String get worktreeOpenAsSpace => 'Open as Space';

  @override
  String get worktreeRemove => 'Remove';

  @override
  String get worktreeOpenExisting => 'Open Existing Worktree';

  @override
  String get worktreePath => 'Worktree Path';

  @override
  String get worktreePathRequired => 'Enter a worktree path';

  @override
  String get worktreeCreateFailed => 'Create failed';

  @override
  String get worktreeBranchName => 'Branch Name';

  @override
  String get worktreeBranchHint => 'e.g. feat/retry-jitter';

  @override
  String get worktreeBranchRequired => 'Branch name required';

  @override
  String get worktreeBaseRef => 'Base Ref (optional)';

  @override
  String get worktreeBaseRefHint => 'e.g. main or origin/main';

  @override
  String get worktreeTargetDir => 'Target Directory Path';

  @override
  String get worktreeTargetDirHelper => 'Auto-slugified from branch name';

  @override
  String get worktreeCreating => 'Creating...';

  @override
  String get worktreeCreate => 'Create Worktree';

  @override
  String get worktreeRemoveTitle => 'Remove Worktree';

  @override
  String get worktreeRemoveFailed => 'Removal failed';

  @override
  String get worktreeMainCannotRemove => 'Main worktree cannot be removed';

  @override
  String get worktreeOnlyLinked => 'Only linked worktrees can be deleted.';

  @override
  String get worktreeDirty => 'Dirty working tree';

  @override
  String get worktreeDirtyBody =>
      'Uncommitted changes or untracked files exist and will be permanently lost.';

  @override
  String get worktreeUnpushed => 'Unpushed nested submodules';

  @override
  String worktreeUnpushedBody(String names) {
    return 'Submodules have unpushed commits: $names';
  }

  @override
  String get worktreeLockedFirst => 'Worktree is locked — unlock first';

  @override
  String worktreeLockedBody(String reason) {
    return 'Lock reason: $reason. Run `git worktree unlock` before removing; Force Remove is disabled while locked.';
  }

  @override
  String get worktreeConfirmForce => 'Confirm Force Remove';

  @override
  String get worktreeConfirmForceBody =>
      'Override safety guards and permanently discard local worktree state.';

  @override
  String get worktreeClean => 'Worktree is clean';

  @override
  String get worktreeCleanBody =>
      'No dirty files, unpushed submodules, or locks detected.';

  @override
  String get worktreeForceRemove => 'Force Remove';

  @override
  String get filesCopiedPath => 'Copied path to clipboard';

  @override
  String get filesInsertedPath => 'Inserted path into terminal';

  @override
  String get filesSentPath => 'Sent path to active terminal';

  @override
  String get filesPreviewTitle => 'File Preview';

  @override
  String get filesTitle => 'Remote Files';

  @override
  String get filesBack => 'Back to file tree';

  @override
  String get filesError => 'Remote file error';

  @override
  String get filesListing => 'Listing remote directory...';

  @override
  String get filesTruncated => 'Directory listing truncated';

  @override
  String get filesTruncatedBody =>
      'Showing up to 500 entries per folder (5,000 total cap). Open a subdirectory to inspect deeper paths.';

  @override
  String get filesEmpty => 'Directory is empty.';

  @override
  String get filesLoadingPreview => 'Loading file preview...';

  @override
  String filesLines(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '1 line',
    );
    return '$_temp0';
  }

  @override
  String get filesInsertPath => 'Insert path into terminal';

  @override
  String get filesCopyPath => 'Copy Path';

  @override
  String get filesPreviewTruncated => 'Preview truncated at 400 KiB';

  @override
  String get filesPreviewTruncatedBody =>
      'Read-only preview displays the first 400 KiB of the file.';

  @override
  String get filesBinary => 'Binary file cannot be previewed';

  @override
  String get filesBinaryBody =>
      'You can still copy or insert its remote path into the terminal.';

  @override
  String get changesDiffTitle => 'Unified Diff';

  @override
  String get changesTitle => 'Remote Changes';

  @override
  String get changesBack => 'Back to changed files';

  @override
  String get changesRefresh => 'Refresh repository status';

  @override
  String get changesFailed => 'Git operation failed';

  @override
  String changesCommitted(String hash) {
    return 'Committed $hash';
  }

  @override
  String get changesDetached => 'HEAD (detached)';

  @override
  String changesDirty(int count) {
    return '$count dirty';
  }

  @override
  String changesSummary(int staged, int unstaged, int untracked) {
    return '$staged staged · $unstaged unstaged · $untracked untracked';
  }

  @override
  String get changesLoading => 'Inspecting repository changes...';

  @override
  String get changesClean => 'Working tree is clean.';

  @override
  String get changesTruncated => 'Changed files list truncated';

  @override
  String get changesTruncatedBody =>
      'Repository has more modified files than the display cap.';

  @override
  String get changesStaged => 'staged';

  @override
  String get changesUnstaged => 'unstaged';

  @override
  String get changesUntracked => 'untracked';

  @override
  String get changesBinaryTag => 'binary';

  @override
  String get changesLoadingDiff => 'Loading unified diff...';

  @override
  String get changesDiffTruncated => 'Diff truncated at 1500 lines';

  @override
  String get changesDiffTruncatedBody =>
      'Large diff output is capped at 1500 lines for mobile rendering.';

  @override
  String get changesBinary => 'Binary file changed';

  @override
  String get changesBinaryBody => 'Text diff is unavailable for binary assets.';

  @override
  String get changesCommitHint => 'Commit message...';

  @override
  String get changesCommitting => 'Committing...';

  @override
  String get changesCommit => 'Stage all & Commit';

  @override
  String appUnlockKeyFor(String name) {
    return 'Unlock key for $name';
  }

  @override
  String get appStartFailed => 'Unable to start anywhere core';
}
