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
  String get navMachines => 'Machines';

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
  String get keybarLeft => 'Left arrow';

  @override
  String get keybarDown => 'Down arrow';

  @override
  String get keybarUp => 'Up arrow';

  @override
  String get keybarRight => 'Right arrow';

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
  String get terminalResetLayout => 'Reset layout';

  @override
  String terminalResetLayoutWithZoom(int percent) {
    return '$percent% · Reset';
  }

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

  @override
  String get settingsError => 'Settings error';

  @override
  String get settingsSectionMachines => 'Machines';

  @override
  String get settingsAddMachine => 'Add machine';

  @override
  String get settingsSectionLook => 'Look';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsTerminalTheme => 'Terminal theme';

  @override
  String get settingsFont => 'Font';

  @override
  String get settingsSectionInput => 'Input';

  @override
  String get settingsDictation => 'Dictation';

  @override
  String get settingsSectionMore => 'More';

  @override
  String get settingsDemoMode => 'Demo mode';

  @override
  String get settingsAlertsBackup => 'Alerts & backup';

  @override
  String get settingsAbout => 'About & licenses';

  @override
  String get settingsMachineJump => 'jump';

  @override
  String get settingsMachineDirect => 'direct';

  @override
  String get settingsMachineConnecting => 'connecting';

  @override
  String get settingsMachineDegraded => 'degraded';

  @override
  String get settingsMachineAuth => 'auth';

  @override
  String get settingsMachineVerify => 'verify';

  @override
  String get settingsMachineOffline => 'offline';

  @override
  String get dictationOnDevice => 'On-device';

  @override
  String get dictationSystem => 'System';

  @override
  String get dictationOff => 'Off';

  @override
  String get appearanceGhosttyApplied =>
      'Applied custom Ghostty terminal theme.';

  @override
  String get appearancePasteGhosttyButton =>
      'Paste / Import Ghostty Theme Config';

  @override
  String get appearanceFontFamily => 'Terminal font family';

  @override
  String get appearanceFontSize => 'Font size';

  @override
  String get appearanceLigatures => 'Programming ligatures';

  @override
  String get appearanceContrastBoost => 'Contrast boost';

  @override
  String get appearanceContrastBoostHint =>
      'Increase minimum text contrast in terminal';

  @override
  String get appearanceScrollSpeed => 'Scroll speed';

  @override
  String get appearanceGhosttyDialogTitle => 'Paste Ghostty Theme Config';

  @override
  String get appearanceGhosttyPreview => 'Preview · fg/bg/cursor';

  @override
  String get appearanceImportThemeFile => 'Import Theme File';

  @override
  String get appearanceGhosttyLines => 'Ghostty Theme Lines';

  @override
  String get appearanceApplyTheme => 'Apply Theme';

  @override
  String get appearanceZoomOut => 'Zoom Out';

  @override
  String get appearanceZoomReset => 'Reset';

  @override
  String get appearanceZoomIn => 'Zoom In';

  @override
  String get dictationSystemHint => 'Platform voice recognition';

  @override
  String get dictationOnDeviceHint => 'Local offline speech model';

  @override
  String get dictationOffHint => 'Disable voice dictation';

  @override
  String get dictationWifiOnly => 'Wi-Fi only model download';

  @override
  String get dictationPrepareModel => 'Prepare Offline Model';

  @override
  String get dictationWifiRequired => 'Wi-Fi required for offline speech model';

  @override
  String get dictationWifiRequiredBody =>
      'Connect to Wi-Fi or turn off the Wi-Fi-only download guard to download the on-device speech pack.';

  @override
  String get dictationStatusReady => 'Ready';

  @override
  String get dictationStatusDownloading => 'Downloading';

  @override
  String get dictationStatusNeedsWifi => 'Needs Wi-Fi';

  @override
  String get dictationStatusNotInstalled => 'Not Installed';

  @override
  String get backupExportTitle => 'Export Config JSON';

  @override
  String get backupNonSecretTitle => 'Non-secret backup only';

  @override
  String get backupNonSecretBody =>
      'Private keys, passphrases, and CA certificates are excluded from JSON export.';

  @override
  String get backupCopyJson => 'Copy JSON';

  @override
  String get backupImported => 'Imported configuration JSON.';

  @override
  String get alertsSection => 'Alerts';

  @override
  String get alertsSounds => 'Alert sounds';

  @override
  String get alertsMuteAll => 'Mute all alerts';

  @override
  String get alertsPreviewBlocked => 'Preview Blocked';

  @override
  String get alertsPreviewDone => 'Preview Done';

  @override
  String get backupSection => 'Worktree & config backup';

  @override
  String get backupWorktreeDir => 'Default worktree directory';

  @override
  String get backupWorktreeSaved => 'Saved default worktree directory.';

  @override
  String get backupImportTitle => 'Import Config JSON';

  @override
  String get backupInvalidJson => 'Invalid JSON';

  @override
  String get backupPickFile => 'Pick JSON File';

  @override
  String get backupPasteJson => 'Paste Config JSON';

  @override
  String get backupExpectedObject => 'Expected a JSON object';

  @override
  String get backupImport => 'Import';

  @override
  String get settingsAboutTagline =>
      'Mobile terminal & coding-agent client for herdr-core.';

  @override
  String settingsAboutVersion(String version) {
    return 'Version $version';
  }

  @override
  String settingsAboutEngine(String engine) {
    return 'Terminal engine: $engine';
  }

  @override
  String get settingsAboutLicenses => 'Licenses';

  @override
  String get machinesProfileSaved => 'Saved SSH Profile.';

  @override
  String get machinesJumpHostSaved => 'Saved Jump Host.';

  @override
  String get machinesTitle => 'Machines & SSH';

  @override
  String get machinesRefresh => 'Refresh machines and readiness';

  @override
  String get machinesTabMachines => 'Machines';

  @override
  String get machinesTabJumpHosts => 'Jump hosts';

  @override
  String get machinesTabJumpHostsSemantics => 'Jump Hosts';

  @override
  String get machinesTabCredentials => 'Credentials';

  @override
  String get machinesTabImport => 'Import';

  @override
  String get machinesTabImportSemantics => 'Import and Discover';

  @override
  String get machinesAddProfile => 'Add SSH profile';

  @override
  String get machinesEmpty =>
      'No machines yet. Add an SSH profile or import ~/.ssh/config.';

  @override
  String get machinesError => 'Machine error';

  @override
  String machinesVia(String name) {
    return 'via $name';
  }

  @override
  String get machinesRebuiltHint => 'rebuilt · reconnect';

  @override
  String machinesSameCoreAs(String name) {
    return 'Same Core as $name, shown there. To use both, give one its own HC_SESSION under Advanced.';
  }

  @override
  String get machinesDeleteProfile => 'Delete SSH Profile';

  @override
  String get machinesFdaTitle => 'macOS Full Disk Access Required';

  @override
  String get machinesLingerTitle => 'Linux loginctl Linger Disabled';

  @override
  String machinesFdaBody(String binary) {
    return 'Grant Full Disk Access to $binary so agents can access protected folders.';
  }

  @override
  String machinesLingerBody(String user) {
    return 'Enable linger for $user so Core stays alive after SSH disconnects.';
  }

  @override
  String get machinesThisUser => 'this user';

  @override
  String get machinesCopyFix => 'Copy fix command';

  @override
  String get machinesFixCopied => 'Copied readiness command to clipboard.';

  @override
  String get machinesAddJumpHost => 'Add jump host';

  @override
  String get machinesJumpHostsHeader => 'Jump hosts · max 1 hop';

  @override
  String get machinesJumpHostsEmpty =>
      'No jump hosts yet. Add one to reach machines behind a bastion.';

  @override
  String get machinesEditJumpHost => 'Edit Jump Host';

  @override
  String get machinesDeleteJumpHost => 'Delete Jump Host';

  @override
  String get machinesAddEasyTier => 'Add EasyTier network';

  @override
  String get machinesEasyTierHeader => 'EasyTier · in-app only';

  @override
  String get machinesEasyTierEmpty =>
      'No EasyTier networks yet. Traffic stays strictly inside Anywhere with no system VPN.';

  @override
  String get machinesEasyTierSaved => 'EasyTier network saved.';

  @override
  String get machinesEditEasyTier => 'Edit EasyTier network';

  @override
  String get machinesDeleteEasyTier => 'Delete EasyTier network';

  @override
  String machinesViaEasyTier(String name) {
    return 'via EasyTier $name';
  }

  @override
  String machinesEasyTierPeersCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count peers',
      one: '1 peer',
    );
    return '$_temp0';
  }

  @override
  String get machinesStateConnected => 'connected';

  @override
  String get machinesStateDegraded => 'degraded';

  @override
  String get machinesStateAuthPaused => 'auth paused';

  @override
  String get machinesStateSuspended => 'suspended';

  @override
  String get machinesStateConnectingJump => 'connecting jump';

  @override
  String get machinesStateConnecting => 'connecting';

  @override
  String get machinesStateVerifyingHostKey => 'verifying host key';

  @override
  String get machinesStateAuthenticating => 'authenticating';

  @override
  String get machinesStateHandshaking => 'handshaking';

  @override
  String get machinesStateOffline => 'offline';

  @override
  String get profileAdvanced => 'ADVANCED';

  @override
  String get profileHost => 'Host';

  @override
  String get profileHostHint => 'IP or hostname';

  @override
  String get profileRequired => 'Required';

  @override
  String get profilePort => 'Port';

  @override
  String get signInMethod => 'Sign in with';

  @override
  String get signInPassword => 'Password';

  @override
  String get signInKey => 'Key';

  @override
  String get signInAsk => 'Ask each time';

  @override
  String get signInPasswordRequired => 'Enter the password';

  @override
  String get signInPasswordSaved => 'Saved. Leave blank to keep it.';

  @override
  String get signInShowPassword => 'Show password';

  @override
  String get signInHidePassword => 'Hide password';

  @override
  String get signInPasswordHelper =>
      'Kept in this device\'s secure storage, never in plain text.';

  @override
  String get signInAskHelper =>
      'You\'ll type a password or code each time you connect. Nothing is saved.';

  @override
  String get signInKeyRequired => 'Choose a key';

  @override
  String get signInNoKeys => 'No keys yet. Add one under Credentials.';

  @override
  String get profileNewTitle => 'New SSH profile';

  @override
  String get profileEditTitle => 'Edit SSH profile';

  @override
  String get profileSectionMachine => 'Machine';

  @override
  String get profileName => 'Name';

  @override
  String get profileNameHint => 'e.g. gpu-box';

  @override
  String get profileNameRequired => 'Name required';

  @override
  String get profileUsername => 'Username';

  @override
  String get profileUsernameHint => 'e.g. ubuntu';

  @override
  String get profileUsernameRequired => 'Username required';

  @override
  String get profileSectionRoute => 'Route';

  @override
  String get profileJumpHost => 'Jump host';

  @override
  String get profileJumpHostHelper => 'Direct, or through one jump host.';

  @override
  String get profileDirect => 'Direct (0-hop)';

  @override
  String get profileSectionAuth => 'Authentication';

  @override
  String get profileHcSession => 'HC_SESSION override';

  @override
  String get profileOptional => 'Optional';

  @override
  String get profileHerdrBin => 'herdr-core binary';

  @override
  String get profileHerdrBinHint => 'Optional path override';

  @override
  String get profileEnabled => 'Enabled';

  @override
  String get jumpHostNewTitle => 'New jump host';

  @override
  String get jumpHostEditTitle => 'Edit jump host';

  @override
  String get jumpHostSection => 'Jump host';

  @override
  String get jumpHostNameHint => 'e.g. corp-jump';

  @override
  String get profileEasyTierNetwork => 'EasyTier network';

  @override
  String get profileEasyTierHelper =>
      'Optional in-app overlay; never affects other apps.';

  @override
  String get profileEasyTierNone => 'None (Direct network)';

  @override
  String get easyTierNewTitle => 'New EasyTier network';

  @override
  String get easyTierEditTitle => 'Edit EasyTier network';

  @override
  String get easyTierSectionNetwork => 'Network';

  @override
  String get easyTierNameHint => 'e.g. home-mesh';

  @override
  String get easyTierNetworkName => 'Network name';

  @override
  String get easyTierNetworkNameHint => 'e.g. my-lab-mesh';

  @override
  String get easyTierNetworkNameRequired => 'Network name required';

  @override
  String get easyTierNetworkSecret => 'Network secret';

  @override
  String get easyTierNetworkSecretSaved =>
      'Saved in vault. Leave blank to keep it.';

  @override
  String get easyTierNetworkSecretHelper =>
      'Stored in device vault. Use a strong passphrase.';

  @override
  String get easyTierPeers => 'Peer URLs';

  @override
  String get easyTierPeersHint => 'tcp://peer.example.com:11010';

  @override
  String get easyTierPeersHelper =>
      'One per line. Allowed: tcp://, udp://, ws://, wss://';

  @override
  String get easyTierPeersRequired =>
      'Enter at least one valid peer URL (tcp/udp/ws/wss)';

  @override
  String get easyTierSectionSecurity => 'Security & Routing';

  @override
  String get easyTierEncryption => 'Encryption';

  @override
  String get easyTierIpv4 => 'Static IPv4 (CIDR)';

  @override
  String get easyTierIpv4Hint => 'Leave blank for DHCP (e.g. 10.144.144.2/24)';

  @override
  String get easyTierIpv4Invalid => 'Use CIDR format like 10.144.144.2/24';

  @override
  String get easyTierDisableP2p => 'Relay only (disable P2P)';

  @override
  String get easyTierStunServers => 'Custom STUN servers (optional)';

  @override
  String get easyTierStunServersHint =>
      'Leave blank to disable STUN (e.g. stun.example.com:3478)';

  @override
  String get easyTierStunServersHelper =>
      'Blank disables all STUN traffic (never contacts easytier.cn). One host or host:port per line.';

  @override
  String get easyTierStunServersInvalid =>
      'Use host or host:port (txt: and URL schemes are disallowed)';

  @override
  String get easyTierInAppNotice =>
      'Runs strictly inside Anywhere (no TUN, no VpnService, no local ports).';

  @override
  String get authFieldPassphrase => 'Key Passphrase';

  @override
  String get authFieldPassword => 'SSH Password';

  @override
  String get authFieldCode => 'Verification Code';

  @override
  String get authHopJumpHost => 'Jump Host';

  @override
  String get authHopTarget => 'Target';

  @override
  String get authKindPassphrase => 'Passphrase';

  @override
  String get authKindPassword => 'Password';

  @override
  String get authKindInteractive => 'MFA / Interactive';

  @override
  String get authTitle => 'SSH Authentication';

  @override
  String get authShowValue => 'Show value';

  @override
  String get authHideValue => 'Hide value';

  @override
  String get authMemoryOnly =>
      'Entered secrets stay in memory only and are never written to SQLite.';

  @override
  String get authSubmit => 'Authenticate';

  @override
  String get hostKeyTitle => 'Verify Host Key';

  @override
  String get hostKeyHost => 'Host';

  @override
  String get hostKeyAlgorithm => 'Algorithm';

  @override
  String get hostKeyFingerprint => 'SHA-256 fingerprint';

  @override
  String get hostKeyPreviousFingerprint => 'Previously trusted fingerprint';

  @override
  String get hostKeyCertificate => 'OpenSSH Host Certificate';

  @override
  String get hostKeyAnyPrincipal => '(any)';

  @override
  String get hostKeyReject => 'Reject';

  @override
  String get hostKeyAcceptOnce => 'Accept Once';

  @override
  String get hostKeyReplaceTrust => 'Replace & Trust Key';

  @override
  String get hostKeyAcceptTrust => 'Accept & Trust';

  @override
  String get hostKeyUnknownTitle => 'Unknown host key';

  @override
  String get hostKeyUnknownBody =>
      'Verify this fingerprint out-of-band before trusting the remote Machine.';

  @override
  String get hostKeyChangedTitle => 'Host key changed — possible MITM warning';

  @override
  String get hostKeyChangedBody =>
      'The presented key differs from your saved known_hosts entry. Only proceed if you intentionally rebuilt this host.';

  @override
  String get hostKeyRevokedTitle => 'Host key is revoked';

  @override
  String get hostKeyRevokedBody =>
      'This key is explicitly revoked in known_hosts. Accepting is disabled for your protection.';

  @override
  String get hostKeyCertInvalidTitle => 'Host certificate validation failed';

  @override
  String get hostKeyCertInvalidBody =>
      'The presented OpenSSH host certificate is expired, untrusted, or does not match the hostname.';

  @override
  String get importerNeedConfig => 'Paste or pick an ~/.ssh/config file first.';

  @override
  String importerImported(int jumpHosts, int profiles) {
    String _temp0 = intl.Intl.pluralLogic(
      jumpHosts,
      locale: localeName,
      other: '$jumpHosts jump hosts',
      one: '1 jump host',
    );
    String _temp1 = intl.Intl.pluralLogic(
      profiles,
      locale: localeName,
      other: '$profiles SSH profiles',
      one: '1 SSH profile',
    );
    return 'Imported $_temp0 and $_temp1.';
  }

  @override
  String get importerNeedMachine =>
      'Connect at least one Machine to run 3-source discovery.';

  @override
  String importerAdded(String name) {
    return 'Added \"$name\" as an SSH Profile.';
  }

  @override
  String get importerFailed => 'Operation failed';

  @override
  String get importerSection => '~/.ssh/config Single-Hop Importer';

  @override
  String get importerDescription =>
      'Imports direct (0-hop) and single Jump Host (1-hop) entries. Multi-hop chains (>1 jump) are listed as skipped.';

  @override
  String get importerPasteConfig => 'Paste ~/.ssh/config';

  @override
  String get importerPickFile => 'Pick File';

  @override
  String get importerParsing => 'Parsing...';

  @override
  String get importerParse => 'Parse Config';

  @override
  String importerImportable(int profiles, int jumpHosts) {
    String _temp0 = intl.Intl.pluralLogic(
      profiles,
      locale: localeName,
      other: '$profiles profiles',
      one: '1 profile',
    );
    String _temp1 = intl.Intl.pluralLogic(
      jumpHosts,
      locale: localeName,
      other: '$jumpHosts jump hosts',
      one: '1 jump host',
    );
    return 'Importable: $_temp0 · $_temp1';
  }

  @override
  String get importerJumpHostBadge => 'Jump Host';

  @override
  String get importerOneHop => '1-hop';

  @override
  String get importerDirect => 'Direct';

  @override
  String importerSkipped(int count) {
    return 'Skipped entries ($count)';
  }

  @override
  String get importerImporting => 'Importing...';

  @override
  String importerImportAll(int profiles, int jumpHosts) {
    String _temp0 = intl.Intl.pluralLogic(
      profiles,
      locale: localeName,
      other: '$profiles profiles',
      one: '1 profile',
    );
    String _temp1 = intl.Intl.pluralLogic(
      jumpHosts,
      locale: localeName,
      other: '$jumpHosts jump hosts',
      one: '1 jump host',
    );
    return 'Import $_temp0 & $_temp1';
  }

  @override
  String get importerDiscoverySection => '3-Source Cascade Discovery';

  @override
  String get importerDiscoveryDescription =>
      'Merges hc machine, remote ~/.ssh/config, and tailscale status --json from a connected Machine.';

  @override
  String get importerSeedMachine => 'Discovery Seed Machine';

  @override
  String get importerDiscovering => 'Discovering...';

  @override
  String get importerDiscover => 'Discover Machines';

  @override
  String get importerAddAsProfile => 'Add as SSH Profile';

  @override
  String get credentialsKeyGenerated => 'Key Generated';

  @override
  String get credentialsStoredInVault =>
      'Private key is stored strictly inside the platform CredentialVault.';

  @override
  String get credentialsFingerprint => 'SHA-256 fingerprint';

  @override
  String get credentialsPublicKey => 'Public key (OpenSSH)';

  @override
  String get credentialsDone => 'Done';

  @override
  String get credentialsCopyPublicKey => 'Copy Public Key';

  @override
  String get credentialsImported =>
      'Imported SSH credential into CredentialVault.';

  @override
  String credentialsCertReplacedReconnecting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count paused machines',
      one: '1 paused machine',
    );
    return 'Replaced OpenSSH CA certificate in-place and reconnecting $_temp0.';
  }

  @override
  String get credentialsCertReplaced =>
      'Replaced OpenSSH CA certificate in-place (private key untouched).';

  @override
  String get credentialsInspectPrompt => 'Inspect certificate';

  @override
  String credentialsNoCert(String label) {
    return 'No OpenSSH CA certificate attached to $label.';
  }

  @override
  String get credentialsCertTitle => 'OpenSSH CA Certificate';

  @override
  String credentialsDeleted(String label) {
    return 'Deleted credential $label.';
  }

  @override
  String get credentialsGenerateKey => 'Generate key';

  @override
  String get credentialsImportKey => 'Import key';

  @override
  String get credentialsError => 'Credential error';

  @override
  String get credentialsHeader => 'Credentials & CA certificates';

  @override
  String get credentialsEmpty =>
      'No SSH credentials stored yet. Generate an Ed25519 keypair or import an existing key and OpenSSH CA certificate.';

  @override
  String credentialsPublicKeyCopied(String label) {
    return 'Copied public key for $label.';
  }

  @override
  String credentialsCopyIdCopied(String label) {
    return 'Copied ssh-copy-id / authorized_keys command for $label.';
  }

  @override
  String get credentialsCopySshCopyId => 'Copy ssh-copy-id';

  @override
  String get credentialsReplaceCert => 'Replace CA Cert';

  @override
  String get credentialsAttachCert => 'Attach CA Cert';

  @override
  String get credentialsInspectCert => 'Inspect Cert';

  @override
  String get credentialsDelete => 'Delete credential';

  @override
  String get credentialsNotYetValid => 'Not Yet Valid';

  @override
  String get credentialsExpired => 'Expired';

  @override
  String credentialsExpiring(String duration) {
    return 'Expiring $duration';
  }

  @override
  String get credentialsValid => 'Valid';

  @override
  String get credentialsKeygenTitle => 'Generate SSH Keypair';

  @override
  String get credentialsKeygenFailed => 'Keygen failed';

  @override
  String get credentialsLabel => 'Credential Label';

  @override
  String get credentialsLabelRequired => 'Label required';

  @override
  String get credentialsKeyComment => 'Key Comment';

  @override
  String get credentialsPassphraseOptional => 'Passphrase (optional)';

  @override
  String get credentialsRequireBiometric => 'Require Biometric Unlock';

  @override
  String get credentialsGenerating => 'Generating...';

  @override
  String get credentialsGenerate => 'Generate';

  @override
  String get credentialsImportTitle => 'Import SSH Key / CA Cert';

  @override
  String get credentialsImportFailed => 'Import failed';

  @override
  String get credentialsPickKeyFile => 'Pick Key File';

  @override
  String get credentialsPasteClipboard => 'Paste Clipboard';

  @override
  String get credentialsPrivateKey => 'Private Key PEM / QR Payload';

  @override
  String get credentialsPrivateKeyRequired => 'Private key required';

  @override
  String get credentialsCertOptional => 'OpenSSH CA certificate (optional)';

  @override
  String get credentialsPickCert => 'Pick Cert';

  @override
  String get credentialsImporting => 'Importing...';

  @override
  String get credentialsSaveToVault => 'Save to Vault';

  @override
  String get credentialsReplaceTitle => 'Replace OpenSSH CA Certificate';

  @override
  String credentialsReplaceDescription(String label) {
    return 'Updates only the short-lived CA certificate for \"$label\" while keeping the existing private key untouched.';
  }

  @override
  String get credentialsCertRejected => 'Certificate rejected';

  @override
  String get credentialsPickCertFile => 'Pick Cert File';

  @override
  String get credentialsPaste => 'Paste';

  @override
  String get credentialsNewCert => 'New OpenSSH CA Certificate';

  @override
  String get credentialsNeedCert => 'Paste or pick a certificate first.';

  @override
  String get credentialsVerifyPrompt => 'Verify key for certificate update';

  @override
  String credentialsKeyMissing(String label) {
    return 'Private key for $label was not found in CredentialVault.';
  }

  @override
  String get credentialsUpdating => 'Updating...';

  @override
  String get credentialsReplaceCertificate => 'Replace Certificate';

  @override
  String get credentialsKeygenLabelHint => 'e.g. phone-ed25519';

  @override
  String get credentialsImportLabelHint => 'e.g. corp-id-ed25519';

  @override
  String get newMenuLaunchDirectory => 'Launch directory';

  @override
  String get newMenuBrowseDirectory => 'Browse';

  @override
  String get newMenuChooseDirectoryTitle => 'Choose directory';

  @override
  String get newMenuParentDirectory => 'Parent folder';

  @override
  String get newMenuUseDirectory => 'Use this folder';

  @override
  String get newMenuNoSubfolders => 'No subfolders here.';

  @override
  String get newMenuShowHiddenFolders => 'Show hidden folders';

  @override
  String get newMenuHideHiddenFolders => 'Hide hidden folders';

  @override
  String get newMenuRefreshFolder => 'Refresh folder';

  @override
  String get composeCommandsTitle => 'Commands';

  @override
  String get composeSkillsTitle => 'Skills';

  @override
  String get composeSyncingCommands => 'Syncing...';

  @override
  String get composeRefreshCommands => 'Sync commands';

  @override
  String get composeCommandSourceBuiltin => 'built-in';

  @override
  String get composeCommandSourceProject => 'project';

  @override
  String get composeCommandSourceCustom => 'custom';

  @override
  String get composeCommandSourceSkill => 'skill';

  @override
  String get keybarArrows => 'Arrow keys';

  @override
  String get settingsAgentLaunchArgs => 'Agent launch args';

  @override
  String settingsAgentLaunchArgsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count agents',
      one: '1 agent',
    );
    return '$_temp0';
  }

  @override
  String get agentLaunchArgsTitle => 'Agent launch args';

  @override
  String get agentLaunchArgsSubtitle =>
      'Flags appended after the launch command';

  @override
  String get agentLaunchArgsEmpty => 'No agent configured yet.';

  @override
  String get agentLaunchArgsNoExtra => 'No extra flags';

  @override
  String get agentLaunchArgsRemove => 'Remove this agent';

  @override
  String get agentLaunchArgsAdd => 'Add agent';

  @override
  String get agentLaunchArgsKeyLabel => 'Agent key (program name)';

  @override
  String get agentLaunchArgsArgsLabel => 'Extra flags';

  @override
  String agentLaunchArgsEditTitle(String key) {
    return 'Launch args for $key';
  }

  @override
  String get newMenuChooseWhatToStart => 'Choose what to start';

  @override
  String get newMenuStartTitle => 'What to start';

  @override
  String get newMenuBack => 'Back';

  @override
  String get terminalCopied => 'Copied to clipboard';

  @override
  String get overviewPaneActions => 'Pane actions';

  @override
  String get keybarSwitchPage => 'Switch key page';

  @override
  String get inboxEmptyAction => 'Browse Spaces';

  @override
  String get inboxSortByPriorityTooltip =>
      'Sorted by priority · tap to group by Space';

  @override
  String get inboxSortBySpaceTooltip => 'Grouped by Space · tap for priority';

  @override
  String machinesConnectedSummary(int connected, int total) {
    return '$connected / $total connected';
  }

  @override
  String get machinesDeleteProfileBody =>
      'Removes this saved SSH profile from this device. The remote Machine is untouched.';

  @override
  String get machinesDeleteJumpHostBody =>
      'Removes this saved Jump Host. Profiles using it will fall back to direct SSH.';

  @override
  String get machinesDeleteEasyTierBody =>
      'Removes this EasyTier network and its saved secret from the device vault.';
}
