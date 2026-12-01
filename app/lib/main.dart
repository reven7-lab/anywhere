import 'package:material_ui/material_ui.dart';

import 'theme/anywhere_theme.dart';

void main() {
  runApp(const AnywhereApp());
}

class AnywhereApp extends StatelessWidget {
  const AnywhereApp({super.key, this.preset = AnywhereThemePreset.graphite});

  final AnywhereThemePreset preset;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'anywhere',
      debugShowCheckedModeBanner: false,
      theme: buildAnywhereTheme(preset),
      home: const _BootstrapShell(),
    );
  }
}

class _BootstrapShell extends StatelessWidget {
  const _BootstrapShell();

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Scaffold(
      backgroundColor: tokens.bgCanvas,
      body: SafeArea(
        child: Center(
          child: Text(
            'anywhere',
            style: TextStyle(
              color: tokens.fgPrimary,
              fontSize: 26,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.65,
            ),
          ),
        ),
      ),
    );
  }
}
