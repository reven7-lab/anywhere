import '../../bridge/types.dart';

/// Splits a simple shell command string into argv tokens respecting quotes.
List<String> splitCommandArgv(String input) {
  final result = <String>[];
  final buffer = StringBuffer();
  String? quote;
  var escaping = false;
  var hasToken = false;
  for (final rune in input.runes) {
    final ch = String.fromCharCode(rune);
    if (escaping) {
      buffer.write(ch);
      escaping = false;
      hasToken = true;
      continue;
    }
    if (ch == r'\' && quote != "'") {
      escaping = true;
      hasToken = true;
      continue;
    }
    if (quote != null) {
      if (ch == quote) {
        quote = null;
      } else {
        buffer.write(ch);
      }
      continue;
    }
    if (ch == '"' || ch == "'") {
      quote = ch;
      hasToken = true;
      continue;
    }
    if (ch.trim().isEmpty) {
      if (hasToken) {
        result.add(buffer.toString());
        buffer.clear();
        hasToken = false;
      }
      continue;
    }
    buffer.write(ch);
    hasToken = true;
  }
  if (escaping) {
    buffer.write(r'\');
  }
  if (hasToken) {
    result.add(buffer.toString());
  }
  return result;
}

/// Extra launch arguments configured for [agentKey], empty when the user never set any.
String agentLaunchArgsFor(FfiUserPreferences? prefs, String agentKey) {
  if (prefs == null) return '';
  final normalized = agentKey.trim().toLowerCase();
  for (final entry in prefs.agentLaunchArgs) {
    if (entry.key.trim().toLowerCase() == normalized) return entry.args.trim();
  }
  return '';
}

/// The agent's bundled launch argv with the configured extra arguments appended.
List<String> agentLaunchArgv({
  required List<String> run,
  required String extraArgs,
}) {
  final base = run.isEmpty ? const <String>[] : run;
  return <String>[...base, ...splitCommandArgv(extraArgs)];
}
