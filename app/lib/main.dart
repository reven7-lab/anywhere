import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/anywhere_client.dart';
import 'core/frb_anywhere_client.dart';
import 'features/shell/anywhere_shell.dart';
import 'features/shell/connection_prompts.dart';
import 'l10n/l10n.dart';
import 'theme/anywhere_theme.dart';
import 'theme/instrument_spinner.dart';

const MethodChannel _appPathsChannel = MethodChannel('dev.anywhere/app_paths');

Future<String> resolveAnywhereDatabasePath() async {
  try {
    final filesDir = await _appPathsChannel.invokeMethod<String>('getFilesDir');
    if (filesDir != null && filesDir.isNotEmpty) {
      return '$filesDir/anywhere.db';
    }
  } on MissingPluginException {
    // Non-Android / test environment falls back to system temp directory.
  } on PlatformException {
    // Fall back safely when platform channel is unavailable.
  }
  return '${Directory.systemTemp.path}/anywhere.db';
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const AnywhereApp());
}

class AnywhereApp extends StatefulWidget {
  const AnywhereApp({
    super.key,
    this.preset = AnywhereThemePreset.graphite,
    this.controller,
    this.clientFactory,
    this.platformFactory,
    this.databasePathResolver,
  });

  final AnywhereThemePreset preset;
  final AnywhereController? controller;
  final AnywhereClient Function()? clientFactory;
  final PlatformServices Function()? platformFactory;
  final Future<String> Function()? databasePathResolver;

  @override
  State<AnywhereApp> createState() => _AnywhereAppState();
}

class _AnywhereAppState extends State<AnywhereApp> {
  late final AnywhereController _controller;
  late final bool _ownsController;

  bool _initializing = false;
  String? _initError;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      final client = widget.clientFactory?.call() ?? FrbAnywhereClient();
      final platform = widget.platformFactory?.call() ?? PlatformServices.live();
      _controller = AnywhereController(client: client, platform: platform);
      _ownsController = true;
    }
    if (_ownsController && !_controller.isInitialized) {
      unawaited(_bootstrap());
    }
  }

  Future<void> _bootstrap() async {
    setState(() {
      _initializing = true;
      _initError = null;
    });
    try {
      final resolver =
          widget.databasePathResolver ?? resolveAnywhereDatabasePath;
      final dbPath = await resolver();
      await _controller.initialize(dbPath: dbPath);
      if (mounted) {
        setState(() {
          _initializing = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _initializing = false;
          _initError = error.toString();
        });
      }
    }
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
      unawaited(_controller.shutdown().whenComplete(_controller.platform.dispose));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        _controller.themePresetListenable,
        _controller.localeListenable,
      ]),
      builder: (context, _) {
        final preference = _controller.themePresetListenable.value;
        final mode = _controller.snapshot != null
            ? themeModeFor(preference)
            : (widget.preset == AnywhereThemePreset.paper
                  ? ThemeMode.light
                  : ThemeMode.dark);
        return MaterialApp(
          title: 'anywhere',
          debugShowCheckedModeBanner: false,
          theme: buildAnywhereTheme(AnywhereThemePreset.paper),
          darkTheme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          themeMode: mode,
          locale: localeForPreference(_controller.localeListenable.value),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: anywhereLocalizationsDelegates,
          builder: (context, child) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
                statusBarIconBrightness:
                    isDark ? Brightness.light : Brightness.dark,
                systemNavigationBarIconBrightness:
                    isDark ? Brightness.light : Brightness.dark,
                statusBarBrightness:
                    isDark ? Brightness.dark : Brightness.light,
              ),
              child: ConnectionPrompts(controller: _controller, child: child!),
            );
          },
          home: Builder(
            builder: (context) => _buildHome(context, AnywhereTokens.of(context)),
          ),
        );
      },
    );
  }

  Widget _buildHome(BuildContext context, AnywhereTokens tokens) {
    if (_initError != null) {
      return Scaffold(
        backgroundColor: tokens.bgCanvas,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      context.l10n.appStartFailed,
                      style: AnywhereTypography.cardPrimary(tokens),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _initError!,
                      style: AnywhereTypography.microMeta(tokens),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => unawaited(_bootstrap()),
                      child: Text(context.l10n.commonRetry),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (_initializing && _controller.snapshot == null) {
      return Scaffold(
        backgroundColor: tokens.bgCanvas,
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  'anywhere',
                  style: AnywhereTypography.screenTitle(tokens),
                ),
                const SizedBox(height: 16),
                InstrumentSpinner(
                  size: 24,
                  color: tokens.signalDone,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return AnywhereShell(controller: _controller);
  }
}
