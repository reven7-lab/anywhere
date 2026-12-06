import 'package:flutter/widgets.dart' show Locale;

import '../bridge/types.dart';
import '../l10n/l10n.dart';

/// Callback to open a live Terminal view for `(machineId, terminalAddr, paneId)`.
typedef OpenTerminalCallback = void Function(
  String machineId,
  String terminalAddr,
  String? paneId,
);

/// Joined view of an SSH Profile and its live runtime status for a single Machine ID.
class JoinedMachineEntry {
  const JoinedMachineEntry({
    required this.id,
    this.profile,
    this.status,
  });

  final String id;
  final FfiSshProfileRecord? profile;
  final FfiMachineStatus? status;

  String get displayName => profile?.name ?? status?.name ?? id;

  FfiMachineConnectionState get state =>
      status?.state ?? FfiMachineConnectionState.disconnected;
}

/// Unions persisted [profiles] and live runtime [statuses] by Machine ID.
List<JoinedMachineEntry> joinMachinesAndProfiles({
  required Iterable<FfiSshProfileRecord> profiles,
  required Iterable<FfiMachineStatus> statuses,
  bool profilesFirst = true,
}) {
  final profileById = <String, FfiSshProfileRecord>{
    for (final p in profiles) p.id: p,
  };
  final runtimeById = <String, FfiMachineStatus>{
    for (final m in statuses) m.machineId: m,
  };
  final orderedIds = profilesFirst
      ? <String>{...profileById.keys, ...runtimeById.keys}
      : <String>{...runtimeById.keys, ...profileById.keys};
  return orderedIds
      .map(
        (id) => JoinedMachineEntry(
          id: id,
          profile: profileById[id],
          status: runtimeById[id],
        ),
      )
      .toList(growable: false);
}

/// Resolved navigation context for a specific Terminal or Pane inside [FfiAppSnapshot].
class ResolvedPaneContext {
  const ResolvedPaneContext({
    required this.space,
    required this.tab,
    required this.pane,
  });

  final FfiSpaceSnapshot space;
  final FfiTabSnapshot tab;
  final FfiPaneSnapshot pane;
}

/// Inbox items keyed by pane id, for naming panes after their agent.
Map<String, FfiInboxItem> inboxItemsByPane(FfiAppSnapshot? snapshot) {
  final inbox = snapshot?.inboxPriority;
  return <String, FfiInboxItem>{
    if (inbox != null) ...<String, FfiInboxItem>{
      for (final item in inbox.pinned) item.paneId: item,
      for (final section in inbox.sections)
        for (final item in section.items) item.paneId: item,
    },
  };
}

bool paneNeedsAttention(FfiPaneSnapshot pane) =>
    pane.status == 'blocked' || pane.status == 'error';

bool isShellPaneName(String? name) {
  final lower = (name ?? '').trim().toLowerCase();
  return lower == 'zsh' ||
      lower == 'bash' ||
      lower == 'sh' ||
      lower == 'fish' ||
      lower == 'shell' ||
      lower == 'terminal';
}

ResolvedPaneContext? resolvePaneById(FfiAppSnapshot? snapshot, String? paneId) {
  if (snapshot == null || paneId == null) return null;
  for (final space in snapshot.spaces) {
    for (final tab in space.tabs) {
      for (final pane in tab.panes) {
        if (pane.id == paneId) {
          return ResolvedPaneContext(space: space, tab: tab, pane: pane);
        }
      }
    }
  }
  return null;
}

ResolvedPaneContext? resolvePaneByTerminal(
  FfiAppSnapshot? snapshot,
  String machineId,
  String terminalAddr,
) {
  if (snapshot == null) return null;
  final qualified = '$machineId/$terminalAddr';
  for (final space in snapshot.spaces) {
    if (space.machineId != machineId) continue;
    for (final tab in space.tabs) {
      for (final pane in tab.panes) {
        if (pane.terminalAddr == terminalAddr ||
            pane.qualifiedTerminal == qualified) {
          return ResolvedPaneContext(space: space, tab: tab, pane: pane);
        }
      }
    }
  }
  return null;
}

FfiSpaceSnapshot? resolveSpaceById(FfiAppSnapshot? snapshot, String? spaceId) {
  if (snapshot == null || spaceId == null) return null;
  for (final space in snapshot.spaces) {
    if (space.id == spaceId) return space;
  }
  return null;
}

FfiSpaceSnapshot? resolveActiveSpace(FfiAppSnapshot? snapshot) {
  if (snapshot == null || snapshot.spaces.isEmpty) return null;
  return resolveSpaceById(snapshot, snapshot.activeSpaceId) ??
      snapshot.spaces.first;
}

