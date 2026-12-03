import 'package:flutter/services.dart';

import '../../core/anywhere_client.dart';
import '../new_menu/remote_directory_picker_sheet.dart';

/// Where a `/` or `$` command suggestion came from.
enum ComposeCommandSource {
  project,
  custom,
  skill,
  builtin,
}

/// A single `/` slash command or `$` skill/sub-command candidate in Compose.
class ComposeCommandSuggestion {
  const ComposeCommandSuggestion({
    required this.prefix,
    required this.name,
    required this.source,
    this.description,
  });

  final String prefix;
  final String name;
  final ComposeCommandSource source;
  final String? description;

  String get insertText => '$prefix$name';
}

/// Active `/` or `$` token under the Compose cursor.
class CommandTrigger {
  const CommandTrigger({
    required this.prefix,
    required this.query,
    required this.replaceStart,
    required this.replaceEnd,
  });

  final String prefix;
  final String query;
  final int replaceStart;
  final int replaceEnd;
}

bool _isWhitespace(String ch) =>
    ch == ' ' || ch == '\n' || ch == '\r' || ch == '\t';

/// Detects an active `/` or `$` command token ending at [cursorOffset].
///
/// Triggers only when `/` or `$` starts the text or immediately follows
/// whitespace, and skips tokens containing another `/` (file paths or URLs).
CommandTrigger? detectCommandTrigger(String text, int cursorOffset) {
  if (cursorOffset <= 0 || cursorOffset > text.length) return null;
  var start = cursorOffset;
  while (start > 0 && !_isWhitespace(text[start - 1])) {
    start--;
  }
  if (start >= cursorOffset) return null;
  final prefix = text[start];
  if (prefix != '/' && prefix != r'$') return null;

  final query = text.substring(start + 1, cursorOffset);
  if (prefix == '/' && query.contains('/')) return null;
  if (query.contains(r'$')) return null;

  return CommandTrigger(
    prefix: prefix,
    query: query,
    replaceStart: start,
    replaceEnd: cursorOffset,
  );
}

int _matchScore(String nameLower, String queryLower) {
  if (queryLower.isEmpty) return 1;
  if (nameLower == queryLower) return 4;
  if (nameLower.startsWith(queryLower)) return 3;
  if (nameLower.contains(queryLower)) return 2;
  var qi = 0;
  for (var i = 0; i < nameLower.length && qi < queryLower.length; i++) {
    if (nameLower.codeUnitAt(i) == queryLower.codeUnitAt(qi)) qi++;
  }
  return qi == queryLower.length ? 1 : 0;
}

int _sourceRank(ComposeCommandSource source) => switch (source) {
  ComposeCommandSource.project => 0,
  ComposeCommandSource.custom => 1,
  ComposeCommandSource.skill => 2,
  ComposeCommandSource.builtin => 3,
};

/// Filters and ranks [all] candidates against [trigger].
List<ComposeCommandSuggestion> filterCommandSuggestions(
  List<ComposeCommandSuggestion> all,
  CommandTrigger trigger, {
  int limit = 24,
}) {
  final q = trigger.query.toLowerCase();
  final scored = <({ComposeCommandSuggestion item, int score})>[];
  for (final item in all) {
    if (item.prefix != trigger.prefix) continue;
    final score = _matchScore(item.name.toLowerCase(), q);
    if (score > 0) {
      scored.add((item: item, score: score));
    }
  }
  scored.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    final bySource =
        _sourceRank(a.item.source).compareTo(_sourceRank(b.item.source));
    if (bySource != 0) return bySource;
    return a.item.name.toLowerCase().compareTo(b.item.name.toLowerCase());
  });
  return scored.take(limit).map((e) => e.item).toList(growable: false);
}

/// Replaces [trigger] inside [current] with [item] plus a trailing space,
/// preserving surrounding text and placing the caret right after the space.
TextEditingValue applyCommandSuggestion(
  TextEditingValue current,
  CommandTrigger trigger,
  ComposeCommandSuggestion item,
) {
  final before = current.text.substring(0, trigger.replaceStart);
  final after = current.text.substring(trigger.replaceEnd);
  final hasTrailingSpace = after.startsWith(' ');
  final inserted = hasTrailingSpace ? item.insertText : '${item.insertText} ';
  final nextText = '$before$inserted$after';
  final nextOffset =
      before.length + item.insertText.length + 1;
  return TextEditingValue(
    text: nextText,
    selection: TextSelection.collapsed(
      offset: nextOffset.clamp(0, nextText.length),
    ),
  );
}

/// Resolves a canonical agent key (`codex`, `pi`, `claude`, etc.) from a
/// terminal's program key or pane label.
String normalizeAgentKey(String? programKey, String? paneName) {
  final raw = (programKey != null && programKey.trim().isNotEmpty)
      ? programKey.trim().toLowerCase()
      : (paneName ?? '').trim().toLowerCase();
  if (raw.contains('codex')) return 'codex';
  if (raw == 'pi' || raw.startsWith('pi-') || raw.contains('pi agent')) {
    return 'pi';
  }
  if (raw.contains('claude')) return 'claude';
  if (raw.contains('opencode')) return 'opencode';
  if (raw.contains('gemini')) return 'gemini';
  if (raw.contains('cursor')) return 'cursor';
  if (raw.contains('copilot')) return 'copilot';
  if (raw.contains('amp')) return 'amp';
  return raw;
}

