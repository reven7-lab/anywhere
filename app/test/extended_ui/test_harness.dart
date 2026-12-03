import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:material_ui/material_ui.dart';

export '../support/fake_anywhere_client.dart';

/// Wraps a widget under test in a reactive `MaterialApp` driven by `controller` theme preset.
Widget buildTestHost({
  required AnywhereController controller,
  required Widget child,
  bool disableAnimations = false,
  Size? mediaSize,
}) {
  return ValueListenableBuilder<FfiThemePreset>(
    valueListenable: controller.themePresetListenable,
    builder: (BuildContext context, FfiThemePreset preset, _) {
      Widget app = MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAnywhereTheme(AnywhereThemePreset.paper),
        darkTheme: buildAnywhereTheme(AnywhereThemePreset.graphite),
        themeMode: themeModeFor(preset),
        home: Scaffold(body: child),
      );
      if (disableAnimations || mediaSize != null) {
        app = MediaQuery(
          data: MediaQueryData(
            size: mediaSize ?? const Size(412, 915),
            disableAnimations: disableAnimations,
          ),
          child: app,
        );
      }
      return app;
    },
  );
}