ResolvedPaneContext? resolveActivePane(FfiAppSnapshot? snapshot) {
  if (snapshot == null) return null;
  final direct = resolvePaneById(snapshot, snapshot.focusedPaneId);
  if (direct != null) return direct;
  if (snapshot.focusedTerminal != null) {
    final idx = snapshot.focusedTerminal!.indexOf('/');
    if (idx > 0) {
      final byTerm = resolvePaneByTerminal(
        snapshot,
        snapshot.focusedTerminal!.substring(0, idx),
        snapshot.focusedTerminal!.substring(idx + 1),
      );
      if (byTerm != null) return byTerm;
    }
  }
  for (final space in snapshot.spaces) {
    final tab = space.tabs.where((t) => t.id == space.activeTab).firstOrNull ??
        space.tabs.firstOrNull;
    if (tab == null) continue;
    final pane = tab.panes.where((p) => p.id == tab.focusedPane).firstOrNull ??
        tab.panes.firstOrNull;
    if (pane != null) {
      return ResolvedPaneContext(space: space, tab: tab, pane: pane);
    }
  }
  return null;
}

int spaceAttentionCount(FfiSpaceSnapshot space) {
  var count = 0;
  for (final tab in space.tabs) {
    for (final pane in tab.panes) {
      if (paneNeedsAttention(pane)) count++;
    }
  }
  return count;
}

bool spaceIsWorking(FfiSpaceSnapshot space) {
  return space.tabs.any(
    (t) => t.status == 'working' || t.panes.any((p) => p.status == 'working'),
  );
}

/// Formats relative elapsed time using compact tabular labels in the
/// language of [l10n] (English when omitted).
String formatRelativeAge(
  BigInt sinceMs, {
  int? nowMs,
  AppLocalizations? l10n,
}) {
  final t = l10n ?? lookupAppLocalizations(const Locale('en'));
  final reference = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  final since = sinceMs.toInt();
  if (since <= 0) return t.ageNow;
  final diffMs = reference - since;
  if (diffMs < 15000) return t.ageNow;
  final seconds = diffMs ~/ 1000;
  if (seconds < 60) return t.ageSeconds(seconds);
  final minutes = seconds ~/ 60;
  if (minutes < 60) return t.ageMinutes(minutes);
  final hours = minutes ~/ 60;
  if (hours < 24) return t.ageHours(hours);
  final days = hours ~/ 24;
  if (days < 30) return t.ageDays(days);
  return t.ageMonths(days ~/ 30);
}

final RegExp _digitsOnlyRe = RegExp(r'^\d+$');
final RegExp _autoTerminalNameRe = RegExp(r'^t\d+$', caseSensitive: false);

/// Resolves a readable label for a Tab inside a Space card: preserves named
/// tabs while surfacing the underlying pane/program label for auto-numbered
/// single-pane tabs (e.g. `"1"` -> `"pi-agent"`).
String spaceTabDisplayLabel(
  FfiTabSnapshot tab, {
  Map<String, FfiInboxItem> inboxByPane = const <String, FfiInboxItem>{},
}) {
  final rawName = tab.name.trim();
  final isAutoNumeric = !tab.named && _digitsOnlyRe.hasMatch(rawName);
  if (rawName.isNotEmpty && !isAutoNumeric) {
    return rawName;
  }
  if (tab.panes.length == 1) {
    final pane = tab.panes.first;
    final resolved = paneDisplayLabel(pane, inboxByPane[pane.id]);
    if (resolved.isNotEmpty) return resolved;
  }
  return rawName.isNotEmpty ? 'Tab $rawName' : 'Terminal';
}

String paneDisplayLabel(FfiPaneSnapshot pane, FfiInboxItem? inbox) {
  final name = pane.name?.trim() ?? '';
  if (name.isNotEmpty && !_autoTerminalNameRe.hasMatch(name)) {
    return name;
  }
  final program = inbox?.program.name.trim() ?? '';
  if (program.isNotEmpty) {
    return program;
  }
  if (name.isNotEmpty) return name;
  final addr = pane.terminalAddr?.trim() ?? '';
  return addr.isNotEmpty ? addr : 'shell';
}

/// Resolves a Machine's user-facing display name from [machines], falling back
/// to [machineId] when no non-blank name is registered.
String machineDisplayNameFromList(
  Iterable<FfiMachineStatus> machines,
  String machineId,
) {
  for (final m in machines) {
    if (m.machineId == machineId) {
      final trimmed = m.name.trim();
      if (trimmed.isNotEmpty) return trimmed;
      break;
    }
  }
  return machineId;
}

/// Whether [state] represents an in-flight connection/handshake phase.
bool isMachineConnecting(FfiMachineConnectionState state) => switch (state) {
  FfiMachineConnectionState.connectingJump ||
  FfiMachineConnectionState.connectingTarget ||
  FfiMachineConnectionState.authenticating ||
  FfiMachineConnectionState.handshaking => true,
  _ => false,
};

/// Looks up the runtime [FfiMachineStatus] for [machineId] inside [snapshot].
FfiMachineStatus? resolveMachineStatus(
  FfiAppSnapshot? snapshot,
  String machineId,
) {
  final machines = snapshot?.machines;
  if (machines == null) return null;
  for (final m in machines) {
    if (m.machineId == machineId) return m;
  }
  return null;
}

/// Resolves a Machine's user-facing display name from [snapshot], falling back
/// to [machineId].
String machineDisplayName(FfiAppSnapshot? snapshot, String machineId) {
  final machines = snapshot?.machines;
  if (machines == null || machines.isEmpty) return machineId;
  return machineDisplayNameFromList(machines, machineId);
}