class _CachedCommandEntry {
  const _CachedCommandEntry({
    required this.syncedAt,
    required this.items,
  });

  final DateTime syncedAt;
  final List<ComposeCommandSuggestion> items;
}

/// Synchronizes and caches `/` and `$` command suggestions per
/// `(machineId, spaceFolder, agentKey)` using read-only remote directory scans.
class ComposeCommandCatalog {
  ComposeCommandCatalog({
    this.cacheTtl = const Duration(seconds: 60),
  });

  static final ComposeCommandCatalog shared = ComposeCommandCatalog();

  final Duration cacheTtl;
  final Map<String, _CachedCommandEntry> _cache =
      <String, _CachedCommandEntry>{};
  final Map<String, Future<List<ComposeCommandSuggestion>>> _inFlight =
      <String, Future<List<ComposeCommandSuggestion>>>{};

  String _cacheKey(String machineId, String? spaceFolder, String agentKey) {
    final normFolder = spaceFolder == null || spaceFolder.trim().isEmpty
        ? ''
        : normalizeRemoteDirPath(spaceFolder);
    return '$machineId|$normFolder|$agentKey';
  }

  /// Returns the cached or built-in snapshot synchronously without waiting on I/O.
  List<ComposeCommandSuggestion> peek({
    required String machineId,
    String? spaceFolder,
    required String agentKey,
  }) {
    final key = _cacheKey(machineId, spaceFolder, agentKey);
    return _cache[key]?.items ?? _builtinSuggestionsFor(agentKey);
  }

  /// Synchronizes remote commands and skills with TTL caching and in-flight deduplication.
  Future<List<ComposeCommandSuggestion>> sync({
    required AnywhereClient client,
    required String machineId,
    String? spaceFolder,
    required String agentKey,
    bool forceRefresh = false,
  }) {
    final key = _cacheKey(machineId, spaceFolder, agentKey);
    final now = DateTime.now();
    final existing = _cache[key];
    if (!forceRefresh &&
        existing != null &&
        now.difference(existing.syncedAt) < cacheTtl) {
      return Future<List<ComposeCommandSuggestion>>.value(existing.items);
    }
    final pending = _inFlight[key];
    if (pending != null && !forceRefresh) return pending;

    final future = _fetchAndMerge(
      client: client,
      machineId: machineId,
      spaceFolder: spaceFolder,
      agentKey: agentKey,
    ).then((items) {
      _cache[key] = _CachedCommandEntry(syncedAt: DateTime.now(), items: items);
      return items;
    }).whenComplete(() {
      _inFlight.remove(key);
    });
    _inFlight[key] = future;
    return future;
  }

  Future<List<ComposeCommandSuggestion>> _fetchAndMerge({
    required AnywhereClient client,
    required String machineId,
    String? spaceFolder,
    required String agentKey,
  }) async {
    final folder = spaceFolder != null && spaceFolder.trim().isNotEmpty
        ? normalizeRemoteDirPath(spaceFolder)
        : null;

    final skillDirs = <({String path, ComposeCommandSource source})>[
      if (folder != null) ...<({String path, ComposeCommandSource source})>[
        (path: '$folder/.agents/skills', source: ComposeCommandSource.project),
        (path: '$folder/.codex/skills', source: ComposeCommandSource.project),
        (path: '$folder/.claude/skills', source: ComposeCommandSource.project),
        (path: '$folder/.pi/skills', source: ComposeCommandSource.project),
      ],
      (path: '~/.agents/skills', source: ComposeCommandSource.skill),
      (path: '~/.codex/skills', source: ComposeCommandSource.skill),
      (path: '~/.codex/skills/.system', source: ComposeCommandSource.skill),
      (path: '~/.pi/agent/skills', source: ComposeCommandSource.skill),
      (path: '~/.claude/skills', source: ComposeCommandSource.skill),
    ];

    final slashDirs = <({String path, ComposeCommandSource source})>[
      if (folder != null) ...<({String path, ComposeCommandSource source})>[
        (path: '$folder/.claude/commands', source: ComposeCommandSource.project),
        (path: '$folder/.codex/prompts', source: ComposeCommandSource.project),
        (path: '$folder/.pi/prompts', source: ComposeCommandSource.project),
      ],
      (path: '~/.claude/commands', source: ComposeCommandSource.custom),
      (path: '~/.codex/prompts', source: ComposeCommandSource.custom),
      (path: '~/.pi/agent/prompts', source: ComposeCommandSource.custom),
    ];

    Future<List<FfiFileEntry>> safeList(String root) async {
      try {
        final listing = await client.listRemoteDirectory(
          machineId: machineId,
          root: root,
          relPath: '',
          totalSoFar: 0,
        );
        return listing.entries;
      } catch (_) {
        return const <FfiFileEntry>[];
      }
    }

    final skillResults = await Future.wait(
      skillDirs.map((d) => safeList(d.path)),
    );
    final slashResults = await Future.wait(
      slashDirs.map((d) => safeList(d.path)),
    );

    final byKey = <(String, String), ComposeCommandSuggestion>{};
    void put(ComposeCommandSuggestion item) {
      final k = (item.prefix, item.name.toLowerCase());
      final prev = byKey[k];
      if (prev == null || _sourceRank(item.source) < _sourceRank(prev.source)) {
        byKey[k] = item;
      }
    }

    for (final builtin in _builtinSuggestionsFor(agentKey)) {
      put(builtin);
    }

    for (var i = 0; i < slashDirs.length; i++) {
      final source = slashDirs[i].source;
      for (final entry in slashResults[i]) {
        if (entry.isDir || entry.name.startsWith('.')) continue;
        final lower = entry.name.toLowerCase();
        if (!lower.endsWith('.md')) continue;
        final stem = entry.name.substring(0, entry.name.length - 3).trim();
        if (stem.isEmpty) continue;
        put(
          ComposeCommandSuggestion(
            prefix: '/',
            name: stem,
            source: source,
          ),
        );
      }
    }

    for (var i = 0; i < skillDirs.length; i++) {
      final source = skillDirs[i].source;
      for (final entry in skillResults[i]) {
        if (!entry.isDir || entry.name.startsWith('.')) continue;
        final name = entry.name.trim();
        if (name.isEmpty) continue;
        // Skills are invokable via `$name` (Codex) and `/name` (Claude / Pi / OpenCode).
        put(
          ComposeCommandSuggestion(
            prefix: r'$',
            name: name,
            source: source,
          ),
        );
        put(
          ComposeCommandSuggestion(
            prefix: '/',
            name: name,
            source: source,
          ),
        );
      }
    }

    return byKey.values.toList(growable: false);
  }
}

