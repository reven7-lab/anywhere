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
