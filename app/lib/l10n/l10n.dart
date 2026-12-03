import 'package:material_ui/material_ui.dart';

import 'app_localizations.dart';

export 'app_localizations.dart';

final AppLocalizations _english = lookupAppLocalizations(const Locale('en'));

extension AppLocalizationsContext on BuildContext {
  /// UI strings for the current locale. Widgets mounted without the app's
  /// delegates (for example in isolated widget tests) get English.
  AppLocalizations get l10n => AppLocalizations.of(this) ?? _english;
}

/// Delegates for [MaterialApp.localizationsDelegates].
const List<LocalizationsDelegate<dynamic>> anywhereLocalizationsDelegates =
    <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ];

/// Maps the stored `locale` preference (`''` follows the device) onto
/// [MaterialApp.locale].
Locale? localeForPreference(String code) =>
    code.isEmpty ? null : Locale(code);
