import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/anywhere_client.dart';
import 'core/app_routes.dart';
import 'core/frb_anywhere_client.dart';
import 'features/extended_delegates.dart';
import 'features/shell/anywhere_shell.dart';
import 'theme/anywhere_theme.dart';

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
  final GlobalKey<AnywhereShellState> _shellKey =
      GlobalKey<AnywhereShellState>();
  late final AnywhereController _controller;
  late final bool _ownsController;
  late final AnywhereExtendedDelegates _delegates;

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
    _delegates = createAnywhereExtendedDelegates(
      controller: _controller,
      onOpenTerminalView: () => _shellKey.currentState?.openActiveTerminal(),
    );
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
      unawaited(_controller.shutdown());
      _controller.dispose();
    }
    super.dispose();
  }

  AnywhereThemePreset _activePreset() {
    final ffiPreset = _controller.snapshot?.preferences.themePreset;
    if (ffiPreset != null) {
      return AnywhereThemePresetMapping.fromFfi(ffiPreset);
    }
    return widget.preset;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final preset = _activePreset();
        final theme = buildAnywhereTheme(preset);
        final tokens = AnywhereTokens.forPreset(preset);
        final isDark = preset != AnywhereThemePreset.paper;

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
            statusBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
            systemNavigationBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
            statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          ),
          child: MaterialApp(
            title: 'anywhere',
            debugShowCheckedModeBanner: false,
            theme: theme,
            home: _buildHome(tokens),
          ),
        );
      },
    );
  }

  Widget _buildHome(AnywhereTokens tokens) {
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
                      'Unable to start anywhere core',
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
                      child: const Text('Retry'),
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
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: tokens.signalDone,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return AnywhereShell(
      key: _shellKey,
      controller: _controller,
      delegates: _delegates,
    );
  }
}
