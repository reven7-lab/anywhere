import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @commonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// No description provided for @commonSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get commonSave;

  /// No description provided for @commonClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get commonClose;

  /// No description provided for @commonBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get commonBack;

  /// No description provided for @commonDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get commonDelete;

  /// No description provided for @commonRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get commonRename;

  /// No description provided for @commonRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get commonRetry;

  /// No description provided for @commonConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get commonConnect;

  /// No description provided for @commonDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get commonDisconnect;

  /// No description provided for @commonEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get commonEdit;

  /// No description provided for @commonAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get commonAdd;

  /// No description provided for @commonOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get commonOpen;

  /// No description provided for @commonCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get commonCopy;

  /// No description provided for @commonApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get commonApply;

  /// No description provided for @commonSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get commonSettings;

  /// No description provided for @commonNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get commonNew;

  /// No description provided for @navInbox.
  ///
  /// In en, this message translates to:
  /// **'Inbox'**
  String get navInbox;

  /// No description provided for @navSpaces.
  ///
  /// In en, this message translates to:
  /// **'Spaces'**
  String get navSpaces;

  /// No description provided for @navMachines.
  ///
  /// In en, this message translates to:
  /// **'Machines'**
  String get navMachines;

  /// No description provided for @navInboxUnread.
  ///
  /// In en, this message translates to:
  /// **'Inbox, {count} unread'**
  String navInboxUnread(int count);

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageChinese.
  ///
  /// In en, this message translates to:
  /// **'简体中文'**
  String get languageChinese;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @statusNeedsYou.
  ///
  /// In en, this message translates to:
  /// **'Needs you'**
  String get statusNeedsYou;

  /// No description provided for @statusDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get statusDone;

  /// No description provided for @statusWorking.
  ///
  /// In en, this message translates to:
  /// **'Working'**
  String get statusWorking;

  /// No description provided for @statusIdle.
  ///
  /// In en, this message translates to:
  /// **'Idle'**
  String get statusIdle;

  /// No description provided for @statusPinned.
  ///
  /// In en, this message translates to:
  /// **'Pinned'**
  String get statusPinned;

  /// No description provided for @ageNow.
  ///
  /// In en, this message translates to:
  /// **'now'**
  String get ageNow;

  /// No description provided for @ageSeconds.
  ///
  /// In en, this message translates to:
  /// **'{n}s'**
  String ageSeconds(int n);

  /// No description provided for @ageMinutes.
  ///
  /// In en, this message translates to:
  /// **'{n}m'**
  String ageMinutes(int n);

  /// No description provided for @ageHours.
  ///
  /// In en, this message translates to:
  /// **'{n}h'**
  String ageHours(int n);

  /// No description provided for @ageDays.
  ///
  /// In en, this message translates to:
  /// **'{n}d'**
  String ageDays(int n);

  /// No description provided for @ageMonths.
  ///
  /// In en, this message translates to:
  /// **'{n}mo'**
  String ageMonths(int n);

  /// No description provided for @keybarDirectKeyboard.
  ///
  /// In en, this message translates to:
  /// **'Direct keyboard'**
  String get keybarDirectKeyboard;

  /// No description provided for @composeClose.
  ///
  /// In en, this message translates to:
  /// **'Close compose'**
  String get composeClose;

  /// No description provided for @composeOpen.
  ///
  /// In en, this message translates to:
  /// **'Compose prompt'**
  String get composeOpen;

  /// No description provided for @keybarEscape.
  ///
  /// In en, this message translates to:
  /// **'Escape'**
  String get keybarEscape;

  /// No description provided for @keybarControl.
  ///
  /// In en, this message translates to:
  /// **'Control modifier'**
  String get keybarControl;

  /// No description provided for @keybarAlt.
  ///
  /// In en, this message translates to:
  /// **'Alt modifier'**
  String get keybarAlt;

  /// No description provided for @keybarTab.
  ///
  /// In en, this message translates to:
  /// **'Tab'**
  String get keybarTab;

  /// No description provided for @keybarShiftTab.
  ///
  /// In en, this message translates to:
  /// **'Shift+Tab'**
  String get keybarShiftTab;

  /// No description provided for @keybarLeft.
  ///
  /// In en, this message translates to:
  /// **'Left arrow'**
  String get keybarLeft;

  /// No description provided for @keybarDown.
  ///
  /// In en, this message translates to:
  /// **'Down arrow'**
  String get keybarDown;

  /// No description provided for @keybarUp.
  ///
  /// In en, this message translates to:
  /// **'Up arrow'**
  String get keybarUp;

  /// No description provided for @keybarRight.
  ///
  /// In en, this message translates to:
  /// **'Right arrow'**
  String get keybarRight;

  /// No description provided for @keybarReturn.
  ///
  /// In en, this message translates to:
  /// **'Return'**
  String get keybarReturn;

  /// No description provided for @keybarAnswer.
  ///
  /// In en, this message translates to:
  /// **'Answer {n}'**
  String keybarAnswer(int n);

  /// No description provided for @keybarDeclineEscape.
  ///
  /// In en, this message translates to:
  /// **'Decline with Escape'**
  String get keybarDeclineEscape;

  /// No description provided for @composeReply.
  ///
  /// In en, this message translates to:
  /// **'Reply'**
  String get composeReply;

  /// No description provided for @composeVoiceDisabled.
  ///
  /// In en, this message translates to:
  /// **'Voice dictation is disabled in Settings.'**
  String get composeVoiceDisabled;

  /// No description provided for @composeMicPermission.
  ///
  /// In en, this message translates to:
  /// **'Microphone permission required for dictation.'**
  String get composeMicPermission;

  /// No description provided for @composeRemoveAttachment.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String composeRemoveAttachment(String name);

  /// No description provided for @composeHint.
  ///
  /// In en, this message translates to:
  /// **'Write a message...'**
  String get composeHint;

  /// No description provided for @composePaste.
  ///
  /// In en, this message translates to:
  /// **'Paste clipboard'**
  String get composePaste;

  /// No description provided for @composeAttachImage.
  ///
  /// In en, this message translates to:
  /// **'Attach image'**
  String get composeAttachImage;

  /// No description provided for @composeVoice.
  ///
  /// In en, this message translates to:
  /// **'Voice dictation'**
  String get composeVoice;

  /// No description provided for @composeSend.
  ///
  /// In en, this message translates to:
  /// **'Send prompt'**
  String get composeSend;

  /// No description provided for @composeListening.
  ///
  /// In en, this message translates to:
  /// **'Listening...'**
  String get composeListening;

  /// No description provided for @composeDraftSaved.
  ///
  /// In en, this message translates to:
  /// **'Draft saved'**
  String get composeDraftSaved;

  /// No description provided for @terminalLinkDetected.
  ///
  /// In en, this message translates to:
  /// **'Link detected'**
  String get terminalLinkDetected;

  /// No description provided for @terminalCopyUrl.
  ///
  /// In en, this message translates to:
  /// **'Copy URL'**
  String get terminalCopyUrl;

  /// No description provided for @terminalToggleSidebar.
  ///
  /// In en, this message translates to:
  /// **'Toggle sidebar'**
  String get terminalToggleSidebar;

  /// No description provided for @terminalPaneOverview.
  ///
  /// In en, this message translates to:
  /// **'Multi-pane overview'**
  String get terminalPaneOverview;

  /// No description provided for @terminalActions.
  ///
  /// In en, this message translates to:
  /// **'Terminal actions'**
  String get terminalActions;

  /// No description provided for @terminalSwitchObserve.
  ///
  /// In en, this message translates to:
  /// **'Switch to Observe'**
  String get terminalSwitchObserve;

  /// No description provided for @terminalSwitchFitPhone.
  ///
  /// In en, this message translates to:
  /// **'Switch to Fit Phone'**
  String get terminalSwitchFitPhone;

  /// No description provided for @terminalResetLayout.
  ///
  /// In en, this message translates to:
  /// **'Reset layout'**
  String get terminalResetLayout;

  /// No description provided for @terminalResetLayoutWithZoom.
  ///
  /// In en, this message translates to:
  /// **'{percent}% · Reset'**
  String terminalResetLayoutWithZoom(int percent);

  /// No description provided for @terminalSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get terminalSearch;

  /// No description provided for @terminalCopyMode.
  ///
  /// In en, this message translates to:
  /// **'Copy Mode'**
  String get terminalCopyMode;

  /// No description provided for @terminalFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get terminalFiles;

  /// No description provided for @terminalChanges.
  ///
  /// In en, this message translates to:
  /// **'Changes'**
  String get terminalChanges;

  /// No description provided for @terminalWorktrees.
  ///
  /// In en, this message translates to:
  /// **'Worktrees'**
  String get terminalWorktrees;

  /// No description provided for @terminalCommandPalette.
  ///
  /// In en, this message translates to:
  /// **'Command Palette'**
  String get terminalCommandPalette;

  /// No description provided for @terminalPasteImage.
  ///
  /// In en, this message translates to:
  /// **'Paste Image'**
  String get terminalPasteImage;

  /// No description provided for @terminalReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get terminalReconnect;

  /// No description provided for @terminalScrollToBottom.
  ///
  /// In en, this message translates to:
  /// **'Scroll to Bottom'**
  String get terminalScrollToBottom;

  /// No description provided for @terminalSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search terminal...'**
  String get terminalSearchHint;

  /// No description provided for @terminalPreviousMatch.
  ///
  /// In en, this message translates to:
  /// **'Previous match'**
  String get terminalPreviousMatch;

  /// No description provided for @terminalNextMatch.
  ///
  /// In en, this message translates to:
  /// **'Next match'**
  String get terminalNextMatch;

  /// No description provided for @terminalCloseSearch.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get terminalCloseSearch;

  /// No description provided for @terminalSelectionStart.
  ///
  /// In en, this message translates to:
  /// **'Drag selection start'**
  String get terminalSelectionStart;

  /// No description provided for @terminalSelectionEnd.
  ///
  /// In en, this message translates to:
  /// **'Drag selection end'**
  String get terminalSelectionEnd;

  /// No description provided for @terminalSelectLine.
  ///
  /// In en, this message translates to:
  /// **'Select Line'**
  String get terminalSelectLine;

  /// No description provided for @terminalSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select All'**
  String get terminalSelectAll;

  /// No description provided for @terminalExpandSelection.
  ///
  /// In en, this message translates to:
  /// **'Expand'**
  String get terminalExpandSelection;

  /// No description provided for @terminalClearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get terminalClearSelection;

  /// No description provided for @overviewRenamePane.
  ///
  /// In en, this message translates to:
  /// **'Rename Pane'**
  String get overviewRenamePane;

  /// No description provided for @overviewPaneName.
  ///
  /// In en, this message translates to:
  /// **'Pane name'**
  String get overviewPaneName;

  /// No description provided for @overviewRenameTab.
  ///
  /// In en, this message translates to:
  /// **'Rename Tab'**
  String get overviewRenameTab;

  /// No description provided for @overviewTabName.
  ///
  /// In en, this message translates to:
  /// **'Tab name'**
  String get overviewTabName;

  /// No description provided for @overviewRenameSpace.
  ///
  /// In en, this message translates to:
  /// **'Rename Space'**
  String get overviewRenameSpace;

  /// No description provided for @overviewSpaceName.
  ///
  /// In en, this message translates to:
  /// **'Space name'**
  String get overviewSpaceName;

  /// No description provided for @overviewSwap.
  ///
  /// In en, this message translates to:
  /// **'Swap'**
  String get overviewSwap;

  /// No description provided for @overviewSplitHorizontal.
  ///
  /// In en, this message translates to:
  /// **'Split horizontal'**
  String get overviewSplitHorizontal;

  /// No description provided for @overviewSplitVertical.
  ///
  /// In en, this message translates to:
  /// **'Split vertical'**
  String get overviewSplitVertical;

  /// No description provided for @overviewClosePane.
  ///
  /// In en, this message translates to:
  /// **'Close pane'**
  String get overviewClosePane;

  /// No description provided for @overviewNoPanes.
  ///
  /// In en, this message translates to:
  /// **'No panes in this tab.'**
  String get overviewNoPanes;

  /// No description provided for @overviewSpaceFallback.
  ///
  /// In en, this message translates to:
  /// **'Space'**
  String get overviewSpaceFallback;

  /// No description provided for @overviewNewTerminal.
  ///
  /// In en, this message translates to:
  /// **'New terminal'**
  String get overviewNewTerminal;

  /// No description provided for @overviewSpaceActions.
  ///
  /// In en, this message translates to:
  /// **'Space actions'**
  String get overviewSpaceActions;

  /// No description provided for @overviewNewTab.
  ///
  /// In en, this message translates to:
  /// **'New tab'**
  String get overviewNewTab;

  /// No description provided for @overviewLongPressRename.
  ///
  /// In en, this message translates to:
  /// **'Long press to rename'**
  String get overviewLongPressRename;

  /// No description provided for @spacesRecentClosedTabsTitle.
  ///
  /// In en, this message translates to:
  /// **'Recent Closed Tabs'**
  String get spacesRecentClosedTabsTitle;

  /// No description provided for @spacesCloseRecentTabs.
  ///
  /// In en, this message translates to:
  /// **'Close recent tabs'**
  String get spacesCloseRecentTabs;

  /// No description provided for @spacesNoRecentTabs.
  ///
  /// In en, this message translates to:
  /// **'No recently closed tabs.'**
  String get spacesNoRecentTabs;

  /// No description provided for @spacesReopen.
  ///
  /// In en, this message translates to:
  /// **'Reopen'**
  String get spacesReopen;

  /// No description provided for @spacesColorEmoji.
  ///
  /// In en, this message translates to:
  /// **'Color & Leading Emoji'**
  String get spacesColorEmoji;

  /// No description provided for @spacesMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move Up'**
  String get spacesMoveUp;

  /// No description provided for @spacesMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move Down'**
  String get spacesMoveDown;

  /// No description provided for @spacesDeleteSpace.
  ///
  /// In en, this message translates to:
  /// **'Delete Space'**
  String get spacesDeleteSpace;

  /// No description provided for @spacesDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String spacesDeleteTitle(String name);

  /// No description provided for @spacesDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'This removes the Space and closes its tabs on the remote Core.'**
  String get spacesDeleteBody;

  /// No description provided for @spacesRecentClosedTabs.
  ///
  /// In en, this message translates to:
  /// **'Recent closed tabs'**
  String get spacesRecentClosedTabs;

  /// No description provided for @spacesRebuiltConnect.
  ///
  /// In en, this message translates to:
  /// **'rebuilt · Connect'**
  String get spacesRebuiltConnect;

  /// No description provided for @spacesLingerDisabled.
  ///
  /// In en, this message translates to:
  /// **'Linger disabled'**
  String get spacesLingerDisabled;

  /// No description provided for @spacesFullDiskAccess.
  ///
  /// In en, this message translates to:
  /// **'Full Disk Access needed'**
  String get spacesFullDiskAccess;

  /// No description provided for @spacesWorktree.
  ///
  /// In en, this message translates to:
  /// **'worktree'**
  String get spacesWorktree;

  /// No description provided for @spacesTabCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 tab} other{{count} tabs}}'**
  String spacesTabCount(int count);

  /// No description provided for @spacesPaneCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 pane} other{{count} panes}}'**
  String spacesPaneCount(int count);

  /// No description provided for @spacesColorEmojiTitle.
  ///
  /// In en, this message translates to:
  /// **'Space Color & Leading Emoji'**
  String get spacesColorEmojiTitle;

  /// No description provided for @spacesEmojiLabel.
  ///
  /// In en, this message translates to:
  /// **'Optional Leading Emoji'**
  String get spacesEmojiLabel;

  /// No description provided for @spacesEmojiHint.
  ///
  /// In en, this message translates to:
  /// **'Leave blank for monogram'**
  String get spacesEmojiHint;

  /// No description provided for @shellWelcomeHeadline.
  ///
  /// In en, this message translates to:
  /// **'Your agents,\nwherever you are.'**
  String get shellWelcomeHeadline;

  /// No description provided for @shellWelcomeBody.
  ///
  /// In en, this message translates to:
  /// **'See which agents need you, read what they did and answer them, over direct SSH.'**
  String get shellWelcomeBody;

  /// No description provided for @shellConnectMachine.
  ///
  /// In en, this message translates to:
  /// **'Connect a machine'**
  String get shellConnectMachine;

  /// No description provided for @shellTryDemo.
  ///
  /// In en, this message translates to:
  /// **'Try the demo'**
  String get shellTryDemo;

  /// No description provided for @shellSortInbox.
  ///
  /// In en, this message translates to:
  /// **'Sort inbox'**
  String get shellSortInbox;

  /// No description provided for @shellSelectToInspect.
  ///
  /// In en, this message translates to:
  /// **'Select a Space or Agent to inspect'**
  String get shellSelectToInspect;

  /// No description provided for @shellUnread.
  ///
  /// In en, this message translates to:
  /// **'{label}, {count} unread'**
  String shellUnread(String label, int count);

  /// No description provided for @shellJumpAndSearch.
  ///
  /// In en, this message translates to:
  /// **'Jump and search'**
  String get shellJumpAndSearch;

  /// No description provided for @shellJumpHint.
  ///
  /// In en, this message translates to:
  /// **'Jump to a terminal…'**
  String get shellJumpHint;

  /// No description provided for @sidebarAddMachine.
  ///
  /// In en, this message translates to:
  /// **'Add machine'**
  String get sidebarAddMachine;

  /// No description provided for @sidebarBackToSpaces.
  ///
  /// In en, this message translates to:
  /// **'Back to Spaces'**
  String get sidebarBackToSpaces;

  /// No description provided for @sidebarBackToTabs.
  ///
  /// In en, this message translates to:
  /// **'Back to Tabs'**
  String get sidebarBackToTabs;

  /// No description provided for @inboxPin.
  ///
  /// In en, this message translates to:
  /// **'Pin'**
  String get inboxPin;

  /// No description provided for @inboxUnpin.
  ///
  /// In en, this message translates to:
  /// **'Unpin'**
  String get inboxUnpin;

  /// No description provided for @inboxMarkRead.
  ///
  /// In en, this message translates to:
  /// **'Mark Read'**
  String get inboxMarkRead;

  /// No description provided for @inboxMarkUnread.
  ///
  /// In en, this message translates to:
  /// **'Mark Unread'**
  String get inboxMarkUnread;

  /// No description provided for @inboxWakeTab.
  ///
  /// In en, this message translates to:
  /// **'Wake Tab'**
  String get inboxWakeTab;

  /// No description provided for @inboxSettleTab.
  ///
  /// In en, this message translates to:
  /// **'Settle Tab'**
  String get inboxSettleTab;

  /// No description provided for @inboxInterruptEsc.
  ///
  /// In en, this message translates to:
  /// **'Interrupt (Esc)'**
  String get inboxInterruptEsc;

  /// No description provided for @inboxInterrupt.
  ///
  /// In en, this message translates to:
  /// **'Interrupt'**
  String get inboxInterrupt;

  /// No description provided for @inboxPeekSubAgents.
  ///
  /// In en, this message translates to:
  /// **'Peek Sub-agents ({count})'**
  String inboxPeekSubAgents(int count);

  /// No description provided for @inboxEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'All agents are quiet'**
  String get inboxEmptyTitle;

  /// No description provided for @inboxEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Active coding agents across connected machines appear here.'**
  String get inboxEmptyBody;

  /// No description provided for @subAgentCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 sub-agent} other{{count} sub-agents}}'**
  String subAgentCount(int count);

  /// No description provided for @inboxSubAgentsNeedYou.
  ///
  /// In en, this message translates to:
  /// **'{count} needs you'**
  String inboxSubAgentsNeedYou(int count);

  /// No description provided for @inboxSubAgentsWorking.
  ///
  /// In en, this message translates to:
  /// **'{count} working'**
  String inboxSubAgentsWorking(int count);

  /// No description provided for @subAgentClose.
  ///
  /// In en, this message translates to:
  /// **'Close sub-agents'**
  String get subAgentClose;

  /// No description provided for @subAgentKept.
  ///
  /// In en, this message translates to:
  /// **'Kept'**
  String get subAgentKept;

  /// No description provided for @subAgentParked.
  ///
  /// In en, this message translates to:
  /// **'Parked'**
  String get subAgentParked;

  /// No description provided for @subAgentPeek.
  ///
  /// In en, this message translates to:
  /// **'Peek'**
  String get subAgentPeek;

  /// No description provided for @subAgentKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep'**
  String get subAgentKeep;

  /// No description provided for @subAgentPark.
  ///
  /// In en, this message translates to:
  /// **'Park'**
  String get subAgentPark;

  /// No description provided for @uiNeedsAttention.
  ///
  /// In en, this message translates to:
  /// **'Needs attention'**
  String get uiNeedsAttention;

  /// No description provided for @uiAttentionCount.
  ///
  /// In en, this message translates to:
  /// **'{count} needs attention'**
  String uiAttentionCount(int count);

  /// No description provided for @uiExitDemo.
  ///
  /// In en, this message translates to:
  /// **'Exit demo'**
  String get uiExitDemo;

  /// No description provided for @uiDemo.
  ///
  /// In en, this message translates to:
  /// **'Demo'**
  String get uiDemo;

  /// No description provided for @alertDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss alert'**
  String get alertDismiss;

  /// No description provided for @jumpSearchCommandsHint.
  ///
  /// In en, this message translates to:
  /// **'Search commands...'**
  String get jumpSearchCommandsHint;

  /// No description provided for @jumpSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Jump to a terminal...'**
  String get jumpSearchHint;

  /// No description provided for @jumpClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get jumpClearSearch;

  /// No description provided for @jumpGroupCommands.
  ///
  /// In en, this message translates to:
  /// **'COMMANDS'**
  String get jumpGroupCommands;

  /// No description provided for @jumpGroupMatches.
  ///
  /// In en, this message translates to:
  /// **'MATCHES'**
  String get jumpGroupMatches;

  /// No description provided for @jumpLoading.
  ///
  /// In en, this message translates to:
  /// **'Space loading...'**
  String get jumpLoading;

  /// No description provided for @jumpMachineKind.
  ///
  /// In en, this message translates to:
  /// **'Machine'**
  String get jumpMachineKind;

  /// No description provided for @jumpSpaceKind.
  ///
  /// In en, this message translates to:
  /// **'Space'**
  String get jumpSpaceKind;

  /// No description provided for @jumpNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matching terminals, spaces, or sub-agents.'**
  String get jumpNoMatches;

  /// No description provided for @paletteZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom In Terminal'**
  String get paletteZoomIn;

  /// No description provided for @paletteZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom Out Terminal'**
  String get paletteZoomOut;

  /// No description provided for @paletteZoomReset.
  ///
  /// In en, this message translates to:
  /// **'Reset Terminal Zoom'**
  String get paletteZoomReset;

  /// No description provided for @paletteZoomResetSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Reset font size to {size} sp'**
  String paletteZoomResetSubtitle(String size);

  /// No description provided for @paletteSwitchTheme.
  ///
  /// In en, this message translates to:
  /// **'Switch Theme: {theme}'**
  String paletteSwitchTheme(String theme);

  /// No description provided for @paletteAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get paletteAppearance;

  /// No description provided for @paletteNextAgent.
  ///
  /// In en, this message translates to:
  /// **'Next Actionable Agent'**
  String get paletteNextAgent;

  /// No description provided for @paletteNextAgentSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Jump to next item in Inbox order'**
  String get paletteNextAgentSubtitle;

  /// No description provided for @palettePrevAgent.
  ///
  /// In en, this message translates to:
  /// **'Previous Actionable Agent'**
  String get palettePrevAgent;

  /// No description provided for @palettePrevAgentSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Jump to previous item in Inbox order'**
  String get palettePrevAgentSubtitle;

  /// No description provided for @paletteDemoEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable Demo Mode'**
  String get paletteDemoEnable;

  /// No description provided for @paletteDemoDisable.
  ///
  /// In en, this message translates to:
  /// **'Disable Demo Mode'**
  String get paletteDemoDisable;

  /// No description provided for @paletteDemoSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Toggle interactive offline demo spaces'**
  String get paletteDemoSubtitle;

  /// No description provided for @paletteOpenMachines.
  ///
  /// In en, this message translates to:
  /// **'Open Machines'**
  String get paletteOpenMachines;

  /// No description provided for @paletteOpenMachinesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'SSH profiles, Jump Hosts, credentials & readiness'**
  String get paletteOpenMachinesSubtitle;

  /// No description provided for @paletteOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get paletteOpenSettings;

  /// No description provided for @paletteOpenSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Appearance, Ghostty themes, font, key bar & dictation'**
  String get paletteOpenSettingsSubtitle;

  /// No description provided for @paletteNewTerminal.
  ///
  /// In en, this message translates to:
  /// **'New Terminal / Agent'**
  String get paletteNewTerminal;

  /// No description provided for @paletteNewTerminalSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Launch installed agent, template, command, or Space'**
  String get paletteNewTerminalSubtitle;

  /// No description provided for @paletteOpenFiles.
  ///
  /// In en, this message translates to:
  /// **'Open Remote Files'**
  String get paletteOpenFiles;

  /// No description provided for @paletteOpenFilesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Browse active Space directory'**
  String get paletteOpenFilesSubtitle;

  /// No description provided for @paletteOpenChanges.
  ///
  /// In en, this message translates to:
  /// **'Open Remote Changes & Commit'**
  String get paletteOpenChanges;

  /// No description provided for @paletteOpenChangesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Inspect git status, diff & commit'**
  String get paletteOpenChangesSubtitle;

  /// No description provided for @paletteWorktrees.
  ///
  /// In en, this message translates to:
  /// **'Manage Git Worktrees'**
  String get paletteWorktrees;

  /// No description provided for @paletteWorktreesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'New, open, or remove linked worktrees'**
  String get paletteWorktreesSubtitle;

  /// No description provided for @paletteReopenTab.
  ///
  /// In en, this message translates to:
  /// **'Reopen Recent Tab'**
  String get paletteReopenTab;

  /// No description provided for @paletteReopenTabSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Restore the most recently closed Tab'**
  String get paletteReopenTabSubtitle;

  /// No description provided for @paletteNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matching commands.'**
  String get paletteNoMatches;

  /// No description provided for @paletteSwitchToJump.
  ///
  /// In en, this message translates to:
  /// **'Switch to Jump'**
  String get paletteSwitchToJump;

  /// No description provided for @paletteSwitchToCommands.
  ///
  /// In en, this message translates to:
  /// **'Switch to Commands'**
  String get paletteSwitchToCommands;

  /// No description provided for @newMenuConnectFirst.
  ///
  /// In en, this message translates to:
  /// **'Connect a Machine first to discover Agents and Templates.'**
  String get newMenuConnectFirst;

  /// No description provided for @newMenuTitle.
  ///
  /// In en, this message translates to:
  /// **'New Terminal / Agent'**
  String get newMenuTitle;

  /// No description provided for @newMenuNoMachine.
  ///
  /// In en, this message translates to:
  /// **'No connected Machine'**
  String get newMenuNoMachine;

  /// No description provided for @newMenuStale.
  ///
  /// In en, this message translates to:
  /// **'Stale'**
  String get newMenuStale;

  /// No description provided for @newMenuCached.
  ///
  /// In en, this message translates to:
  /// **'Cached'**
  String get newMenuCached;

  /// No description provided for @newMenuRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh installed agents and templates'**
  String get newMenuRefresh;

  /// No description provided for @newMenuActionFailed.
  ///
  /// In en, this message translates to:
  /// **'Action failed'**
  String get newMenuActionFailed;

  /// No description provided for @newMenuLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading cached agents and templates...'**
  String get newMenuLoading;

  /// No description provided for @newMenuDefaultShell.
  ///
  /// In en, this message translates to:
  /// **'Default Shell (Terminal)'**
  String get newMenuDefaultShell;

  /// No description provided for @newMenuDefaultShellSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Open default login shell in {folder}'**
  String newMenuDefaultShellSubtitle(String folder);

  /// No description provided for @newMenuInstalledAgents.
  ///
  /// In en, this message translates to:
  /// **'Installed Agents'**
  String get newMenuInstalledAgents;

  /// No description provided for @newMenuNoInstalledAgents.
  ///
  /// In en, this message translates to:
  /// **'No installed agent CLIs reported on this Machine.'**
  String get newMenuNoInstalledAgents;

  /// No description provided for @newMenuNotDetected.
  ///
  /// In en, this message translates to:
  /// **'Not Detected on Machine'**
  String get newMenuNotDetected;

  /// No description provided for @newMenuTemplates.
  ///
  /// In en, this message translates to:
  /// **'Templates'**
  String get newMenuTemplates;

  /// No description provided for @newMenuNoTemplates.
  ///
  /// In en, this message translates to:
  /// **'No agent Templates configured on this Machine.'**
  String get newMenuNoTemplates;

  /// No description provided for @newMenuCustomCommand.
  ///
  /// In en, this message translates to:
  /// **'Custom Command'**
  String get newMenuCustomCommand;

  /// No description provided for @newMenuCommand.
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get newMenuCommand;

  /// No description provided for @newMenuCommandHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. zsh, claude, or cargo test'**
  String get newMenuCommandHint;

  /// No description provided for @newMenuCommandRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a command to launch'**
  String get newMenuCommandRequired;

  /// No description provided for @newMenuWorkingDirectory.
  ///
  /// In en, this message translates to:
  /// **'Working Directory (optional)'**
  String get newMenuWorkingDirectory;

  /// No description provided for @newMenuLaunch.
  ///
  /// In en, this message translates to:
  /// **'Launch Terminal'**
  String get newMenuLaunch;

  /// No description provided for @newMenuSpaceActions.
  ///
  /// In en, this message translates to:
  /// **'Space & Worktree Actions'**
  String get newMenuSpaceActions;

  /// No description provided for @newMenuNewSpace.
  ///
  /// In en, this message translates to:
  /// **'New Space'**
  String get newMenuNewSpace;

  /// No description provided for @newMenuNewWorktree.
  ///
  /// In en, this message translates to:
  /// **'New Worktree'**
  String get newMenuNewWorktree;

  /// No description provided for @newMenuOpenWorktree.
  ///
  /// In en, this message translates to:
  /// **'Open Worktree'**
  String get newMenuOpenWorktree;

  /// No description provided for @newMenuInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get newMenuInstalled;

  /// No description provided for @newMenuNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'Not Installed'**
  String get newMenuNotInstalled;

  /// No description provided for @newMenuSpaceName.
  ///
  /// In en, this message translates to:
  /// **'Space Name'**
  String get newMenuSpaceName;

  /// No description provided for @newMenuSpaceNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. billing-api'**
  String get newMenuSpaceNameHint;

  /// No description provided for @newMenuRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get newMenuRequired;

  /// No description provided for @newMenuRemoteFolder.
  ///
  /// In en, this message translates to:
  /// **'Remote Folder'**
  String get newMenuRemoteFolder;

  /// No description provided for @newMenuEmoji.
  ///
  /// In en, this message translates to:
  /// **'Leading Emoji (optional)'**
  String get newMenuEmoji;

  /// No description provided for @newMenuEmojiHelper.
  ///
  /// In en, this message translates to:
  /// **'Optional user-chosen Space avatar badge'**
  String get newMenuEmojiHelper;

  /// No description provided for @newMenuIdentityTone.
  ///
  /// In en, this message translates to:
  /// **'Identity tone'**
  String get newMenuIdentityTone;

  /// No description provided for @newMenuSpaceColor.
  ///
  /// In en, this message translates to:
  /// **'Space color {color}'**
  String newMenuSpaceColor(String color);

  /// No description provided for @newMenuCreateSpace.
  ///
  /// In en, this message translates to:
  /// **'Create Space'**
  String get newMenuCreateSpace;

  /// No description provided for @worktreeAttached.
  ///
  /// In en, this message translates to:
  /// **'Attached worktree as nested Space.'**
  String get worktreeAttached;

  /// No description provided for @worktreeCreated.
  ///
  /// In en, this message translates to:
  /// **'Created worktree {name} and nested Space.'**
  String worktreeCreated(String name);

  /// No description provided for @worktreeRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed worktree {name}.'**
  String worktreeRemoved(String name);

  /// No description provided for @worktreeTitle.
  ///
  /// In en, this message translates to:
  /// **'Git Worktrees'**
  String get worktreeTitle;

  /// No description provided for @worktreeRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh worktrees'**
  String get worktreeRefresh;

  /// No description provided for @worktreeNew.
  ///
  /// In en, this message translates to:
  /// **'New Worktree'**
  String get worktreeNew;

  /// No description provided for @worktreeOpenByPath.
  ///
  /// In en, this message translates to:
  /// **'Open by Path'**
  String get worktreeOpenByPath;

  /// No description provided for @worktreeOperationFailed.
  ///
  /// In en, this message translates to:
  /// **'Worktree operation failed'**
  String get worktreeOperationFailed;

  /// No description provided for @worktreeSection.
  ///
  /// In en, this message translates to:
  /// **'Worktrees'**
  String get worktreeSection;

  /// No description provided for @worktreeLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading worktrees...'**
  String get worktreeLoading;

  /// No description provided for @worktreeEmpty.
  ///
  /// In en, this message translates to:
  /// **'No git worktrees found for this folder.'**
  String get worktreeEmpty;

  /// No description provided for @worktreeMain.
  ///
  /// In en, this message translates to:
  /// **'Main'**
  String get worktreeMain;

  /// No description provided for @worktreeLinked.
  ///
  /// In en, this message translates to:
  /// **'Linked'**
  String get worktreeLinked;

  /// No description provided for @worktreeLocked.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get worktreeLocked;

  /// No description provided for @worktreeLockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Locked worktree'**
  String get worktreeLockedTitle;

  /// No description provided for @worktreeLockReason.
  ///
  /// In en, this message translates to:
  /// **'Lock reason: {reason}'**
  String worktreeLockReason(String reason);

  /// No description provided for @worktreeOpenAsSpace.
  ///
  /// In en, this message translates to:
  /// **'Open as Space'**
  String get worktreeOpenAsSpace;

  /// No description provided for @worktreeRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get worktreeRemove;

  /// No description provided for @worktreeOpenExisting.
  ///
  /// In en, this message translates to:
  /// **'Open Existing Worktree'**
  String get worktreeOpenExisting;

  /// No description provided for @worktreePath.
  ///
  /// In en, this message translates to:
  /// **'Worktree Path'**
  String get worktreePath;

  /// No description provided for @worktreePathRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a worktree path'**
  String get worktreePathRequired;

  /// No description provided for @worktreeCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Create failed'**
  String get worktreeCreateFailed;

  /// No description provided for @worktreeBranchName.
  ///
  /// In en, this message translates to:
  /// **'Branch Name'**
  String get worktreeBranchName;

  /// No description provided for @worktreeBranchHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. feat/retry-jitter'**
  String get worktreeBranchHint;

  /// No description provided for @worktreeBranchRequired.
  ///
  /// In en, this message translates to:
  /// **'Branch name required'**
  String get worktreeBranchRequired;

  /// No description provided for @worktreeBaseRef.
  ///
  /// In en, this message translates to:
  /// **'Base Ref (optional)'**
  String get worktreeBaseRef;

  /// No description provided for @worktreeBaseRefHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. main or origin/main'**
  String get worktreeBaseRefHint;

  /// No description provided for @worktreeTargetDir.
  ///
  /// In en, this message translates to:
  /// **'Target Directory Path'**
  String get worktreeTargetDir;

  /// No description provided for @worktreeTargetDirHelper.
  ///
  /// In en, this message translates to:
  /// **'Auto-slugified from branch name'**
  String get worktreeTargetDirHelper;

  /// No description provided for @worktreeCreating.
  ///
  /// In en, this message translates to:
  /// **'Creating...'**
  String get worktreeCreating;

  /// No description provided for @worktreeCreate.
  ///
  /// In en, this message translates to:
  /// **'Create Worktree'**
  String get worktreeCreate;

  /// No description provided for @worktreeRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove Worktree'**
  String get worktreeRemoveTitle;

  /// No description provided for @worktreeRemoveFailed.
  ///
  /// In en, this message translates to:
  /// **'Removal failed'**
  String get worktreeRemoveFailed;

  /// No description provided for @worktreeMainCannotRemove.
  ///
  /// In en, this message translates to:
  /// **'Main worktree cannot be removed'**
  String get worktreeMainCannotRemove;

  /// No description provided for @worktreeOnlyLinked.
  ///
  /// In en, this message translates to:
  /// **'Only linked worktrees can be deleted.'**
  String get worktreeOnlyLinked;

  /// No description provided for @worktreeDirty.
  ///
  /// In en, this message translates to:
  /// **'Dirty working tree'**
  String get worktreeDirty;

  /// No description provided for @worktreeDirtyBody.
  ///
  /// In en, this message translates to:
  /// **'Uncommitted changes or untracked files exist and will be permanently lost.'**
  String get worktreeDirtyBody;

  /// No description provided for @worktreeUnpushed.
  ///
  /// In en, this message translates to:
  /// **'Unpushed nested submodules'**
  String get worktreeUnpushed;

  /// No description provided for @worktreeUnpushedBody.
  ///
  /// In en, this message translates to:
  /// **'Submodules have unpushed commits: {names}'**
  String worktreeUnpushedBody(String names);

  /// No description provided for @worktreeLockedFirst.
  ///
  /// In en, this message translates to:
  /// **'Worktree is locked — unlock first'**
  String get worktreeLockedFirst;

  /// No description provided for @worktreeLockedBody.
  ///
  /// In en, this message translates to:
  /// **'Lock reason: {reason}. Run `git worktree unlock` before removing; Force Remove is disabled while locked.'**
  String worktreeLockedBody(String reason);

  /// No description provided for @worktreeConfirmForce.
  ///
  /// In en, this message translates to:
  /// **'Confirm Force Remove'**
  String get worktreeConfirmForce;

  /// No description provided for @worktreeConfirmForceBody.
  ///
  /// In en, this message translates to:
  /// **'Override safety guards and permanently discard local worktree state.'**
  String get worktreeConfirmForceBody;

  /// No description provided for @worktreeClean.
  ///
  /// In en, this message translates to:
  /// **'Worktree is clean'**
  String get worktreeClean;

  /// No description provided for @worktreeCleanBody.
  ///
  /// In en, this message translates to:
  /// **'No dirty files, unpushed submodules, or locks detected.'**
  String get worktreeCleanBody;

  /// No description provided for @worktreeForceRemove.
  ///
  /// In en, this message translates to:
  /// **'Force Remove'**
  String get worktreeForceRemove;

  /// No description provided for @filesCopiedPath.
  ///
  /// In en, this message translates to:
  /// **'Copied path to clipboard'**
  String get filesCopiedPath;

  /// No description provided for @filesInsertedPath.
  ///
  /// In en, this message translates to:
  /// **'Inserted path into terminal'**
  String get filesInsertedPath;

  /// No description provided for @filesSentPath.
  ///
  /// In en, this message translates to:
  /// **'Sent path to active terminal'**
  String get filesSentPath;

  /// No description provided for @filesPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'File Preview'**
  String get filesPreviewTitle;

  /// No description provided for @filesTitle.
  ///
  /// In en, this message translates to:
  /// **'Remote Files'**
  String get filesTitle;

  /// No description provided for @filesBack.
  ///
  /// In en, this message translates to:
  /// **'Back to file tree'**
  String get filesBack;

  /// No description provided for @filesError.
  ///
  /// In en, this message translates to:
  /// **'Remote file error'**
  String get filesError;

  /// No description provided for @filesListing.
  ///
  /// In en, this message translates to:
  /// **'Listing remote directory...'**
  String get filesListing;

  /// No description provided for @filesTruncated.
  ///
  /// In en, this message translates to:
  /// **'Directory listing truncated'**
  String get filesTruncated;

  /// No description provided for @filesTruncatedBody.
  ///
  /// In en, this message translates to:
  /// **'Showing up to 500 entries per folder (5,000 total cap). Open a subdirectory to inspect deeper paths.'**
  String get filesTruncatedBody;

  /// No description provided for @filesEmpty.
  ///
  /// In en, this message translates to:
  /// **'Directory is empty.'**
  String get filesEmpty;

  /// No description provided for @filesLoadingPreview.
  ///
  /// In en, this message translates to:
  /// **'Loading file preview...'**
  String get filesLoadingPreview;

  /// No description provided for @filesLines.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 line} other{{count} lines}}'**
  String filesLines(int count);

  /// No description provided for @filesInsertPath.
  ///
  /// In en, this message translates to:
  /// **'Insert path into terminal'**
  String get filesInsertPath;

  /// No description provided for @filesCopyPath.
  ///
  /// In en, this message translates to:
  /// **'Copy Path'**
  String get filesCopyPath;

  /// No description provided for @filesPreviewTruncated.
  ///
  /// In en, this message translates to:
  /// **'Preview truncated at 400 KiB'**
  String get filesPreviewTruncated;

  /// No description provided for @filesPreviewTruncatedBody.
  ///
  /// In en, this message translates to:
  /// **'Read-only preview displays the first 400 KiB of the file.'**
  String get filesPreviewTruncatedBody;

  /// No description provided for @filesBinary.
  ///
  /// In en, this message translates to:
  /// **'Binary file cannot be previewed'**
  String get filesBinary;

  /// No description provided for @filesBinaryBody.
  ///
  /// In en, this message translates to:
  /// **'You can still copy or insert its remote path into the terminal.'**
  String get filesBinaryBody;

  /// No description provided for @changesDiffTitle.
  ///
  /// In en, this message translates to:
  /// **'Unified Diff'**
  String get changesDiffTitle;

  /// No description provided for @changesTitle.
  ///
  /// In en, this message translates to:
  /// **'Remote Changes'**
  String get changesTitle;

  /// No description provided for @changesBack.
  ///
  /// In en, this message translates to:
  /// **'Back to changed files'**
  String get changesBack;

  /// No description provided for @changesRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh repository status'**
  String get changesRefresh;

  /// No description provided for @changesFailed.
  ///
  /// In en, this message translates to:
  /// **'Git operation failed'**
  String get changesFailed;

  /// No description provided for @changesCommitted.
  ///
  /// In en, this message translates to:
  /// **'Committed {hash}'**
  String changesCommitted(String hash);

  /// No description provided for @changesDetached.
  ///
  /// In en, this message translates to:
  /// **'HEAD (detached)'**
  String get changesDetached;

  /// No description provided for @changesDirty.
  ///
  /// In en, this message translates to:
  /// **'{count} dirty'**
  String changesDirty(int count);

  /// No description provided for @changesSummary.
  ///
  /// In en, this message translates to:
  /// **'{staged} staged · {unstaged} unstaged · {untracked} untracked'**
  String changesSummary(int staged, int unstaged, int untracked);

  /// No description provided for @changesLoading.
  ///
  /// In en, this message translates to:
  /// **'Inspecting repository changes...'**
  String get changesLoading;

  /// No description provided for @changesClean.
  ///
  /// In en, this message translates to:
  /// **'Working tree is clean.'**
  String get changesClean;

  /// No description provided for @changesTruncated.
  ///
  /// In en, this message translates to:
  /// **'Changed files list truncated'**
  String get changesTruncated;

  /// No description provided for @changesTruncatedBody.
  ///
  /// In en, this message translates to:
  /// **'Repository has more modified files than the display cap.'**
  String get changesTruncatedBody;

  /// No description provided for @changesStaged.
  ///
  /// In en, this message translates to:
  /// **'staged'**
  String get changesStaged;

  /// No description provided for @changesUnstaged.
  ///
  /// In en, this message translates to:
  /// **'unstaged'**
  String get changesUnstaged;

  /// No description provided for @changesUntracked.
  ///
  /// In en, this message translates to:
  /// **'untracked'**
  String get changesUntracked;

  /// No description provided for @changesBinaryTag.
  ///
  /// In en, this message translates to:
  /// **'binary'**
  String get changesBinaryTag;

  /// No description provided for @changesLoadingDiff.
  ///
  /// In en, this message translates to:
  /// **'Loading unified diff...'**
  String get changesLoadingDiff;

  /// No description provided for @changesDiffTruncated.
  ///
  /// In en, this message translates to:
  /// **'Diff truncated at 1500 lines'**
  String get changesDiffTruncated;

  /// No description provided for @changesDiffTruncatedBody.
  ///
  /// In en, this message translates to:
  /// **'Large diff output is capped at 1500 lines for mobile rendering.'**
  String get changesDiffTruncatedBody;

  /// No description provided for @changesBinary.
  ///
  /// In en, this message translates to:
  /// **'Binary file changed'**
  String get changesBinary;

  /// No description provided for @changesBinaryBody.
  ///
  /// In en, this message translates to:
  /// **'Text diff is unavailable for binary assets.'**
  String get changesBinaryBody;

  /// No description provided for @changesCommitHint.
  ///
  /// In en, this message translates to:
  /// **'Commit message...'**
  String get changesCommitHint;

  /// No description provided for @changesCommitting.
  ///
  /// In en, this message translates to:
  /// **'Committing...'**
  String get changesCommitting;

  /// No description provided for @changesCommit.
  ///
  /// In en, this message translates to:
  /// **'Stage all & Commit'**
  String get changesCommit;

  /// No description provided for @appUnlockKeyFor.
  ///
  /// In en, this message translates to:
  /// **'Unlock key for {name}'**
  String appUnlockKeyFor(String name);

  /// No description provided for @appStartFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to start anywhere core'**
  String get appStartFailed;

  /// No description provided for @settingsError.
  ///
  /// In en, this message translates to:
  /// **'Settings error'**
  String get settingsError;

  /// No description provided for @settingsSectionMachines.
  ///
  /// In en, this message translates to:
  /// **'Machines'**
  String get settingsSectionMachines;

  /// No description provided for @settingsAddMachine.
  ///
  /// In en, this message translates to:
  /// **'Add machine'**
  String get settingsAddMachine;

  /// No description provided for @settingsSectionLook.
  ///
  /// In en, this message translates to:
  /// **'Look'**
  String get settingsSectionLook;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsTerminalTheme.
  ///
  /// In en, this message translates to:
  /// **'Terminal theme'**
  String get settingsTerminalTheme;

  /// No description provided for @settingsFont.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get settingsFont;

  /// No description provided for @settingsSectionInput.
  ///
  /// In en, this message translates to:
  /// **'Input'**
  String get settingsSectionInput;

  /// No description provided for @settingsDictation.
  ///
  /// In en, this message translates to:
  /// **'Dictation'**
  String get settingsDictation;

  /// No description provided for @settingsSectionMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get settingsSectionMore;

  /// No description provided for @settingsDemoMode.
  ///
  /// In en, this message translates to:
  /// **'Demo mode'**
  String get settingsDemoMode;

  /// No description provided for @settingsAlertsBackup.
  ///
  /// In en, this message translates to:
  /// **'Alerts & backup'**
  String get settingsAlertsBackup;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About & licenses'**
  String get settingsAbout;

  /// No description provided for @settingsMachineJump.
  ///
  /// In en, this message translates to:
  /// **'jump'**
  String get settingsMachineJump;

  /// No description provided for @settingsMachineDirect.
  ///
  /// In en, this message translates to:
  /// **'direct'**
  String get settingsMachineDirect;

  /// No description provided for @settingsMachineConnecting.
  ///
  /// In en, this message translates to:
  /// **'connecting'**
  String get settingsMachineConnecting;

  /// No description provided for @settingsMachineDegraded.
  ///
  /// In en, this message translates to:
  /// **'degraded'**
  String get settingsMachineDegraded;

  /// No description provided for @settingsMachineAuth.
  ///
  /// In en, this message translates to:
  /// **'auth'**
  String get settingsMachineAuth;

  /// No description provided for @settingsMachineVerify.
  ///
  /// In en, this message translates to:
  /// **'verify'**
  String get settingsMachineVerify;

  /// No description provided for @settingsMachineOffline.
  ///
  /// In en, this message translates to:
  /// **'offline'**
  String get settingsMachineOffline;

  /// No description provided for @dictationOnDevice.
  ///
  /// In en, this message translates to:
  /// **'On-device'**
  String get dictationOnDevice;

  /// No description provided for @dictationSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get dictationSystem;

  /// No description provided for @dictationOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get dictationOff;

  /// No description provided for @appearanceGhosttyApplied.
  ///
  /// In en, this message translates to:
  /// **'Applied custom Ghostty terminal theme.'**
  String get appearanceGhosttyApplied;

  /// No description provided for @appearancePasteGhosttyButton.
  ///
  /// In en, this message translates to:
  /// **'Paste / Import Ghostty Theme Config'**
  String get appearancePasteGhosttyButton;

  /// No description provided for @appearanceFontFamily.
  ///
  /// In en, this message translates to:
  /// **'Terminal font family'**
  String get appearanceFontFamily;

  /// No description provided for @appearanceFontSize.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get appearanceFontSize;

  /// No description provided for @appearanceLigatures.
  ///
  /// In en, this message translates to:
  /// **'Programming ligatures'**
  String get appearanceLigatures;

  /// No description provided for @appearanceContrastBoost.
  ///
  /// In en, this message translates to:
  /// **'Contrast boost'**
  String get appearanceContrastBoost;

  /// No description provided for @appearanceContrastBoostHint.
  ///
  /// In en, this message translates to:
  /// **'Increase minimum text contrast in terminal'**
  String get appearanceContrastBoostHint;

  /// No description provided for @appearanceScrollSpeed.
  ///
  /// In en, this message translates to:
  /// **'Scroll speed'**
  String get appearanceScrollSpeed;

  /// No description provided for @appearanceGhosttyDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Paste Ghostty Theme Config'**
  String get appearanceGhosttyDialogTitle;

  /// No description provided for @appearanceGhosttyPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview · fg/bg/cursor'**
  String get appearanceGhosttyPreview;

  /// No description provided for @appearanceImportThemeFile.
  ///
  /// In en, this message translates to:
  /// **'Import Theme File'**
  String get appearanceImportThemeFile;

  /// No description provided for @appearanceGhosttyLines.
  ///
  /// In en, this message translates to:
  /// **'Ghostty Theme Lines'**
  String get appearanceGhosttyLines;

  /// No description provided for @appearanceApplyTheme.
  ///
  /// In en, this message translates to:
  /// **'Apply Theme'**
  String get appearanceApplyTheme;

  /// No description provided for @appearanceZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom Out'**
  String get appearanceZoomOut;

  /// No description provided for @appearanceZoomReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get appearanceZoomReset;

  /// No description provided for @appearanceZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom In'**
  String get appearanceZoomIn;

  /// No description provided for @dictationSystemHint.
  ///
  /// In en, this message translates to:
  /// **'Platform voice recognition'**
  String get dictationSystemHint;

  /// No description provided for @dictationOnDeviceHint.
  ///
  /// In en, this message translates to:
  /// **'Local offline speech model'**
  String get dictationOnDeviceHint;

  /// No description provided for @dictationOffHint.
  ///
  /// In en, this message translates to:
  /// **'Disable voice dictation'**
  String get dictationOffHint;

  /// No description provided for @dictationWifiOnly.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi only model download'**
  String get dictationWifiOnly;

  /// No description provided for @dictationPrepareModel.
  ///
  /// In en, this message translates to:
  /// **'Prepare Offline Model'**
  String get dictationPrepareModel;

  /// No description provided for @dictationWifiRequired.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi required for offline speech model'**
  String get dictationWifiRequired;

  /// No description provided for @dictationWifiRequiredBody.
  ///
  /// In en, this message translates to:
  /// **'Connect to Wi-Fi or turn off the Wi-Fi-only download guard to download the on-device speech pack.'**
  String get dictationWifiRequiredBody;

  /// No description provided for @dictationStatusReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get dictationStatusReady;

  /// No description provided for @dictationStatusDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get dictationStatusDownloading;

  /// No description provided for @dictationStatusNeedsWifi.
  ///
  /// In en, this message translates to:
  /// **'Needs Wi-Fi'**
  String get dictationStatusNeedsWifi;

  /// No description provided for @dictationStatusNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'Not Installed'**
  String get dictationStatusNotInstalled;

  /// No description provided for @backupExportTitle.
  ///
  /// In en, this message translates to:
  /// **'Export Config JSON'**
  String get backupExportTitle;

  /// No description provided for @backupNonSecretTitle.
  ///
  /// In en, this message translates to:
  /// **'Non-secret backup only'**
  String get backupNonSecretTitle;

  /// No description provided for @backupNonSecretBody.
  ///
  /// In en, this message translates to:
  /// **'Private keys, passphrases, and CA certificates are excluded from JSON export.'**
  String get backupNonSecretBody;

  /// No description provided for @backupCopyJson.
  ///
  /// In en, this message translates to:
  /// **'Copy JSON'**
  String get backupCopyJson;

  /// No description provided for @backupImported.
  ///
  /// In en, this message translates to:
  /// **'Imported configuration JSON.'**
  String get backupImported;

  /// No description provided for @alertsSection.
  ///
  /// In en, this message translates to:
  /// **'Alerts'**
  String get alertsSection;

  /// No description provided for @alertsSounds.
  ///
  /// In en, this message translates to:
  /// **'Alert sounds'**
  String get alertsSounds;

  /// No description provided for @alertsMuteAll.
  ///
  /// In en, this message translates to:
  /// **'Mute all alerts'**
  String get alertsMuteAll;

  /// No description provided for @alertsPreviewBlocked.
  ///
  /// In en, this message translates to:
  /// **'Preview Blocked'**
  String get alertsPreviewBlocked;

  /// No description provided for @alertsPreviewDone.
  ///
  /// In en, this message translates to:
  /// **'Preview Done'**
  String get alertsPreviewDone;

  /// No description provided for @backupSection.
  ///
  /// In en, this message translates to:
  /// **'Worktree & config backup'**
  String get backupSection;

  /// No description provided for @backupWorktreeDir.
  ///
  /// In en, this message translates to:
  /// **'Default worktree directory'**
  String get backupWorktreeDir;

  /// No description provided for @backupWorktreeSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved default worktree directory.'**
  String get backupWorktreeSaved;

  /// No description provided for @backupImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import Config JSON'**
  String get backupImportTitle;

  /// No description provided for @backupInvalidJson.
  ///
  /// In en, this message translates to:
  /// **'Invalid JSON'**
  String get backupInvalidJson;

  /// No description provided for @backupPickFile.
  ///
  /// In en, this message translates to:
  /// **'Pick JSON File'**
  String get backupPickFile;

  /// No description provided for @backupPasteJson.
  ///
  /// In en, this message translates to:
  /// **'Paste Config JSON'**
  String get backupPasteJson;

  /// No description provided for @backupExpectedObject.
  ///
  /// In en, this message translates to:
  /// **'Expected a JSON object'**
  String get backupExpectedObject;

  /// No description provided for @backupImport.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get backupImport;

  /// No description provided for @settingsAboutTagline.
  ///
  /// In en, this message translates to:
  /// **'Mobile terminal & coding-agent client for herdr-core.'**
  String get settingsAboutTagline;

  /// No description provided for @settingsAboutVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String settingsAboutVersion(String version);

  /// No description provided for @settingsAboutEngine.
  ///
  /// In en, this message translates to:
  /// **'Terminal engine: {engine}'**
  String settingsAboutEngine(String engine);

  /// No description provided for @settingsAboutLicenses.
  ///
  /// In en, this message translates to:
  /// **'Licenses'**
  String get settingsAboutLicenses;

  /// No description provided for @machinesProfileSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved SSH Profile.'**
  String get machinesProfileSaved;

  /// No description provided for @machinesJumpHostSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved Jump Host.'**
  String get machinesJumpHostSaved;

  /// No description provided for @machinesTitle.
  ///
  /// In en, this message translates to:
  /// **'Machines & SSH'**
  String get machinesTitle;

  /// No description provided for @machinesRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh machines and readiness'**
  String get machinesRefresh;

  /// No description provided for @machinesTabMachines.
  ///
  /// In en, this message translates to:
  /// **'Machines'**
  String get machinesTabMachines;

  /// No description provided for @machinesTabJumpHosts.
  ///
  /// In en, this message translates to:
  /// **'Jump hosts'**
  String get machinesTabJumpHosts;

  /// No description provided for @machinesTabJumpHostsSemantics.
  ///
  /// In en, this message translates to:
  /// **'Jump Hosts'**
  String get machinesTabJumpHostsSemantics;

  /// No description provided for @machinesTabCredentials.
  ///
  /// In en, this message translates to:
  /// **'Credentials'**
  String get machinesTabCredentials;

  /// No description provided for @machinesTabImport.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get machinesTabImport;

  /// No description provided for @machinesTabImportSemantics.
  ///
  /// In en, this message translates to:
  /// **'Import and Discover'**
  String get machinesTabImportSemantics;

  /// No description provided for @machinesAddProfile.
  ///
  /// In en, this message translates to:
  /// **'Add SSH profile'**
  String get machinesAddProfile;

  /// No description provided for @machinesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No machines yet. Add an SSH profile or import ~/.ssh/config.'**
  String get machinesEmpty;

  /// No description provided for @machinesError.
  ///
  /// In en, this message translates to:
  /// **'Machine error'**
  String get machinesError;

  /// No description provided for @machinesVia.
  ///
  /// In en, this message translates to:
  /// **'via {name}'**
  String machinesVia(String name);

  /// No description provided for @machinesRebuiltHint.
  ///
  /// In en, this message translates to:
  /// **'rebuilt · reconnect'**
  String get machinesRebuiltHint;

  /// No description provided for @machinesSameCoreAs.
  ///
  /// In en, this message translates to:
  /// **'Same Core as {name}, shown there. To use both, give one its own HC_SESSION under Advanced.'**
  String machinesSameCoreAs(String name);

  /// No description provided for @machinesDeleteProfile.
  ///
  /// In en, this message translates to:
  /// **'Delete SSH Profile'**
  String get machinesDeleteProfile;

  /// No description provided for @machinesFdaTitle.
  ///
  /// In en, this message translates to:
  /// **'macOS Full Disk Access Required'**
  String get machinesFdaTitle;

  /// No description provided for @machinesLingerTitle.
  ///
  /// In en, this message translates to:
  /// **'Linux loginctl Linger Disabled'**
  String get machinesLingerTitle;

  /// No description provided for @machinesFdaBody.
  ///
  /// In en, this message translates to:
  /// **'Grant Full Disk Access to {binary} so agents can access protected folders.'**
  String machinesFdaBody(String binary);

  /// No description provided for @machinesLingerBody.
  ///
  /// In en, this message translates to:
  /// **'Enable linger for {user} so Core stays alive after SSH disconnects.'**
  String machinesLingerBody(String user);

  /// No description provided for @machinesThisUser.
  ///
  /// In en, this message translates to:
  /// **'this user'**
  String get machinesThisUser;

  /// No description provided for @machinesCopyFix.
  ///
  /// In en, this message translates to:
  /// **'Copy fix command'**
  String get machinesCopyFix;

  /// No description provided for @machinesFixCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied readiness command to clipboard.'**
  String get machinesFixCopied;

  /// No description provided for @machinesAddJumpHost.
  ///
  /// In en, this message translates to:
  /// **'Add jump host'**
  String get machinesAddJumpHost;

  /// No description provided for @machinesJumpHostsHeader.
  ///
  /// In en, this message translates to:
  /// **'Jump hosts · max 1 hop'**
  String get machinesJumpHostsHeader;

  /// No description provided for @machinesJumpHostsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No jump hosts yet. Add one to reach machines behind a bastion.'**
  String get machinesJumpHostsEmpty;

  /// No description provided for @machinesEditJumpHost.
  ///
  /// In en, this message translates to:
  /// **'Edit Jump Host'**
  String get machinesEditJumpHost;

  /// No description provided for @machinesDeleteJumpHost.
  ///
  /// In en, this message translates to:
  /// **'Delete Jump Host'**
  String get machinesDeleteJumpHost;

  /// No description provided for @machinesAddEasyTier.
  ///
  /// In en, this message translates to:
  /// **'Add EasyTier network'**
  String get machinesAddEasyTier;

  /// No description provided for @machinesEasyTierHeader.
  ///
  /// In en, this message translates to:
  /// **'EasyTier · in-app only'**
  String get machinesEasyTierHeader;

  /// No description provided for @machinesEasyTierEmpty.
  ///
  /// In en, this message translates to:
  /// **'No EasyTier networks yet. Traffic stays strictly inside Anywhere with no system VPN.'**
  String get machinesEasyTierEmpty;

  /// No description provided for @machinesEasyTierSaved.
  ///
  /// In en, this message translates to:
  /// **'EasyTier network saved.'**
  String get machinesEasyTierSaved;

  /// No description provided for @machinesEditEasyTier.
  ///
  /// In en, this message translates to:
  /// **'Edit EasyTier network'**
  String get machinesEditEasyTier;

  /// No description provided for @machinesDeleteEasyTier.
  ///
  /// In en, this message translates to:
  /// **'Delete EasyTier network'**
  String get machinesDeleteEasyTier;

  /// No description provided for @machinesViaEasyTier.
  ///
  /// In en, this message translates to:
  /// **'via EasyTier {name}'**
  String machinesViaEasyTier(String name);

  /// No description provided for @machinesEasyTierPeersCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 peer} other{{count} peers}}'**
  String machinesEasyTierPeersCount(int count);

  /// No description provided for @machinesStateConnected.
  ///
  /// In en, this message translates to:
  /// **'connected'**
  String get machinesStateConnected;

  /// No description provided for @machinesStateDegraded.
  ///
  /// In en, this message translates to:
  /// **'degraded'**
  String get machinesStateDegraded;

  /// No description provided for @machinesStateAuthPaused.
  ///
  /// In en, this message translates to:
  /// **'auth paused'**
  String get machinesStateAuthPaused;

  /// No description provided for @machinesStateSuspended.
  ///
  /// In en, this message translates to:
  /// **'suspended'**
  String get machinesStateSuspended;

  /// No description provided for @machinesStateConnectingJump.
  ///
  /// In en, this message translates to:
  /// **'connecting jump'**
  String get machinesStateConnectingJump;

  /// No description provided for @machinesStateConnecting.
  ///
  /// In en, this message translates to:
  /// **'connecting'**
  String get machinesStateConnecting;

  /// No description provided for @machinesStateVerifyingHostKey.
  ///
  /// In en, this message translates to:
  /// **'verifying host key'**
  String get machinesStateVerifyingHostKey;

  /// No description provided for @machinesStateAuthenticating.
  ///
  /// In en, this message translates to:
  /// **'authenticating'**
  String get machinesStateAuthenticating;

  /// No description provided for @machinesStateHandshaking.
  ///
  /// In en, this message translates to:
  /// **'handshaking'**
  String get machinesStateHandshaking;

  /// No description provided for @machinesStateOffline.
  ///
  /// In en, this message translates to:
  /// **'offline'**
  String get machinesStateOffline;

  /// No description provided for @profileAdvanced.
  ///
  /// In en, this message translates to:
  /// **'ADVANCED'**
  String get profileAdvanced;

  /// No description provided for @profileHost.
  ///
  /// In en, this message translates to:
  /// **'Host'**
  String get profileHost;

  /// No description provided for @profileHostHint.
  ///
  /// In en, this message translates to:
  /// **'IP or hostname'**
  String get profileHostHint;

  /// No description provided for @profileRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get profileRequired;

  /// No description provided for @profilePort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get profilePort;

  /// No description provided for @signInMethod.
  ///
  /// In en, this message translates to:
  /// **'Sign in with'**
  String get signInMethod;

  /// No description provided for @signInPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get signInPassword;

  /// No description provided for @signInKey.
  ///
  /// In en, this message translates to:
  /// **'Key'**
  String get signInKey;

  /// No description provided for @signInAsk.
  ///
  /// In en, this message translates to:
  /// **'Ask each time'**
  String get signInAsk;

  /// No description provided for @signInPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the password'**
  String get signInPasswordRequired;

  /// No description provided for @signInPasswordSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved. Leave blank to keep it.'**
  String get signInPasswordSaved;

  /// No description provided for @signInShowPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get signInShowPassword;

  /// No description provided for @signInHidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get signInHidePassword;

  /// No description provided for @signInPasswordHelper.
  ///
  /// In en, this message translates to:
  /// **'Kept in this device\'s secure storage, never in plain text.'**
  String get signInPasswordHelper;

  /// No description provided for @signInAskHelper.
  ///
  /// In en, this message translates to:
  /// **'You\'ll type a password or code each time you connect. Nothing is saved.'**
  String get signInAskHelper;

  /// No description provided for @signInKeyRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a key'**
  String get signInKeyRequired;

  /// No description provided for @signInNoKeys.
  ///
  /// In en, this message translates to:
  /// **'No keys yet. Add one under Credentials.'**
  String get signInNoKeys;

  /// No description provided for @profileNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New SSH profile'**
  String get profileNewTitle;

  /// No description provided for @profileEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit SSH profile'**
  String get profileEditTitle;

  /// No description provided for @profileSectionMachine.
  ///
  /// In en, this message translates to:
  /// **'Machine'**
  String get profileSectionMachine;

  /// No description provided for @profileName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get profileName;

  /// No description provided for @profileNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. gpu-box'**
  String get profileNameHint;

  /// No description provided for @profileNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Name required'**
  String get profileNameRequired;

  /// No description provided for @profileUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get profileUsername;

  /// No description provided for @profileUsernameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. ubuntu'**
  String get profileUsernameHint;

  /// No description provided for @profileUsernameRequired.
  ///
  /// In en, this message translates to:
  /// **'Username required'**
  String get profileUsernameRequired;

  /// No description provided for @profileSectionRoute.
  ///
  /// In en, this message translates to:
  /// **'Route'**
  String get profileSectionRoute;

  /// No description provided for @profileJumpHost.
  ///
  /// In en, this message translates to:
  /// **'Jump host'**
  String get profileJumpHost;

  /// No description provided for @profileJumpHostHelper.
  ///
  /// In en, this message translates to:
  /// **'Direct, or through one jump host.'**
  String get profileJumpHostHelper;

  /// No description provided for @profileDirect.
  ///
  /// In en, this message translates to:
  /// **'Direct (0-hop)'**
  String get profileDirect;

  /// No description provided for @profileSectionAuth.
  ///
  /// In en, this message translates to:
  /// **'Authentication'**
  String get profileSectionAuth;

  /// No description provided for @profileHcSession.
  ///
  /// In en, this message translates to:
  /// **'HC_SESSION override'**
  String get profileHcSession;

  /// No description provided for @profileOptional.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get profileOptional;

  /// No description provided for @profileHerdrBin.
  ///
  /// In en, this message translates to:
  /// **'herdr-core binary'**
  String get profileHerdrBin;

  /// No description provided for @profileHerdrBinHint.
  ///
  /// In en, this message translates to:
  /// **'Optional path override'**
  String get profileHerdrBinHint;

  /// No description provided for @profileEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get profileEnabled;

  /// No description provided for @jumpHostNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New jump host'**
  String get jumpHostNewTitle;

  /// No description provided for @jumpHostEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit jump host'**
  String get jumpHostEditTitle;

  /// No description provided for @jumpHostSection.
  ///
  /// In en, this message translates to:
  /// **'Jump host'**
  String get jumpHostSection;

  /// No description provided for @jumpHostNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. corp-jump'**
  String get jumpHostNameHint;

  /// No description provided for @profileEasyTierNetwork.
  ///
  /// In en, this message translates to:
  /// **'EasyTier network'**
  String get profileEasyTierNetwork;

  /// No description provided for @profileEasyTierHelper.
  ///
  /// In en, this message translates to:
  /// **'Optional in-app overlay; never affects other apps.'**
  String get profileEasyTierHelper;

  /// No description provided for @profileEasyTierNone.
  ///
  /// In en, this message translates to:
  /// **'None (Direct network)'**
  String get profileEasyTierNone;

  /// No description provided for @easyTierNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New EasyTier network'**
  String get easyTierNewTitle;

  /// No description provided for @easyTierEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit EasyTier network'**
  String get easyTierEditTitle;

  /// No description provided for @easyTierSectionNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get easyTierSectionNetwork;

  /// No description provided for @easyTierNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. home-mesh'**
  String get easyTierNameHint;

  /// No description provided for @easyTierNetworkName.
  ///
  /// In en, this message translates to:
  /// **'Network name'**
  String get easyTierNetworkName;

  /// No description provided for @easyTierNetworkNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. my-lab-mesh'**
  String get easyTierNetworkNameHint;

  /// No description provided for @easyTierNetworkNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Network name required'**
  String get easyTierNetworkNameRequired;

  /// No description provided for @easyTierNetworkSecret.
  ///
  /// In en, this message translates to:
  /// **'Network secret'**
  String get easyTierNetworkSecret;

  /// No description provided for @easyTierNetworkSecretSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved in vault. Leave blank to keep it.'**
  String get easyTierNetworkSecretSaved;

  /// No description provided for @easyTierNetworkSecretHelper.
  ///
  /// In en, this message translates to:
  /// **'Stored in device vault. Use a strong passphrase.'**
  String get easyTierNetworkSecretHelper;

  /// No description provided for @easyTierPeers.
  ///
  /// In en, this message translates to:
  /// **'Peer URLs'**
  String get easyTierPeers;

  /// No description provided for @easyTierPeersHint.
  ///
  /// In en, this message translates to:
  /// **'tcp://peer.example.com:11010'**
  String get easyTierPeersHint;

  /// No description provided for @easyTierPeersHelper.
  ///
  /// In en, this message translates to:
  /// **'One per line. Allowed: tcp://, udp://, ws://, wss://'**
  String get easyTierPeersHelper;

  /// No description provided for @easyTierPeersRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter at least one valid peer URL (tcp/udp/ws/wss)'**
  String get easyTierPeersRequired;

  /// No description provided for @easyTierSectionSecurity.
  ///
  /// In en, this message translates to:
  /// **'Security & Routing'**
  String get easyTierSectionSecurity;

  /// No description provided for @easyTierEncryption.
  ///
  /// In en, this message translates to:
  /// **'Encryption'**
  String get easyTierEncryption;

  /// No description provided for @easyTierIpv4.
  ///
  /// In en, this message translates to:
  /// **'Static IPv4 (CIDR)'**
  String get easyTierIpv4;

  /// No description provided for @easyTierIpv4Hint.
  ///
  /// In en, this message translates to:
  /// **'Leave blank for DHCP (e.g. 10.144.144.2/24)'**
  String get easyTierIpv4Hint;

  /// No description provided for @easyTierIpv4Invalid.
  ///
  /// In en, this message translates to:
  /// **'Use CIDR format like 10.144.144.2/24'**
  String get easyTierIpv4Invalid;

  /// No description provided for @easyTierDisableP2p.
  ///
  /// In en, this message translates to:
  /// **'Relay only (disable P2P)'**
  String get easyTierDisableP2p;

  /// No description provided for @easyTierStunServers.
  ///
  /// In en, this message translates to:
  /// **'Custom STUN servers (optional)'**
  String get easyTierStunServers;

  /// No description provided for @easyTierStunServersHint.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to disable STUN (e.g. stun.example.com:3478)'**
  String get easyTierStunServersHint;

  /// No description provided for @easyTierStunServersHelper.
  ///
  /// In en, this message translates to:
  /// **'Blank disables all STUN traffic (never contacts easytier.cn). One host or host:port per line.'**
  String get easyTierStunServersHelper;

  /// No description provided for @easyTierStunServersInvalid.
  ///
  /// In en, this message translates to:
  /// **'Use host or host:port (txt: and URL schemes are disallowed)'**
  String get easyTierStunServersInvalid;

  /// No description provided for @easyTierInAppNotice.
  ///
  /// In en, this message translates to:
  /// **'Runs strictly inside Anywhere (no TUN, no VpnService, no local ports).'**
  String get easyTierInAppNotice;

  /// No description provided for @authFieldPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Key Passphrase'**
  String get authFieldPassphrase;

  /// No description provided for @authFieldPassword.
  ///
  /// In en, this message translates to:
  /// **'SSH Password'**
  String get authFieldPassword;

  /// No description provided for @authFieldCode.
  ///
  /// In en, this message translates to:
  /// **'Verification Code'**
  String get authFieldCode;

  /// No description provided for @authHopJumpHost.
  ///
  /// In en, this message translates to:
  /// **'Jump Host'**
  String get authHopJumpHost;

  /// No description provided for @authHopTarget.
  ///
  /// In en, this message translates to:
  /// **'Target'**
  String get authHopTarget;

  /// No description provided for @authKindPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Passphrase'**
  String get authKindPassphrase;

  /// No description provided for @authKindPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authKindPassword;

  /// No description provided for @authKindInteractive.
  ///
  /// In en, this message translates to:
  /// **'MFA / Interactive'**
  String get authKindInteractive;

  /// No description provided for @authTitle.
  ///
  /// In en, this message translates to:
  /// **'SSH Authentication'**
  String get authTitle;

  /// No description provided for @authShowValue.
  ///
  /// In en, this message translates to:
  /// **'Show value'**
  String get authShowValue;

  /// No description provided for @authHideValue.
  ///
  /// In en, this message translates to:
  /// **'Hide value'**
  String get authHideValue;

  /// No description provided for @authMemoryOnly.
  ///
  /// In en, this message translates to:
  /// **'Entered secrets stay in memory only and are never written to SQLite.'**
  String get authMemoryOnly;

  /// No description provided for @authSubmit.
  ///
  /// In en, this message translates to:
  /// **'Authenticate'**
  String get authSubmit;

  /// No description provided for @hostKeyTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify Host Key'**
  String get hostKeyTitle;

  /// No description provided for @hostKeyHost.
  ///
  /// In en, this message translates to:
  /// **'Host'**
  String get hostKeyHost;

  /// No description provided for @hostKeyAlgorithm.
  ///
  /// In en, this message translates to:
  /// **'Algorithm'**
  String get hostKeyAlgorithm;

  /// No description provided for @hostKeyFingerprint.
  ///
  /// In en, this message translates to:
  /// **'SHA-256 fingerprint'**
  String get hostKeyFingerprint;

  /// No description provided for @hostKeyPreviousFingerprint.
  ///
  /// In en, this message translates to:
  /// **'Previously trusted fingerprint'**
  String get hostKeyPreviousFingerprint;

  /// No description provided for @hostKeyCertificate.
  ///
  /// In en, this message translates to:
  /// **'OpenSSH Host Certificate'**
  String get hostKeyCertificate;

  /// No description provided for @hostKeyAnyPrincipal.
  ///
  /// In en, this message translates to:
  /// **'(any)'**
  String get hostKeyAnyPrincipal;

  /// No description provided for @hostKeyReject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get hostKeyReject;

  /// No description provided for @hostKeyAcceptOnce.
  ///
  /// In en, this message translates to:
  /// **'Accept Once'**
  String get hostKeyAcceptOnce;

  /// No description provided for @hostKeyReplaceTrust.
  ///
  /// In en, this message translates to:
  /// **'Replace & Trust Key'**
  String get hostKeyReplaceTrust;

  /// No description provided for @hostKeyAcceptTrust.
  ///
  /// In en, this message translates to:
  /// **'Accept & Trust'**
  String get hostKeyAcceptTrust;

  /// No description provided for @hostKeyUnknownTitle.
  ///
  /// In en, this message translates to:
  /// **'Unknown host key'**
  String get hostKeyUnknownTitle;

  /// No description provided for @hostKeyUnknownBody.
  ///
  /// In en, this message translates to:
  /// **'Verify this fingerprint out-of-band before trusting the remote Machine.'**
  String get hostKeyUnknownBody;

  /// No description provided for @hostKeyChangedTitle.
  ///
  /// In en, this message translates to:
  /// **'Host key changed — possible MITM warning'**
  String get hostKeyChangedTitle;

  /// No description provided for @hostKeyChangedBody.
  ///
  /// In en, this message translates to:
  /// **'The presented key differs from your saved known_hosts entry. Only proceed if you intentionally rebuilt this host.'**
  String get hostKeyChangedBody;

  /// No description provided for @hostKeyRevokedTitle.
  ///
  /// In en, this message translates to:
  /// **'Host key is revoked'**
  String get hostKeyRevokedTitle;

  /// No description provided for @hostKeyRevokedBody.
  ///
  /// In en, this message translates to:
  /// **'This key is explicitly revoked in known_hosts. Accepting is disabled for your protection.'**
  String get hostKeyRevokedBody;

  /// No description provided for @hostKeyCertInvalidTitle.
  ///
  /// In en, this message translates to:
  /// **'Host certificate validation failed'**
  String get hostKeyCertInvalidTitle;

  /// No description provided for @hostKeyCertInvalidBody.
  ///
  /// In en, this message translates to:
  /// **'The presented OpenSSH host certificate is expired, untrusted, or does not match the hostname.'**
  String get hostKeyCertInvalidBody;

  /// No description provided for @importerNeedConfig.
  ///
  /// In en, this message translates to:
  /// **'Paste or pick an ~/.ssh/config file first.'**
  String get importerNeedConfig;

  /// No description provided for @importerImported.
  ///
  /// In en, this message translates to:
  /// **'Imported {jumpHosts, plural, =1{1 jump host} other{{jumpHosts} jump hosts}} and {profiles, plural, =1{1 SSH profile} other{{profiles} SSH profiles}}.'**
  String importerImported(int jumpHosts, int profiles);

  /// No description provided for @importerNeedMachine.
  ///
  /// In en, this message translates to:
  /// **'Connect at least one Machine to run 3-source discovery.'**
  String get importerNeedMachine;

  /// No description provided for @importerAdded.
  ///
  /// In en, this message translates to:
  /// **'Added \"{name}\" as an SSH Profile.'**
  String importerAdded(String name);

  /// No description provided for @importerFailed.
  ///
  /// In en, this message translates to:
  /// **'Operation failed'**
  String get importerFailed;

  /// No description provided for @importerSection.
  ///
  /// In en, this message translates to:
  /// **'~/.ssh/config Single-Hop Importer'**
  String get importerSection;

  /// No description provided for @importerDescription.
  ///
  /// In en, this message translates to:
  /// **'Imports direct (0-hop) and single Jump Host (1-hop) entries. Multi-hop chains (>1 jump) are listed as skipped.'**
  String get importerDescription;

  /// No description provided for @importerPasteConfig.
  ///
  /// In en, this message translates to:
  /// **'Paste ~/.ssh/config'**
  String get importerPasteConfig;

  /// No description provided for @importerPickFile.
  ///
  /// In en, this message translates to:
  /// **'Pick File'**
  String get importerPickFile;

  /// No description provided for @importerParsing.
  ///
  /// In en, this message translates to:
  /// **'Parsing...'**
  String get importerParsing;

  /// No description provided for @importerParse.
  ///
  /// In en, this message translates to:
  /// **'Parse Config'**
  String get importerParse;

  /// No description provided for @importerImportable.
  ///
  /// In en, this message translates to:
  /// **'Importable: {profiles, plural, =1{1 profile} other{{profiles} profiles}} · {jumpHosts, plural, =1{1 jump host} other{{jumpHosts} jump hosts}}'**
  String importerImportable(int profiles, int jumpHosts);

  /// No description provided for @importerJumpHostBadge.
  ///
  /// In en, this message translates to:
  /// **'Jump Host'**
  String get importerJumpHostBadge;

  /// No description provided for @importerOneHop.
  ///
  /// In en, this message translates to:
  /// **'1-hop'**
  String get importerOneHop;

  /// No description provided for @importerDirect.
  ///
  /// In en, this message translates to:
  /// **'Direct'**
  String get importerDirect;

  /// No description provided for @importerSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped entries ({count})'**
  String importerSkipped(int count);

  /// No description provided for @importerImporting.
  ///
  /// In en, this message translates to:
  /// **'Importing...'**
  String get importerImporting;

  /// No description provided for @importerImportAll.
  ///
  /// In en, this message translates to:
  /// **'Import {profiles, plural, =1{1 profile} other{{profiles} profiles}} & {jumpHosts, plural, =1{1 jump host} other{{jumpHosts} jump hosts}}'**
  String importerImportAll(int profiles, int jumpHosts);

  /// No description provided for @importerDiscoverySection.
  ///
  /// In en, this message translates to:
  /// **'3-Source Cascade Discovery'**
  String get importerDiscoverySection;

  /// No description provided for @importerDiscoveryDescription.
  ///
  /// In en, this message translates to:
  /// **'Merges hc machine, remote ~/.ssh/config, and tailscale status --json from a connected Machine.'**
  String get importerDiscoveryDescription;

  /// No description provided for @importerSeedMachine.
  ///
  /// In en, this message translates to:
  /// **'Discovery Seed Machine'**
  String get importerSeedMachine;

  /// No description provided for @importerDiscovering.
  ///
  /// In en, this message translates to:
  /// **'Discovering...'**
  String get importerDiscovering;

  /// No description provided for @importerDiscover.
  ///
  /// In en, this message translates to:
  /// **'Discover Machines'**
  String get importerDiscover;

  /// No description provided for @importerAddAsProfile.
  ///
  /// In en, this message translates to:
  /// **'Add as SSH Profile'**
  String get importerAddAsProfile;

  /// No description provided for @credentialsKeyGenerated.
  ///
  /// In en, this message translates to:
  /// **'Key Generated'**
  String get credentialsKeyGenerated;

  /// No description provided for @credentialsStoredInVault.
  ///
  /// In en, this message translates to:
  /// **'Private key is stored strictly inside the platform CredentialVault.'**
  String get credentialsStoredInVault;

  /// No description provided for @credentialsFingerprint.
  ///
  /// In en, this message translates to:
  /// **'SHA-256 fingerprint'**
  String get credentialsFingerprint;

  /// No description provided for @credentialsPublicKey.
  ///
  /// In en, this message translates to:
  /// **'Public key (OpenSSH)'**
  String get credentialsPublicKey;

  /// No description provided for @credentialsDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get credentialsDone;

  /// No description provided for @credentialsCopyPublicKey.
  ///
  /// In en, this message translates to:
  /// **'Copy Public Key'**
  String get credentialsCopyPublicKey;

  /// No description provided for @credentialsImported.
  ///
  /// In en, this message translates to:
  /// **'Imported SSH credential into CredentialVault.'**
  String get credentialsImported;

  /// No description provided for @credentialsCertReplacedReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Replaced OpenSSH CA certificate in-place and reconnecting {count, plural, =1{1 paused machine} other{{count} paused machines}}.'**
  String credentialsCertReplacedReconnecting(int count);

  /// No description provided for @credentialsCertReplaced.
  ///
  /// In en, this message translates to:
  /// **'Replaced OpenSSH CA certificate in-place (private key untouched).'**
  String get credentialsCertReplaced;

  /// No description provided for @credentialsInspectPrompt.
  ///
  /// In en, this message translates to:
  /// **'Inspect certificate'**
  String get credentialsInspectPrompt;

  /// No description provided for @credentialsNoCert.
  ///
  /// In en, this message translates to:
  /// **'No OpenSSH CA certificate attached to {label}.'**
  String credentialsNoCert(String label);

  /// No description provided for @credentialsCertTitle.
  ///
  /// In en, this message translates to:
  /// **'OpenSSH CA Certificate'**
  String get credentialsCertTitle;

  /// No description provided for @credentialsDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted credential {label}.'**
  String credentialsDeleted(String label);

  /// No description provided for @credentialsGenerateKey.
  ///
  /// In en, this message translates to:
  /// **'Generate key'**
  String get credentialsGenerateKey;

  /// No description provided for @credentialsImportKey.
  ///
  /// In en, this message translates to:
  /// **'Import key'**
  String get credentialsImportKey;

  /// No description provided for @credentialsError.
  ///
  /// In en, this message translates to:
  /// **'Credential error'**
  String get credentialsError;

  /// No description provided for @credentialsHeader.
  ///
  /// In en, this message translates to:
  /// **'Credentials & CA certificates'**
  String get credentialsHeader;

  /// No description provided for @credentialsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No SSH credentials stored yet. Generate an Ed25519 keypair or import an existing key and OpenSSH CA certificate.'**
  String get credentialsEmpty;

  /// No description provided for @credentialsPublicKeyCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied public key for {label}.'**
  String credentialsPublicKeyCopied(String label);

  /// No description provided for @credentialsCopyIdCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied ssh-copy-id / authorized_keys command for {label}.'**
  String credentialsCopyIdCopied(String label);

  /// No description provided for @credentialsCopySshCopyId.
  ///
  /// In en, this message translates to:
  /// **'Copy ssh-copy-id'**
  String get credentialsCopySshCopyId;

  /// No description provided for @credentialsReplaceCert.
  ///
  /// In en, this message translates to:
  /// **'Replace CA Cert'**
  String get credentialsReplaceCert;

  /// No description provided for @credentialsAttachCert.
  ///
  /// In en, this message translates to:
  /// **'Attach CA Cert'**
  String get credentialsAttachCert;

  /// No description provided for @credentialsInspectCert.
  ///
  /// In en, this message translates to:
  /// **'Inspect Cert'**
  String get credentialsInspectCert;

  /// No description provided for @credentialsDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete credential'**
  String get credentialsDelete;

  /// No description provided for @credentialsNotYetValid.
  ///
  /// In en, this message translates to:
  /// **'Not Yet Valid'**
  String get credentialsNotYetValid;

  /// No description provided for @credentialsExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get credentialsExpired;

  /// No description provided for @credentialsExpiring.
  ///
  /// In en, this message translates to:
  /// **'Expiring {duration}'**
  String credentialsExpiring(String duration);

  /// No description provided for @credentialsValid.
  ///
  /// In en, this message translates to:
  /// **'Valid'**
  String get credentialsValid;

  /// No description provided for @credentialsKeygenTitle.
  ///
  /// In en, this message translates to:
  /// **'Generate SSH Keypair'**
  String get credentialsKeygenTitle;

  /// No description provided for @credentialsKeygenFailed.
  ///
  /// In en, this message translates to:
  /// **'Keygen failed'**
  String get credentialsKeygenFailed;

  /// No description provided for @credentialsLabel.
  ///
  /// In en, this message translates to:
  /// **'Credential Label'**
  String get credentialsLabel;

  /// No description provided for @credentialsLabelRequired.
  ///
  /// In en, this message translates to:
  /// **'Label required'**
  String get credentialsLabelRequired;

  /// No description provided for @credentialsKeyComment.
  ///
  /// In en, this message translates to:
  /// **'Key Comment'**
  String get credentialsKeyComment;

  /// No description provided for @credentialsPassphraseOptional.
  ///
  /// In en, this message translates to:
  /// **'Passphrase (optional)'**
  String get credentialsPassphraseOptional;

  /// No description provided for @credentialsRequireBiometric.
  ///
  /// In en, this message translates to:
  /// **'Require Biometric Unlock'**
  String get credentialsRequireBiometric;

  /// No description provided for @credentialsGenerating.
  ///
  /// In en, this message translates to:
  /// **'Generating...'**
  String get credentialsGenerating;

  /// No description provided for @credentialsGenerate.
  ///
  /// In en, this message translates to:
  /// **'Generate'**
  String get credentialsGenerate;

  /// No description provided for @credentialsImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import SSH Key / CA Cert'**
  String get credentialsImportTitle;

  /// No description provided for @credentialsImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Import failed'**
  String get credentialsImportFailed;

  /// No description provided for @credentialsPickKeyFile.
  ///
  /// In en, this message translates to:
  /// **'Pick Key File'**
  String get credentialsPickKeyFile;

  /// No description provided for @credentialsPasteClipboard.
  ///
  /// In en, this message translates to:
  /// **'Paste Clipboard'**
  String get credentialsPasteClipboard;

  /// No description provided for @credentialsPrivateKey.
  ///
  /// In en, this message translates to:
  /// **'Private Key PEM / QR Payload'**
  String get credentialsPrivateKey;

  /// No description provided for @credentialsPrivateKeyRequired.
  ///
  /// In en, this message translates to:
  /// **'Private key required'**
  String get credentialsPrivateKeyRequired;

  /// No description provided for @credentialsCertOptional.
  ///
  /// In en, this message translates to:
  /// **'OpenSSH CA certificate (optional)'**
  String get credentialsCertOptional;

  /// No description provided for @credentialsPickCert.
  ///
  /// In en, this message translates to:
  /// **'Pick Cert'**
  String get credentialsPickCert;

  /// No description provided for @credentialsImporting.
  ///
  /// In en, this message translates to:
  /// **'Importing...'**
  String get credentialsImporting;

  /// No description provided for @credentialsSaveToVault.
  ///
  /// In en, this message translates to:
  /// **'Save to Vault'**
  String get credentialsSaveToVault;

  /// No description provided for @credentialsReplaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace OpenSSH CA Certificate'**
  String get credentialsReplaceTitle;

  /// No description provided for @credentialsReplaceDescription.
  ///
  /// In en, this message translates to:
  /// **'Updates only the short-lived CA certificate for \"{label}\" while keeping the existing private key untouched.'**
  String credentialsReplaceDescription(String label);

  /// No description provided for @credentialsCertRejected.
  ///
  /// In en, this message translates to:
  /// **'Certificate rejected'**
  String get credentialsCertRejected;

  /// No description provided for @credentialsPickCertFile.
  ///
  /// In en, this message translates to:
  /// **'Pick Cert File'**
  String get credentialsPickCertFile;

  /// No description provided for @credentialsPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get credentialsPaste;

  /// No description provided for @credentialsNewCert.
  ///
  /// In en, this message translates to:
  /// **'New OpenSSH CA Certificate'**
  String get credentialsNewCert;

  /// No description provided for @credentialsNeedCert.
  ///
  /// In en, this message translates to:
  /// **'Paste or pick a certificate first.'**
  String get credentialsNeedCert;

  /// No description provided for @credentialsVerifyPrompt.
  ///
  /// In en, this message translates to:
  /// **'Verify key for certificate update'**
  String get credentialsVerifyPrompt;

  /// No description provided for @credentialsKeyMissing.
  ///
  /// In en, this message translates to:
  /// **'Private key for {label} was not found in CredentialVault.'**
  String credentialsKeyMissing(String label);

  /// No description provided for @credentialsUpdating.
  ///
  /// In en, this message translates to:
  /// **'Updating...'**
  String get credentialsUpdating;

  /// No description provided for @credentialsReplaceCertificate.
  ///
  /// In en, this message translates to:
  /// **'Replace Certificate'**
  String get credentialsReplaceCertificate;

  /// No description provided for @credentialsKeygenLabelHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. phone-ed25519'**
  String get credentialsKeygenLabelHint;

  /// No description provided for @credentialsImportLabelHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. corp-id-ed25519'**
  String get credentialsImportLabelHint;

  /// No description provided for @newMenuLaunchDirectory.
  ///
  /// In en, this message translates to:
  /// **'Launch directory'**
  String get newMenuLaunchDirectory;

  /// No description provided for @newMenuBrowseDirectory.
  ///
  /// In en, this message translates to:
  /// **'Browse'**
  String get newMenuBrowseDirectory;

  /// No description provided for @newMenuChooseDirectoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose directory'**
  String get newMenuChooseDirectoryTitle;

  /// No description provided for @newMenuParentDirectory.
  ///
  /// In en, this message translates to:
  /// **'Parent folder'**
  String get newMenuParentDirectory;

  /// No description provided for @newMenuUseDirectory.
  ///
  /// In en, this message translates to:
  /// **'Use this folder'**
  String get newMenuUseDirectory;

  /// No description provided for @newMenuNoSubfolders.
  ///
  /// In en, this message translates to:
  /// **'No subfolders here.'**
  String get newMenuNoSubfolders;

  /// No description provided for @newMenuShowHiddenFolders.
  ///
  /// In en, this message translates to:
  /// **'Show hidden folders'**
  String get newMenuShowHiddenFolders;

  /// No description provided for @newMenuHideHiddenFolders.
  ///
  /// In en, this message translates to:
  /// **'Hide hidden folders'**
  String get newMenuHideHiddenFolders;

  /// No description provided for @newMenuRefreshFolder.
  ///
  /// In en, this message translates to:
  /// **'Refresh folder'**
  String get newMenuRefreshFolder;

  /// No description provided for @composeCommandsTitle.
  ///
  /// In en, this message translates to:
  /// **'Commands'**
  String get composeCommandsTitle;

  /// No description provided for @composeSkillsTitle.
  ///
  /// In en, this message translates to:
  /// **'Skills'**
  String get composeSkillsTitle;

  /// No description provided for @composeSyncingCommands.
  ///
  /// In en, this message translates to:
  /// **'Syncing...'**
  String get composeSyncingCommands;

  /// No description provided for @composeRefreshCommands.
  ///
  /// In en, this message translates to:
  /// **'Sync commands'**
  String get composeRefreshCommands;

  /// No description provided for @composeCommandSourceBuiltin.
  ///
  /// In en, this message translates to:
  /// **'built-in'**
  String get composeCommandSourceBuiltin;

  /// No description provided for @composeCommandSourceProject.
  ///
  /// In en, this message translates to:
  /// **'project'**
  String get composeCommandSourceProject;

  /// No description provided for @composeCommandSourceCustom.
  ///
  /// In en, this message translates to:
  /// **'custom'**
  String get composeCommandSourceCustom;

  /// No description provided for @composeCommandSourceSkill.
  ///
  /// In en, this message translates to:
  /// **'skill'**
  String get composeCommandSourceSkill;

  /// No description provided for @keybarArrows.
  ///
  /// In en, this message translates to:
  /// **'Arrow keys'**
  String get keybarArrows;

  /// No description provided for @settingsAgentLaunchArgs.
  ///
  /// In en, this message translates to:
  /// **'Agent launch args'**
  String get settingsAgentLaunchArgs;

  /// No description provided for @settingsAgentLaunchArgsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 agent} other{{count} agents}}'**
  String settingsAgentLaunchArgsCount(int count);

  /// No description provided for @agentLaunchArgsTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent launch args'**
  String get agentLaunchArgsTitle;

  /// No description provided for @agentLaunchArgsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Flags appended after the launch command'**
  String get agentLaunchArgsSubtitle;

  /// No description provided for @agentLaunchArgsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No agent configured yet.'**
  String get agentLaunchArgsEmpty;

  /// No description provided for @agentLaunchArgsNoExtra.
  ///
  /// In en, this message translates to:
  /// **'No extra flags'**
  String get agentLaunchArgsNoExtra;

  /// No description provided for @agentLaunchArgsRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove this agent'**
  String get agentLaunchArgsRemove;

  /// No description provided for @agentLaunchArgsAdd.
  ///
  /// In en, this message translates to:
  /// **'Add agent'**
  String get agentLaunchArgsAdd;

  /// No description provided for @agentLaunchArgsKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'Agent key (program name)'**
  String get agentLaunchArgsKeyLabel;

  /// No description provided for @agentLaunchArgsArgsLabel.
  ///
  /// In en, this message translates to:
  /// **'Extra flags'**
  String get agentLaunchArgsArgsLabel;

  /// No description provided for @agentLaunchArgsEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Launch args for {key}'**
  String agentLaunchArgsEditTitle(String key);

  /// No description provided for @newMenuChooseWhatToStart.
  ///
  /// In en, this message translates to:
  /// **'Choose what to start'**
  String get newMenuChooseWhatToStart;

  /// No description provided for @newMenuStartTitle.
  ///
  /// In en, this message translates to:
  /// **'What to start'**
  String get newMenuStartTitle;

  /// No description provided for @newMenuBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get newMenuBack;

  /// No description provided for @terminalCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get terminalCopied;

  /// No description provided for @overviewPaneActions.
  ///
  /// In en, this message translates to:
  /// **'Pane actions'**
  String get overviewPaneActions;

  /// No description provided for @keybarSwitchPage.
  ///
  /// In en, this message translates to:
  /// **'Switch key page'**
  String get keybarSwitchPage;

  /// No description provided for @inboxEmptyAction.
  ///
  /// In en, this message translates to:
  /// **'Browse Spaces'**
  String get inboxEmptyAction;

  /// No description provided for @inboxSortByPriorityTooltip.
  ///
  /// In en, this message translates to:
  /// **'Sorted by priority · tap to group by Space'**
  String get inboxSortByPriorityTooltip;

  /// No description provided for @inboxSortBySpaceTooltip.
  ///
  /// In en, this message translates to:
  /// **'Grouped by Space · tap for priority'**
  String get inboxSortBySpaceTooltip;

  /// No description provided for @machinesConnectedSummary.
  ///
  /// In en, this message translates to:
  /// **'{connected} / {total} connected'**
  String machinesConnectedSummary(int connected, int total);

  /// No description provided for @machinesDeleteProfileBody.
  ///
  /// In en, this message translates to:
  /// **'Removes this saved SSH profile from this device. The remote Machine is untouched.'**
  String get machinesDeleteProfileBody;

  /// No description provided for @machinesDeleteJumpHostBody.
  ///
  /// In en, this message translates to:
  /// **'Removes this saved Jump Host. Profiles using it will fall back to direct SSH.'**
  String get machinesDeleteJumpHostBody;

  /// No description provided for @machinesDeleteEasyTierBody.
  ///
  /// In en, this message translates to:
  /// **'Removes this EasyTier network and its saved secret from the device vault.'**
  String get machinesDeleteEasyTierBody;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
