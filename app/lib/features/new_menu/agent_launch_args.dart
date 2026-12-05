import '../../bridge/types.dart';

/// Splits a simple shell command string into argv tokens respecting quotes.
List<String> splitCommandArgv(String input) {
  final result = <String>[];
  final buffer = StringBuffer();
  String? quote;
  var escaping = false;
  for (final rune in input.runes) {
    final ch = String.fromCharCode(rune);
    if (escaping) {
      buffer.write(ch);
      escaping = false;
      continue;
    }
    if (ch == r'\' && quote != "'") {
      escaping = true;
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
      continue;
    }
    if (ch.trim().isEmpty) {
      if (buffer.isNotEmpty) {
        result.add(buffer.toString());
        buffer.clear();
      }
      continue;
    }
    buffer.write(ch);
  }
  if (buffer.isNotEmpty) {
    result.add(buffer.toString());
  }
  return result;
}

/// Extra launch arguments configured for [agentKey], empty when the user never set any.
String agentLaunchArgsFor(FfiUserPreferences? prefs, String agentKey) {
  if (prefs == null) return '';
  for (final entry in prefs.agentLaunchArgs) {
    if (entry.key == agentKey) return entry.args.trim();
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
