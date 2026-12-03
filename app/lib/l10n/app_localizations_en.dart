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
}
