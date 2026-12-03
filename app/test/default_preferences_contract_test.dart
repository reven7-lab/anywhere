import 'dart:io';

import 'package:anywhere/bridge/types.dart';
import 'package:anywhere/core/default_preferences.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:flutter_test/flutter_test.dart';

String _loadRustStoreSource() {
  for (final candidate in const <String>[
    '../rust/crates/anywhere-core/src/store.rs',
    'rust/crates/anywhere-core/src/store.rs',
  ]) {
    final file = File(candidate);
    if (file.existsSync()) {
      return file.readAsStringSync();
    }
  }
  fail('Could not locate rust/crates/anywhere-core/src/store.rs');
}

String _extractUserPreferencesDefaultBlock(String rustSource) {
  final start = rustSource.indexOf('impl Default for UserPreferences');
  expect(start, greaterThanOrEqualTo(0));
  final openBrace = rustSource.indexOf('{', start);
  expect(openBrace, greaterThan(start));

  var depth = 0;
  for (var i = openBrace; i < rustSource.length; i++) {
    final ch = rustSource[i];
    if (ch == '{') {
      depth++;
    } else if (ch == '}') {
      depth--;
      if (depth == 0) {
        return rustSource.substring(start, i + 1);
      }
    }
  }
  fail('Unbalanced braces in impl Default for UserPreferences');
}

String _matchGroup(String block, RegExp pattern, String fieldName) {
  final match = pattern.firstMatch(block);
  expect(match, isNotNull, reason: 'Missing field $fieldName in Rust defaults');
  return match!.group(1)!;
}

void main() {
  test('defaultUserPreferences matches Rust UserPreferences::default field-for-field', () {
    final block = _extractUserPreferencesDefaultBlock(_loadRustStoreSource());
    final prefs = defaultUserPreferences();

    final rustThemePreset = _matchGroup(
      block,
      RegExp(r'theme_preset:\s*ThemePreset::(\w+)'),
      'theme_preset',
    );
    expect(prefs.themePreset.name.toLowerCase(), rustThemePreset.toLowerCase());

    expect(
      prefs.ghosttyScheme,
      _matchGroup(block, RegExp(r'ghostty_scheme:\s*"([^"]+)"'), 'ghostty_scheme'),
    );
    expect(
      prefs.fontFamily,
      _matchGroup(block, RegExp(r'font_family:\s*"([^"]+)"'), 'font_family'),
    );
    expect(
      prefs.fontSize,
      double.parse(
        _matchGroup(block, RegExp(r'font_size:\s*([0-9.]+)'), 'font_size'),
      ),
    );
    expect(
      prefs.ligatures,
      _matchGroup(block, RegExp(r'ligatures:\s*(true|false)'), 'ligatures') ==
          'true',
    );
    expect(
      prefs.highContrast,
      _matchGroup(
            block,
            RegExp(r'high_contrast:\s*(true|false)'),
            'high_contrast',
          ) ==
          'true',
    );
    expect(
      prefs.scrollSpeed,
      double.parse(
        _matchGroup(block, RegExp(r'scroll_speed:\s*([0-9.]+)'), 'scroll_speed'),
      ),
    );
    expect(
      prefs.alertSoundEnabled,
      _matchGroup(
            block,
            RegExp(r'alert_sound_enabled:\s*(true|false)'),
            'alert_sound_enabled',
          ) ==
          'true',
    );
    expect(
      prefs.alertMuted,
      _matchGroup(
            block,
            RegExp(r'alert_muted:\s*(true|false)'),
            'alert_muted',
          ) ==
          'true',
    );

    final rustVoiceEngine = _matchGroup(
      block,
      RegExp(r'voice_engine:\s*VoiceEngine::(\w+)'),
      'voice_engine',
    );
    expect(prefs.voiceEngine.name.toLowerCase(), rustVoiceEngine.toLowerCase());

    expect(
      prefs.voiceOfflineWifiOnly,
      _matchGroup(
            block,
            RegExp(r'voice_offline_wifi_only:\s*(true|false)'),
            'voice_offline_wifi_only',
          ) ==
          'true',
    );
    expect(
      prefs.defaultWorktreeDir,
      _matchGroup(
        block,
        RegExp(r'default_worktree_dir:\s*"([^"]+)"'),
        'default_worktree_dir',
      ),
    );
    expect(
      prefs.demoMode,
      _matchGroup(block, RegExp(r'demo_mode:\s*(true|false)'), 'demo_mode') ==
          'true',
    );

    final macroMatches = RegExp(
      r'KeyBarMacro\s*\{[^}]*label:\s*"([^"]+)"\.into\(\)[^}]*send_text:\s*(None|Some\("([^"]+)"\.into\(\)\))[^}]*keys:\s*vec!\[([^\]]*)\]',
      dotAll: true,
    ).allMatches(block).toList(growable: false);
    expect(macroMatches, isNotEmpty);

    final dartMacros = defaultKeyBarMacros();
    expect(prefs.keyBarMacros, dartMacros);
    expect(
      _matchGroup(block, RegExp(r'locale:\s*String::new\(\)()'), 'locale'),
      prefs.locale,
    );
    expect(dartMacros, hasLength(macroMatches.length));

    for (var i = 0; i < macroMatches.length; i++) {
      final m = macroMatches[i];
      final expectedLabel = m.group(1)!;
      final expectedSendText = m.group(2) == 'None' ? null : m.group(3);
      final expectedKeys = RegExp(r'"([^"]+)"')
          .allMatches(m.group(4)!)
          .map((k) => k.group(1)!)
          .toList(growable: false);

      expect(dartMacros[i].label, expectedLabel);
      expect(dartMacros[i].sendText, expectedSendText);
      expect(dartMacros[i].keys, expectedKeys);
    }
  });

  test('GhosttyTerminalPalette.toFfiTerminalTheme always emits a valid 256-color palette', () {
    for (final preset in AnywhereThemePreset.values) {
      final tokens = AnywhereTokens.forPreset(preset);
      final palette = GhosttyTerminalPalette.forThemeTokens(tokens, preset);
      final ffiTheme = palette.toFfiTerminalTheme();
      expect(ffiTheme.palette, isNotNull);
      expect(ffiTheme.palette!, hasLength(256));
      expect(ffiTheme.palette![16], const FfiRgb(r: 0, g: 0, b: 0));
      expect(ffiTheme.palette![231], const FfiRgb(r: 255, g: 255, b: 255));
      expect(ffiTheme.palette![232], const FfiRgb(r: 8, g: 8, b: 8));
      expect(ffiTheme.palette![255], const FfiRgb(r: 238, g: 238, b: 238));
    }
    for (final scheme in GhosttyTerminalPalette.builtInSchemes) {
      expect(scheme.toFfiTerminalTheme().palette, hasLength(256));
    }
  });
}
