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

  /// No description provided for @keybarArrowsAndMacros.
  ///
  /// In en, this message translates to:
  /// **'Arrow keys and macros'**
  String get keybarArrowsAndMacros;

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

  /// No description provided for @keybarRunMacro.
  ///
  /// In en, this message translates to:
  /// **'Run macro {name}'**
  String keybarRunMacro(String name);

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
