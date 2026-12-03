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
}