List<ComposeCommandSuggestion> _builtinSuggestionsFor(String agentKey) {
  final raw = switch (agentKey) {
    'codex' => const <(String, String)>[
      ('model', 'Switch model or reasoning effort'),
      ('approvals', 'Change command approval mode'),
      ('permissions', 'Configure sandbox and approvals'),
      ('review', 'Review current changes'),
      ('compact', 'Summarize conversation context'),
      ('diff', 'Show current Git diff'),
      ('status', 'Show session status'),
      ('new', 'Start a new conversation'),
      ('resume', 'Resume a previous session'),
      ('fork', 'Fork current session'),
      ('undo', 'Undo last turn changes'),
      ('mention', 'Attach a file path'),
      ('mcp', 'Inspect configured MCP servers'),
      ('init', 'Create AGENTS.md for this repo'),
      ('help', 'List available commands'),
      ('quit', 'Exit Codex'),
    ],
    'pi' => const <(String, String)>[
      ('model', 'Switch active model'),
      ('thinking', 'Set reasoning level'),
      ('compact', 'Compact conversation history'),
      ('new', 'Start a new session'),
      ('resume', 'Resume an earlier session'),
      ('tree', 'Browse session branch tree'),
      ('fork', 'Fork from a previous turn'),
      ('session', 'Show session info'),
      ('name', 'Rename current session'),
      ('settings', 'Open settings'),
      ('reload', 'Reload skills and extensions'),
      ('export', 'Export session transcript'),
      ('copy', 'Copy last assistant reply'),
      ('help', 'Show available commands'),
      ('quit', 'Exit Pi'),
    ],
    'claude' => const <(String, String)>[
      ('help', 'Show available commands'),
      ('clear', 'Clear conversation history'),
      ('compact', 'Compact conversation context'),
      ('model', 'Switch active model'),
      ('plan', 'Toggle plan mode'),
      ('review', 'Review code changes'),
      ('status', 'Show session and account status'),
      ('cost', 'Show token usage and cost'),
      ('context', 'Inspect context usage'),
      ('memory', 'Edit CLAUDE.md memory'),
      ('permissions', 'Manage tool permissions'),
      ('mcp', 'Inspect MCP server status'),
      ('resume', 'Resume a previous conversation'),
      ('init', 'Initialize project CLAUDE.md'),
      ('doctor', 'Run diagnostics'),
      ('config', 'Open configuration'),
      ('export', 'Export conversation'),
      ('exit', 'Exit Claude Code'),
    ],
    _ => const <(String, String)>[
      ('help', 'Show available commands'),
      ('compact', 'Compact conversation context'),
      ('clear', 'Clear conversation history'),
      ('model', 'Switch active model'),
      ('review', 'Review code changes'),
      ('status', 'Show session status'),
      ('new', 'Start a new session'),
      ('init', 'Initialize project instructions'),
      ('exit', 'Exit current agent'),
    ],
  };

  return raw
      .map(
        (pair) => ComposeCommandSuggestion(
          prefix: '/',
          name: pair.$1,
          source: ComposeCommandSource.builtin,
          description: pair.$2,
        ),
      )
      .toList(growable: false);
}
