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

  /// No description provided for @settingsKeyBar.
  ///
  /// In en, this message translates to:
  /// **'Key bar'**
  String get settingsKeyBar;

  /// No description provided for @settingsKeyBarCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 key} other{{count} keys}}'**
  String settingsKeyBarCount(int count);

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

  /// No description provided for @keybarSettingsConfigured.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 key configured} other{{count} keys configured}}'**
  String keybarSettingsConfigured(int count);

  /// No description provided for @keybarSettingsMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move macro up'**
  String get keybarSettingsMoveUp;

  /// No description provided for @keybarSettingsMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move macro down'**
  String get keybarSettingsMoveDown;

  /// No description provided for @keybarSettingsEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit macro'**
  String get keybarSettingsEdit;

  /// No description provided for @keybarSettingsDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete macro'**
  String get keybarSettingsDelete;

  /// No description provided for @keybarSettingsAdd.
  ///
  /// In en, this message translates to:
  /// **'Add Macro'**
  String get keybarSettingsAdd;

  /// No description provided for @keybarSettingsReset.
  ///
  /// In en, this message translates to:
  /// **'Reset Defaults'**
  String get keybarSettingsReset;

  /// No description provided for @keybarSettingsAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Add Key Bar Macro'**
  String get keybarSettingsAddTitle;

  /// No description provided for @keybarSettingsEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Key Bar Macro'**
  String get keybarSettingsEditTitle;

  /// No description provided for @keybarSettingsLabel.
  ///
  /// In en, this message translates to:
  /// **'Keycap Label'**
  String get keybarSettingsLabel;

  /// No description provided for @keybarSettingsLabelHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. yes, ^C, /new'**
  String get keybarSettingsLabelHint;

  /// No description provided for @keybarSettingsLabelRequired.
  ///
  /// In en, this message translates to:
  /// **'Label required'**
  String get keybarSettingsLabelRequired;

  /// No description provided for @keybarSettingsSendText.
  ///
  /// In en, this message translates to:
  /// **'Text to Send (optional)'**
  String get keybarSettingsSendText;

  /// No description provided for @keybarSettingsSendTextHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. yes'**
  String get keybarSettingsSendTextHint;

  /// No description provided for @keybarSettingsKeyTokens.
  ///
  /// In en, this message translates to:
  /// **'Key Tokens (comma-separated)'**
  String get keybarSettingsKeyTokens;

  /// No description provided for @keybarSettingsKeyTokensHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. ctrl+c or enter'**
  String get keybarSettingsKeyTokensHint;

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

  /// No description provided for @profileCredential.
  ///
  /// In en, this message translates to:
  /// **'SSH credential'**
  String get profileCredential;

  /// No description provided for @profileAskEachTime.
  ///
  /// In en, this message translates to:
  /// **'Ask each time (password / MFA)'**
  String get profileAskEachTime;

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
