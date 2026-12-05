import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:anywhere/core/anywhere_client.dart';

/// Deterministic in-memory `AnywhereClient` for fast Flutter widget and controller tests
/// (requires zero native `.so` libraries).
class FakeAnywhereClient implements AnywhereClient {
  FakeAnywhereClient({bool startWithDemoData = false})
      : _demoMode = startWithDemoData {
    if (startWithDemoData) {
      _seedDemoWorkspace();
    }
  }

  static const String demoMachineId = 'demo-studio';

  final StreamController<FfiAppSnapshot> _snapshotCtrl =
      StreamController<FfiAppSnapshot>.broadcast();
  final StreamController<FfiTerminalFrame> _frameCtrl =
      StreamController<FfiTerminalFrame>.broadcast();
  final StreamController<FfiAlertEvent> _alertCtrl =
      StreamController<FfiAlertEvent>.broadcast();
  final StreamController<FfiHostKeyPrompt> _hostKeyCtrl =
      StreamController<FfiHostKeyPrompt>.broadcast();
  final StreamController<FfiAuthPrompt> _authCtrl =
      StreamController<FfiAuthPrompt>.broadcast();

  bool _demoMode;
  bool _idleCollapsed = false;
  FfiInboxSortMode _inboxSortMode = FfiInboxSortMode.priority;
  FfiAppLifecycleState _lifecycle = const FfiAppLifecycleState(
    kind: FfiLifecycleKind.foregroundActive,
  );
  FfiUserPreferences _preferences = defaultUserPreferences();

  final List<FfiJumpHostRecord> _jumpHosts = <FfiJumpHostRecord>[];
  final List<FfiEasyTierNetworkRecord> _easyTierNetworks =
      <FfiEasyTierNetworkRecord>[];
  final List<FfiSshProfileRecord> _sshProfiles = <FfiSshProfileRecord>[];
  final List<FfiSshCredentialMetaRecord> _credentialMeta =
      <FfiSshCredentialMetaRecord>[];
  final List<String> _knownHosts = <String>[];
  final Map<String, String> _drafts = <String, String>{};
  final Map<String, FfiAttachMode> _terminalModes = <String, FfiAttachMode>{};
  final Map<String, String> _selectedText = <String, String>{};
  final Map<String, String> _searchQueries = <String, String>{};
  final Set<String> _pinnedTerminals = <String>{};
  final Set<String> _unreadTerminals = <String>{'$demoMachineId/t2'};
  final Set<String> _settledTabs = <String>{};

  final List<FfiMachineStatus> _machines = <FfiMachineStatus>[];
  final List<FfiSpaceSnapshot> _spaces = <FfiSpaceSnapshot>[];
  final List<FfiRecentEntry> _recent = <FfiRecentEntry>[];

  String? _activeSpaceId;
  String? _activeTabId;
  String? _focusedPaneId;
  String? _focusedTerminal;
  String? _peekingTerminal;

  // Test observation hooks
  final List<FfiLifecycleInput> recordedLifecycleInputs = <FfiLifecycleInput>[];
  final List<bool> recordedNetworkOnline = <bool>[];
  final List<String> recordedSentTexts = <String>[];
  /// Whether each recorded send was forced past a blocked program.
  final List<bool> recordedSentForcedTexts = <bool>[];
  final List<List<String>> recordedSentKeys = <List<String>>[];
  final Map<String, FfiConnectCredentials?> recordedConnectCredentials =
      <String, FfiConnectCredentials?>{};
  final Map<String, FfiHostKeyDecision> resolvedHostKeys =
      <String, FfiHostKeyDecision>{};
  final Map<String, FfiAuthResponse> resolvedAuthPrompts =
      <String, FfiAuthResponse>{};
  final List<String> cancelledRemoteOps = <String>[];
  final List<FfiTerminalTheme> recordedTerminalThemes = <FfiTerminalTheme>[];
  final List<
      ({
        String machineId,
        String cwd,
        List<String> argv,
        String? name,
        String? spaceId,
      })> recordedLaunchedRuns = <({
    String machineId,
    String cwd,
    List<String> argv,
    String? name,
    String? spaceId,
  })>[];
  final List<({String machineId, String root, String message})>
      recordedCommits = <({String machineId, String root, String message})>[];
  final List<({String machineId, String worktreePath, bool force})>
      recordedWorktreeRemovals =
      <({String machineId, String worktreePath, bool force})>[];
  final List<({String machineId, String worktreePath, String? mainRepoPath})>
      recordedWorktreeOpens =
      <({String machineId, String worktreePath, String? mainRepoPath})>[];
  final List<
      ({
        String machineId,
        String repoFolder,
        String branch,
        String? baseRef,
        String? override,
      })> recordedWorktreeCreates = <({
    String machineId,
    String repoFolder,
    String branch,
    String? baseRef,
    String? override,
  })>[];
  final List<bool> recordedAgentsRefreshFlags = <bool>[];
  final List<String> recordedImportedJson = <String>[];
  int reopenRecentCalls = 0;

  Map<String, FfiDirectoryListing> directoryListingsByRelPath =
      <String, FfiDirectoryListing>{};
  Map<String, FfiDirectoryListing> directoryListingsByRoot =
      <String, FfiDirectoryListing>{};
  bool failUnmatchedDirectoryRoots = false;
  Map<String, FfiFilePreview> filePreviewsByPath = <String, FfiFilePreview>{};
  FfiRepoStatus? repoStatusOverride;
  FfiFileDiff? fileDiffOverride;
  List<FfiWorktreeInfo>? worktreesOverride;
  Map<String, FfiWorktreeRemovalCheck> removalChecksByPath =
      <String, FfiWorktreeRemovalCheck>{};
  FfiKnownAgentsBundle? agentsBundleOverride;
  FfiSshConfigImportResult? sshConfigImportOverride;
  List<FfiDiscoveredMachine> discoveredMachinesOverride =
      const <FfiDiscoveredMachine>[];
  List<FfiHostReadinessIssue> readinessIssuesOverride =
      const <FfiHostReadinessIssue>[];
  FfiCertificateInfo Function(String certOpenssh)? certInspectorOverride;
  bool verifyCertShouldFail = false;

  int _nextId = 100;

  // ---- Test Event Injection Helpers ----

  void emitHostKeyPrompt(FfiHostKeyPrompt prompt) {
    if (!_hostKeyCtrl.isClosed) _hostKeyCtrl.add(prompt);
  }

  void emitAuthPrompt(FfiAuthPrompt prompt) {
    if (!_authCtrl.isClosed) _authCtrl.add(prompt);
  }

  void emitAlert(FfiAlertEvent alert) {
    if (!_alertCtrl.isClosed) _alertCtrl.add(alert);
  }

  void emitTerminalFrame(FfiTerminalFrame frame) {
    if (!_frameCtrl.isClosed) _frameCtrl.add(frame);
  }

  void _seedDemoWorkspace() {
    _machines
      ..clear()
      ..add(
        FfiMachineStatus(
          machineId: demoMachineId,
          name: demoMachineId,
          state: FfiMachineConnectionState.connected,
          hintKind: FfiDisconnectHintKind.none,
          coreId: 'core-demo-studio-001',
          isDirect: true,
          enabled: true,
          retryAttempt: 0,
          lastInboundMs: BigInt.from(1_000),
        ),
      );

    _spaces
      ..clear()
      ..addAll(<FfiSpaceSnapshot>[
        const FfiSpaceSnapshot(
          id: '$demoMachineId/s-lumen',
          machineId: demoMachineId,
          name: 'lumen-api',
          named: true,
          folder: '/home/demo/lumen-api',
          color: FfiSpaceColor(preset: FfiSpaceColorPreset.indigo),
          gitBranch: 'main',
          gitAhead: 2,
          gitBehind: 0,
          gitDirtyCount: 2,
          active: true,
          activeTab: '$demoMachineId/tb-retry',
          tabs: <FfiTabSnapshot>[
            FfiTabSnapshot(
              id: '$demoMachineId/tb-retry',
              name: 'agents',
              named: true,
              active: true,
              settled: false,
              focusedPane: '$demoMachineId/p1',
              status: 'blocked',
              panes: <FfiPaneSnapshot>[
                FfiPaneSnapshot(
                  id: '$demoMachineId/p1',
                  terminalAddr: 't1',
                  qualifiedTerminal: '$demoMachineId/t1',
                  name: 'Claude Code',
                  status: 'blocked',
                  focused: true,
                ),
                FfiPaneSnapshot(
                  id: '$demoMachineId/p2',
                  terminalAddr: 't2',
                  qualifiedTerminal: '$demoMachineId/t2',
                  name: 'Codex',
                  status: 'done',
                  focused: false,
                ),
                FfiPaneSnapshot(
                  id: '$demoMachineId/p3',
                  terminalAddr: 't3',
                  qualifiedTerminal: '$demoMachineId/t3',
                  name: 'zsh',
                  status: 'idle',
                  focused: false,
                ),
              ],
              root: FfiLayoutNode(
                id: '$demoMachineId/tb-retry',
                kind: FfiLayoutNodeKind.row,
                children: <FfiLayoutNode>[
                  FfiLayoutNode(
                    id: '$demoMachineId/p1',
                    kind: FfiLayoutNodeKind.block,
                    terminalAddr: 't1',
                    qualifiedTerminal: '$demoMachineId/t1',
                    children: <FfiLayoutNode>[],
                  ),
                  FfiLayoutNode(
                    id: '$demoMachineId/split-r',
                    kind: FfiLayoutNodeKind.column,
                    children: <FfiLayoutNode>[
                      FfiLayoutNode(
                        id: '$demoMachineId/p2',
                        kind: FfiLayoutNodeKind.block,
                        terminalAddr: 't2',
                        qualifiedTerminal: '$demoMachineId/t2',
                        children: <FfiLayoutNode>[],
                      ),
                      FfiLayoutNode(
                        id: '$demoMachineId/p3',
                        kind: FfiLayoutNodeKind.block,
                        terminalAddr: 't3',
                        qualifiedTerminal: '$demoMachineId/t3',
                        children: <FfiLayoutNode>[],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const FfiSpaceSnapshot(
          id: '$demoMachineId/s-lumen-wt',
          machineId: demoMachineId,
          name: 'jitter',
          named: true,
          folder: '/home/demo/.herdr/worktrees/lumen-api/jitter',
          color: FfiSpaceColor(preset: FfiSpaceColorPreset.teal),
          worktreeParentId: '$demoMachineId/s-lumen',
          gitBranch: 'feat/jitter',
          gitAhead: 1,
          gitBehind: 0,
          gitDirtyCount: 0,
          active: false,
          activeTab: '$demoMachineId/tb-wt',
          tabs: <FfiTabSnapshot>[
            FfiTabSnapshot(
              id: '$demoMachineId/tb-wt',
              name: 'bench',
              named: true,
              active: true,
              settled: false,
              focusedPane: '$demoMachineId/p5',
              status: 'working',
              panes: <FfiPaneSnapshot>[
                FfiPaneSnapshot(
                  id: '$demoMachineId/p5',
                  terminalAddr: 't5',
                  qualifiedTerminal: '$demoMachineId/t5',
                  name: 'pi',
                  status: 'working',
                  focused: true,
                ),
              ],
              root: FfiLayoutNode(
                id: '$demoMachineId/tb-wt',
                kind: FfiLayoutNodeKind.row,
                children: <FfiLayoutNode>[
                  FfiLayoutNode(
                    id: '$demoMachineId/p5',
                    kind: FfiLayoutNodeKind.block,
                    terminalAddr: 't5',
                    qualifiedTerminal: '$demoMachineId/t5',
                    children: <FfiLayoutNode>[],
                  ),
                ],
              ),
            ),
          ],
        ),
      ]);

    _activeSpaceId = '$demoMachineId/s-lumen';
    _activeTabId = '$demoMachineId/tb-retry';
    _focusedPaneId = '$demoMachineId/p1';
    _focusedTerminal = '$demoMachineId/t1';
    _preferences = _preferences.copyWith(demoMode: true);
  }

  FfiInboxProjection _buildInbox(FfiInboxSortMode mode) {
    if (_spaces.isEmpty) {
      return FfiInboxProjection(
        sortMode: mode,
        pinned: const <FfiInboxItem>[],
        sections: const <FfiInboxSection>[],
        order: const <String>[],
        needsYouCount: 0,
        doneCount: 0,
      );
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final items = <FfiInboxItem>[
      FfiInboxItem(
        machineId: demoMachineId,
        terminalAddr: 't1',
        qualifiedTerminal: '$demoMachineId/t1',
        spaceId: '$demoMachineId/s-lumen',
        spaceName: 'lumen-api',
        tabId: '$demoMachineId/tb-retry',
        tabName: 'agents',
        paneId: '$demoMachineId/p1',
        title: 'Approve edit to src/retry.py',
        status: 'blocked',
        effectiveBucket: FfiInboxBucket.needsYou,
        blockedKind: 'permission',
        pinned: _pinnedTerminals.contains('$demoMachineId/t1'),
        unread: _unreadTerminals.contains('$demoMachineId/t1'),
        focused: _focusedTerminal == '$demoMachineId/t1',
        sinceMs: BigInt.from(nowMs - 2 * 60 * 1000),
        seq: BigInt.from(10),
        program: const FfiProgramInfo(
          key: 'claude',
          name: 'Claude Code',
          tint: true,
          shell: false,
          agent: true,
        ),
        subAgents: const <FfiInboxSubAgent>[
          FfiInboxSubAgent(
            machineId: demoMachineId,
            terminalAddr: 't4',
            qualifiedTerminal: '$demoMachineId/t4',
            name: 'regression-check',
            status: 'working',
            bucket: FfiInboxBucket.working,
            kept: false,
            program: FfiProgramInfo(
              key: 'pi',
              name: 'pi',
              tint: true,
              shell: false,
              agent: true,
            ),
          ),
        ],
      ),
      FfiInboxItem(
        machineId: demoMachineId,
        terminalAddr: 't2',
        qualifiedTerminal: '$demoMachineId/t2',
        spaceId: '$demoMachineId/s-lumen',
        spaceName: 'lumen-api',
        tabId: '$demoMachineId/tb-retry',
        tabName: 'agents',
        paneId: '$demoMachineId/p2',
        title: 'Flaky billing retry test',
        status: 'done',
        effectiveBucket: FfiInboxBucket.done,
        pinned: _pinnedTerminals.contains('$demoMachineId/t2'),
        unread: _unreadTerminals.contains('$demoMachineId/t2'),
        focused: _focusedTerminal == '$demoMachineId/t2',
        sinceMs: BigInt.from(nowMs - 6 * 60 * 1000),
        seq: BigInt.from(9),
        program: const FfiProgramInfo(
          key: 'codex',
          name: 'Codex',
          tint: true,
          shell: false,
          agent: true,
        ),
        subAgents: const <FfiInboxSubAgent>[],
      ),
      FfiInboxItem(
        machineId: demoMachineId,
        terminalAddr: 't5',
        qualifiedTerminal: '$demoMachineId/t5',
        spaceId: '$demoMachineId/s-lumen-wt',
        spaceName: 'jitter',
        tabId: '$demoMachineId/tb-wt',
        tabName: 'bench',
        paneId: '$demoMachineId/p5',
        title: 'Benchmarking exponential jitter',
        status: 'working',
        effectiveBucket: FfiInboxBucket.working,
        progress: 65,
        pinned: _pinnedTerminals.contains('$demoMachineId/t5'),
        unread: false,
        focused: _focusedTerminal == '$demoMachineId/t5',
        sinceMs: BigInt.from(nowMs - 4 * 60 * 1000),
        seq: BigInt.from(8),
        program: const FfiProgramInfo(
          key: 'pi',
          name: 'pi',
          tint: true,
          shell: false,
          agent: true,
        ),
        subAgents: const <FfiInboxSubAgent>[],
      ),
    ];

    final pinned = items.where((i) => i.pinned).toList(growable: false);
    final unpinned = items.where((i) => !i.pinned).toList(growable: false);
    final sections = <FfiInboxSection>[];

    if (mode == FfiInboxSortMode.priority) {
      for (final bucket in <FfiInboxBucket>[
        FfiInboxBucket.needsYou,
        FfiInboxBucket.done,
        FfiInboxBucket.working,
        FfiInboxBucket.idle,
      ]) {
        final matching =
            unpinned.where((i) => i.effectiveBucket == bucket).toList();
        if (matching.isNotEmpty) {
          sections.add(
            FfiInboxSection(
              id: 'sec-${bucket.name}',
              label: switch (bucket) {
                FfiInboxBucket.needsYou => 'Needs you',
                FfiInboxBucket.done => 'Done',
                FfiInboxBucket.working => 'Working',
                FfiInboxBucket.idle => 'Idle',
              },
              bucket: bucket,
              items: matching,
            ),
          );
        }
      }
    } else {
      final bySpace = <String, List<FfiInboxItem>>{};
      for (final item in unpinned) {
        bySpace.putIfAbsent(item.spaceId, () => <FfiInboxItem>[]).add(item);
      }
      for (final entry in bySpace.entries) {
        sections.add(
          FfiInboxSection(
            id: 'sp-${entry.key}',
            label: entry.value.first.spaceName,
            bucket: entry.value.first.effectiveBucket,
            items: entry.value,
          ),
        );
      }
    }

    final order = <String>[
      for (final item in pinned) item.qualifiedTerminal,
      for (final sec in sections)
        for (final item in sec.items) item.qualifiedTerminal,
    ];

    return FfiInboxProjection(
      sortMode: mode,
      pinned: pinned,
      sections: sections,
      order: order,
      needsYouCount:
          items.where((i) => i.effectiveBucket == FfiInboxBucket.needsYou).length,
      doneCount:
          items.where((i) => i.effectiveBucket == FfiInboxBucket.done).length,
    );
  }

  FfiAppSnapshot _buildSnapshot() {
    final priority = _buildInbox(FfiInboxSortMode.priority);
    final bySpace = _buildInbox(FfiInboxSortMode.groupedBySpace);
    return FfiAppSnapshot(
      lifecycle: _lifecycle,
      demoMode: _demoMode,
      idleCollapsed: _idleCollapsed,
      machines: List<FfiMachineStatus>.unmodifiable(_machines),
      spaces: List<FfiSpaceSnapshot>.unmodifiable(_spaces),
      inbox: _inboxSortMode == FfiInboxSortMode.priority ? priority : bySpace,
      inboxPriority: priority,
      inboxBySpace: bySpace,
      activeSpaceId: _activeSpaceId,
      activeTabId: _activeTabId,
      focusedPaneId: _focusedPaneId,
      focusedTerminal: _focusedTerminal,
      peekingTerminal: _peekingTerminal,
      recent: List<FfiRecentEntry>.unmodifiable(_recent),
      preferences: _preferences,
    );
  }

  void _emitSnapshot() {
    if (!_snapshotCtrl.isClosed) {
      _snapshotCtrl.add(_buildSnapshot());
    }
  }

  /// A frame whose delta carries exactly [lines] (row → text) as dirty rows.
  FfiTerminalFrame frameWithLines(
    String machineId,
    String terminalAddr, {
    required Map<int, String> lines,
    required FfiDirtyKind dirty,
    int cols = 40,
    int rows = 20,
    int? cursorRow,
  }) {
    final base = _makeFrame(machineId, terminalAddr, isThumbnail: false, cols: cols, rows: rows);
    final template = base.delta.dirtyRows.first.runs.first;
    final d = base.delta;
    return FfiTerminalFrame(
      machineId: machineId,
      terminalAddr: terminalAddr,
      isThumbnail: false,
      delta: FfiTerminalFrameDelta(
        dirty: dirty,
        cols: cols,
        rows: rows,
        defaultFg: d.defaultFg,
        defaultBg: d.defaultBg,
        cursor: cursorRow == null
            ? d.cursor
            : FfiCursorState(
                visible: true,
                blinking: false,
                passwordInput: false,
                style: FfiCursorStyle.block,
                viewportCol: 0,
                viewportRow: cursorRow,
                wideTail: false,
              ),
        dirtyRows: <FfiDirtyRow>[
          for (final e in lines.entries)
            FfiDirtyRow(
              y: e.key,
              wrapped: false,
              runs: <FfiStyledRun>[
                FfiStyledRun(
                  startCol: 0,
                  colWidth: e.value.length,
                  text: e.value,
                  style: template.style,
                  wide: false,
                  grapheme: false,
                ),
              ],
            ),
        ],
        hyperlinks: const <String>[],
        selectionRanges: const <FfiSelectionRange>[],
        searchMatches: const <FfiSearchHighlight>[],
        scrollOffset: BigInt.zero,
        totalLines: BigInt.from(rows),
        isAltScreen: false,
        imagePlacementsGeneration: BigInt.zero,
        imagePlacements: const <FfiImagePlacement>[],
        kittyFrames: const <FfiKittyImageFrame>[],
        removedImageIds: Uint32List(0),
      ),
      clipboardWrites: const <FfiClipboardWriteEvent>[],
      notifications: const <FfiDesktopNotification>[],
      bellCount: BigInt.zero,
      streamClosed: false,
    );
  }

  FfiTerminalFrame _makeFrame(
    String machineId,
    String terminalAddr, {
    required bool isThumbnail,
    int cols = 120,
    int rows = 36,
    String lineText = 'Claude Code · lumen-api (main)',
  }) {
    return FfiTerminalFrame(
      machineId: machineId,
      terminalAddr: terminalAddr,
      isThumbnail: isThumbnail,
      delta: FfiTerminalFrameDelta(
        dirty: FfiDirtyKind.full,
        cols: cols,
        rows: rows,
        defaultFg: const FfiRgb(r: 230, g: 233, b: 239),
        defaultBg: const FfiRgb(r: 22, g: 24, b: 29),
        cursor: const FfiCursorState(
          visible: true,
          blinking: false,
          passwordInput: false,
          style: FfiCursorStyle.block,
          viewportCol: 0,
          viewportRow: 1,
          wideTail: false,
        ),
        dirtyRows: <FfiDirtyRow>[
          FfiDirtyRow(
            y: 0,
            wrapped: false,
            runs: <FfiStyledRun>[
              FfiStyledRun(
                startCol: 0,
                colWidth: lineText.length,
                text: lineText,
                style: const FfiCellStyle(
                  underline: FfiUnderlineStyle.none,
                  bold: true,
                  italic: false,
                  faint: false,
                  blink: false,
                  inverse: false,
                  invisible: false,
                  strikethrough: false,
                  overline: false,
                ),
                wide: false,
                grapheme: false,
              ),
            ],
          ),
        ],
        hyperlinks: const <String>[],
        selectionRanges: const <FfiSelectionRange>[],
        searchMatches: const <FfiSearchHighlight>[],
        scrollOffset: BigInt.zero,
        totalLines: BigInt.from(rows),
        isAltScreen: false,
        imagePlacementsGeneration: BigInt.zero,
        imagePlacements: const <FfiImagePlacement>[],
        kittyFrames: const <FfiKittyImageFrame>[],
        removedImageIds: Uint32List(0),
      ),
      clipboardWrites: const <FfiClipboardWriteEvent>[],
      notifications: const <FfiDesktopNotification>[],
      bellCount: BigInt.zero,
      streamClosed: false,
    );
  }

  @override
  String vtLibraryVersion() => '1.0.2';

  @override
  Future<FfiAppSnapshot> initCore({required String dbPath}) async =>
      _buildSnapshot();

  @override
  Future<void> shutdownCore() async {}

  @override
  Future<FfiAppSnapshot> getSnapshot() async => _buildSnapshot();

  @override
  Future<FfiAppSnapshot> enableDemoMode() async {
    _demoMode = true;
    _seedDemoWorkspace();
    final snap = _buildSnapshot();
    _emitSnapshot();
    return snap;
  }

  @override
  Future<FfiAppSnapshot> disableDemoMode() async {
    _demoMode = false;
    _machines.removeWhere((m) => m.machineId == demoMachineId);
    _spaces.removeWhere((s) => s.machineId == demoMachineId);
    _preferences = _preferences.copyWith(demoMode: false);
    final snap = _buildSnapshot();
    _emitSnapshot();
    return snap;
  }

  @override
  Future<void> appLifecycleChanged({required FfiLifecycleInput state}) async {
    recordedLifecycleInputs.add(state);
    _lifecycle = switch (state) {
      FfiLifecycleInput.foregroundActive => const FfiAppLifecycleState(
          kind: FfiLifecycleKind.foregroundActive,
        ),
      FfiLifecycleInput.backgroundGrace => FfiAppLifecycleState(
          kind: FfiLifecycleKind.backgroundGrace,
          startedMs: BigInt.from(1_000),
          expiresMs: BigInt.from(16_000),
        ),
      FfiLifecycleInput.suspended => const FfiAppLifecycleState(
          kind: FfiLifecycleKind.suspended,
        ),
    };
    _emitSnapshot();
  }

  @override
  Future<void> networkConnectivityChanged({required bool online}) async {
    recordedNetworkOnline.add(online);
  }

  @override
  Future<void> tickLifecycle() async {}

  @override
  Stream<FfiAppSnapshot> subscribeAppSnapshots() async* {
    yield _buildSnapshot();
    yield* _snapshotCtrl.stream;
  }

  @override
  Stream<FfiTerminalFrame> subscribeTerminalFrames() => _frameCtrl.stream;

  @override
  Stream<FfiAlertEvent> subscribeAlerts() => _alertCtrl.stream;

  @override
  Stream<FfiHostKeyPrompt> subscribeHostKeyPrompts() => _hostKeyCtrl.stream;

  @override
  Stream<FfiAuthPrompt> subscribeAuthPrompts() => _authCtrl.stream;

  @override
  Future<List<FfiJumpHostRecord>> listJumpHosts() async =>
      List<FfiJumpHostRecord>.unmodifiable(_jumpHosts);

  @override
  Future<void> upsertJumpHost({required FfiJumpHostRecord record}) async {
    _jumpHosts.removeWhere((j) => j.id == record.id);
    _jumpHosts.add(record);
  }

  @override
  Future<bool> deleteJumpHost({required String id}) async {
    final before = _jumpHosts.length;
    _jumpHosts.removeWhere((j) => j.id == id);
    return _jumpHosts.length < before;
  }

  @override
  Future<List<FfiEasyTierNetworkRecord>> listEasyTierNetworks() async =>
      List<FfiEasyTierNetworkRecord>.unmodifiable(_easyTierNetworks);

  @override
  Future<void> upsertEasyTierNetwork({
    required FfiEasyTierNetworkRecord record,
  }) async {
    _easyTierNetworks.removeWhere((n) => n.id == record.id);
    _easyTierNetworks.add(record);
  }

  @override
  Future<bool> deleteEasyTierNetwork({required String id}) async {
    final before = _easyTierNetworks.length;
    _easyTierNetworks.removeWhere((n) => n.id == id);
    for (var i = 0; i < _sshProfiles.length; i++) {
      final p = _sshProfiles[i];
      if (p.easytierNetworkId == id) {
        _sshProfiles[i] = FfiSshProfileRecord(
          id: p.id,
          name: p.name,
          host: p.host,
          port: p.port,
          username: p.username,
          jumpHostId: p.jumpHostId,
          easytierNetworkId: null,
          credentialSlotId: p.credentialSlotId,
          hcSession: p.hcSession,
          herdrCoreBin: p.herdrCoreBin,
          remoteOs: p.remoteOs,
          enabled: p.enabled,
          lastCoreId: p.lastCoreId,
          createdMs: p.createdMs,
          updatedMs: p.updatedMs,
        );
      }
    }
    return _easyTierNetworks.length < before;
  }

  @override
  Future<List<FfiSshProfileRecord>> listSshProfiles() async =>
      List<FfiSshProfileRecord>.unmodifiable(_sshProfiles);

  @override
  Future<void> upsertSshProfile({required FfiSshProfileRecord record}) async {
    _sshProfiles.removeWhere((p) => p.id == record.id);
    _sshProfiles.add(record);
    if (!_machines.any((m) => m.machineId == record.id)) {
      _machines.add(
        FfiMachineStatus(
          machineId: record.id,
          name: record.name,
          state: FfiMachineConnectionState.disconnected,
          hintKind: FfiDisconnectHintKind.none,
          isDirect: true,
          enabled: record.enabled,
          retryAttempt: 0,
          lastInboundMs: BigInt.zero,
        ),
      );
    }
    _emitSnapshot();
  }

  @override
  Future<bool> deleteSshProfile({required String id}) async {
    final before = _sshProfiles.length;
    _sshProfiles.removeWhere((p) => p.id == id);
    _machines.removeWhere((m) => m.machineId == id);
    _emitSnapshot();
    return _sshProfiles.length < before;
  }

  @override
  Future<List<FfiSshCredentialMetaRecord>> listCredentialMeta() async =>
      List<FfiSshCredentialMetaRecord>.unmodifiable(_credentialMeta);

  @override
  Future<void> upsertCredentialMeta({
    required FfiSshCredentialMetaRecord record,
  }) async {
    _credentialMeta.removeWhere((c) => c.slotId == record.slotId);
    _credentialMeta.add(record);
  }

  @override
  Future<bool> deleteCredentialMeta({required String slotId}) async {
    final before = _credentialMeta.length;
    _credentialMeta.removeWhere((c) => c.slotId == slotId);
    return _credentialMeta.length < before;
  }

  @override
  Future<List<String>> listKnownHosts() async =>
      List<String>.unmodifiable(_knownHosts);

  @override
  Future<void> addKnownHost({required String line}) async {
    if (!_knownHosts.contains(line)) _knownHosts.add(line);
  }

  @override
  Future<bool> deleteKnownHost({required String line}) async =>
      _knownHosts.remove(line);

  @override
  Future<void> connectMachine({
    required String machineId,
    FfiConnectCredentials? credentials,
  }) async {
    recordedConnectCredentials[machineId] = credentials;
    final idx = _machines.indexWhere((m) => m.machineId == machineId);
    final connected = FfiMachineStatus(
      machineId: machineId,
      name: _nameOf(machineId),
      state: FfiMachineConnectionState.connected,
      hintKind: FfiDisconnectHintKind.none,
      coreId: 'core-$machineId',
      isDirect: true,
      enabled: true,
      retryAttempt: 0,
      lastInboundMs: BigInt.from(2_000),
    );
    if (idx >= 0) {
      _machines[idx] = connected;
    } else {
      _machines.add(connected);
    }
    _emitSnapshot();
  }

  String _nameOf(String machineId) =>
      _machines.where((m) => m.machineId == machineId).firstOrNull?.name ??
      machineId;

  /// Test helper: [machineId] reached the same Core that [primaryId] shows.
  void markDuplicate(String machineId, String primaryId) {
    final idx = _machines.indexWhere((m) => m.machineId == machineId);
    _machines[idx] = FfiMachineStatus(
      machineId: machineId,
      name: _nameOf(machineId),
      state: FfiMachineConnectionState.disconnected,
      hintKind: FfiDisconnectHintKind.none,
      isDirect: true,
      enabled: true,
      deduplicatedBy: primaryId,
      retryAttempt: 0,
      lastInboundMs: BigInt.zero,
    );
    _emitSnapshot();
  }

  /// Test helper to force a machine's connection state (e.g. `authPaused`).
  void setMachineState(String machineId, FfiMachineConnectionState state) {
    final idx = _machines.indexWhere((m) => m.machineId == machineId);
    final updated = FfiMachineStatus(
      machineId: machineId,
      name: _nameOf(machineId),
      state: state,
      hintKind: state == FfiMachineConnectionState.authPaused
          ? FfiDisconnectHintKind.authRequired
          : FfiDisconnectHintKind.none,
      isDirect: true,
      enabled: true,
      retryAttempt: 0,
      lastInboundMs: BigInt.zero,
    );
    if (idx >= 0) {
      _machines[idx] = updated;
    } else {
      _machines.add(updated);
    }
    _emitSnapshot();
  }

  @override
  Future<void> disconnectMachine({
    required String machineId,
    bool rebuilt = false,
  }) async {
    final idx = _machines.indexWhere((m) => m.machineId == machineId);
    if (idx >= 0) {
      _machines[idx] = FfiMachineStatus(
        machineId: machineId,
        name: _nameOf(machineId),
        state: FfiMachineConnectionState.disconnected,
        hintKind: rebuilt
            ? FfiDisconnectHintKind.rebuiltConnect
            : FfiDisconnectHintKind.none,
        hintLabel: rebuilt ? 'rebuilt · Connect' : null,
        isDirect: true,
        enabled: true,
        retryAttempt: 0,
        lastInboundMs: BigInt.zero,
      );
      _emitSnapshot();
    }
  }

  @override
  Future<void> reconnectAll() async {}

  @override
  Future<bool> resolveHostKeyPrompt({
    required String requestId,
    required FfiHostKeyDecision decision,
  }) async {
    resolvedHostKeys[requestId] = decision;
    return true;
  }

  @override
  Future<bool> resolveAuthPrompt({
    required String requestId,
    required FfiAuthResponse response,
  }) async {
    resolvedAuthPrompts[requestId] = response;
    return true;
  }

  @override
  Future<FfiGeneratedKeyPair> generateSshKeypair({
    required FfiKeyAlgorithm algorithm,
    required String comment,
    String? passphrase,
  }) async {
    return FfiGeneratedKeyPair(
      algorithm: algorithm,
      privateKeyPem: '-----BEGIN OPENSSH PRIVATE KEY-----\nFAKE\n-----END OPENSSH PRIVATE KEY-----',
      publicKeyOpenssh: 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFakeKey $comment',
      fingerprintSha256: 'SHA256:FakeFingerprintForTests',
      encrypted: passphrase != null && passphrase.isNotEmpty,
      sshCopyIdExample: 'ssh user@host ...',
    );
  }

  @override
  Future<FfiCertificateInfo> inspectSshCertificate({
    required String certOpenssh,
    BigInt? nowUnix,
  }) async {
    if (certInspectorOverride != null) {
      return certInspectorOverride!(certOpenssh);
    }
    return FfiCertificateInfo(
      keyId: 'demo-user',
      serial: BigInt.from(1),
      certType: FfiCertificateKind.user,
      validPrincipals: const <String>['dev'],
      validAfter: BigInt.from(1_700_000_000),
      validBefore: BigInt.from(1_900_000_000),
      caFingerprintSha256: 'SHA256:FakeCA',
      publicKeyFingerprintSha256: 'SHA256:FakeKey',
      algorithm: 'ssh-ed25519-cert-v01@openssh.com',
      validityStatus: FfiCertValidityStatus.valid,
      remainingSeconds: BigInt.from(86400),
    );
  }

  @override
  Future<FfiCertificateInfo> verifyCertificateMatchesKey({
    required String certOpenssh,
    required String privateKeyPem,
    String? passphrase,
    BigInt? nowUnix,
  }) async {
    if (verifyCertShouldFail) {
      throw const FfiError(
        code: 'cert_key_mismatch',
        message: 'Certificate public key does not match private key',
      );
    }
    return inspectSshCertificate(certOpenssh: certOpenssh, nowUnix: nowUnix);
  }

  @override
  Future<FfiSshConfigImportResult> parseSshConfigText({
    required String text,
  }) async {
    if (sshConfigImportOverride != null) return sshConfigImportOverride!;
    return const FfiSshConfigImportResult(
      jumpHosts: <FfiImportedJumpHost>[],
      profiles: <FfiImportedSshProfile>[],
      skipped: <FfiSkippedHostEntry>[],
    );
  }

  @override
  Future<List<FfiDiscoveredMachine>> discoverMachines({
    required String machineId,
  }) async =>
      discoveredMachinesOverride;

  @override
  Future<List<FfiHostReadinessIssue>> checkHostReadiness({
    required String machineId,
  }) async =>
      readinessIssuesOverride;

  @override
  Future<bool> setActivePane({required String paneId}) async {
    _focusedPaneId = paneId;
    for (final space in _spaces) {
      for (final tab in space.tabs) {
        for (final pane in tab.panes) {
          if (pane.id == paneId) {
            _activeSpaceId = space.id;
            _activeTabId = tab.id;
            _focusedTerminal = pane.qualifiedTerminal;
            _emitSnapshot();
            return true;
          }
        }
      }
    }
    return false;
  }

  @override
  Future<void> setInboxSort({required FfiInboxSortMode mode}) async {
    _inboxSortMode = mode;
    _emitSnapshot();
  }

  @override
  Future<void> setIdleCollapsed({required bool collapsed}) async {
    _idleCollapsed = collapsed;
    _emitSnapshot();
  }

  @override
  Future<void> markSeen({required String qualifiedTerminal}) async {
    _unreadTerminals.remove(qualifiedTerminal);
    _emitSnapshot();
  }

  @override
  Future<void> markUnread({required String qualifiedTerminal}) async {
    _unreadTerminals.add(qualifiedTerminal);
    _emitSnapshot();
  }

  @override
  Future<void> togglePinned({
    required String qualifiedTerminal,
    required bool pinned,
  }) async {
    if (pinned) {
      _pinnedTerminals.add(qualifiedTerminal);
    } else {
      _pinnedTerminals.remove(qualifiedTerminal);
    }
    _emitSnapshot();
  }

  @override
  Future<bool> toggleSettled({required String tabId}) async {
    if (_settledTabs.contains(tabId)) {
      _settledTabs.remove(tabId);
    } else {
      _settledTabs.add(tabId);
    }
    _emitSnapshot();
    return true;
  }

  @override
  Future<String?> agentNext() async {
    final order = _buildInbox(_inboxSortMode).order;
    if (order.isEmpty) return null;
    final idx = order.indexOf(_focusedTerminal ?? '');
    final next = order[(idx + 1) % order.length];
    _focusedTerminal = next;
    _emitSnapshot();
    return next;
  }

  @override
  Future<String?> agentPrev() async {
    final order = _buildInbox(_inboxSortMode).order;
    if (order.isEmpty) return null;
    final idx = order.indexOf(_focusedTerminal ?? '');
    final prev = order[(idx <= 0 ? order.length - 1 : idx - 1)];
    _focusedTerminal = prev;
    _emitSnapshot();
    return prev;
  }

  @override
  Future<String> spaceCreate({
    required String machineId,
    required String name,
    required String folder,
    required List<String> argv,
    required FfiSpaceColor color,
    String? emoji,
    String? worktreeParentId,
  }) async {
    final id = '$machineId/s-${_nextId++}';
    final tabId = '$machineId/tb-${_nextId++}';
    final paneId = '$machineId/p-${_nextId++}';
    final addr = 't${_nextId++}';
    _spaces.add(
      FfiSpaceSnapshot(
        id: id,
        machineId: machineId,
        name: name.isEmpty ? folder.split('/').last : name,
        named: name.isNotEmpty,
        folder: folder,
        color: color,
        emoji: emoji,
        worktreeParentId: worktreeParentId,
        gitAhead: 0,
        gitBehind: 0,
        gitDirtyCount: 0,
        active: true,
        activeTab: tabId,
        tabs: <FfiTabSnapshot>[
          FfiTabSnapshot(
            id: tabId,
            name: '1',
            named: false,
            active: true,
            settled: false,
            focusedPane: paneId,
            panes: <FfiPaneSnapshot>[
              FfiPaneSnapshot(
                id: paneId,
                terminalAddr: addr,
                qualifiedTerminal: '$machineId/$addr',
                focused: true,
              ),
            ],
            root: FfiLayoutNode(
              id: tabId,
              kind: FfiLayoutNodeKind.row,
              children: <FfiLayoutNode>[
                FfiLayoutNode(
                  id: paneId,
                  kind: FfiLayoutNodeKind.block,
                  terminalAddr: addr,
                  qualifiedTerminal: '$machineId/$addr',
                  children: const <FfiLayoutNode>[],
                ),
              ],
            ),
          ),
        ],
      ),
    );
    _activeSpaceId = id;
    _activeTabId = tabId;
    _focusedPaneId = paneId;
    _focusedTerminal = '$machineId/$addr';
    _emitSnapshot();
    return id;
  }

  @override
  Future<void> spaceRename({
    required String spaceId,
    required String newName,
  }) async {
    final idx = _spaces.indexWhere((s) => s.id == spaceId);
    if (idx < 0) return;
    final old = _spaces[idx];
    _spaces[idx] = FfiSpaceSnapshot(
      id: old.id,
      machineId: old.machineId,
      name: newName,
      named: true,
      folder: old.folder,
      color: old.color,
      emoji: old.emoji,
      worktreeParentId: old.worktreeParentId,
      gitBranch: old.gitBranch,
      gitAhead: old.gitAhead,
      gitBehind: old.gitBehind,
      gitDirtyCount: old.gitDirtyCount,
      active: old.active,
      activeTab: old.activeTab,
      tabs: old.tabs,
    );
    _emitSnapshot();
  }

  @override
  Future<void> spaceRecolor({
    required String spaceId,
    required FfiSpaceColor color,
    String? emoji,
  }) async {
    final idx = _spaces.indexWhere((s) => s.id == spaceId);
    if (idx < 0) return;
    final old = _spaces[idx];
    _spaces[idx] = FfiSpaceSnapshot(
      id: old.id,
      machineId: old.machineId,
      name: old.name,
      named: old.named,
      folder: old.folder,
      color: color,
      emoji: emoji,
      worktreeParentId: old.worktreeParentId,
      gitBranch: old.gitBranch,
      gitAhead: old.gitAhead,
      gitBehind: old.gitBehind,
      gitDirtyCount: old.gitDirtyCount,
      active: old.active,
      activeTab: old.activeTab,
      tabs: old.tabs,
    );
    _emitSnapshot();
  }

  @override
  Future<void> spaceReorder({
    required String spaceId,
    required int index1Based,
  }) async {}

  @override
  Future<void> spaceDelete({required String spaceId}) async {
    _spaces.removeWhere((s) => s.id == spaceId);
    _emitSnapshot();
  }

  @override
  Future<String> tabCreate({
    required String spaceId,
    required String name,
    required List<String> argv,
  }) async =>
      '$spaceId-tb-${_nextId++}';

  @override
  Future<void> tabRename({
    required String tabId,
    required String newName,
  }) async {}

  @override
  Future<void> tabMove({
    required String tabId,
    required int index1Based,
  }) async {}

  @override
  Future<void> tabClose({required String tabId}) async {
    _recent.insert(
      0,
      FfiRecentEntry(
        machineId: demoMachineId,
        spaceId: _activeSpaceId ?? '$demoMachineId/s-lumen',
        spaceName: 'lumen-api',
        folder: '/home/demo/lumen-api',
        tabName: tabId,
        closedMs: BigInt.from(3_000),
      ),
    );
    _emitSnapshot();
  }

  @override
  Future<bool> tabSelect({required String tabId}) async {
    _activeTabId = tabId;
    _emitSnapshot();
    return true;
  }

  @override
  Future<FfiReopenedTab> reopenRecent() async {
    reopenRecentCalls++;
    final entry = _recent.isNotEmpty
        ? _recent.removeAt(0)
        : FfiRecentEntry(
            machineId: demoMachineId,
            spaceId: '$demoMachineId/s-lumen',
            spaceName: 'lumen-api',
            folder: '/home/demo/lumen-api',
            tabName: 'restored',
            closedMs: BigInt.zero,
          );
    _emitSnapshot();
    return FfiReopenedTab(
      machineId: entry.machineId,
      spaceId: entry.spaceId,
      tabId: '${entry.machineId}/tb-${_nextId++}',
      paneId: '${entry.machineId}/p-${_nextId++}',
      tabName: entry.tabName,
      folder: entry.folder,
    );
  }

  @override
  Future<String> paneSplit({
    required String targetPaneId,
    required FfiLayoutAxis axis,
    required List<String> argv,
  }) async =>
      '$demoMachineId/p-${_nextId++}';

  @override
  Future<void> paneSwap({
    required String paneA,
    required String paneB,
  }) async {}

  @override
  Future<void> paneMove({
    required String sourcePaneId,
    required String targetPaneId,
    FfiPaneEdge? edge,
  }) async {}

  @override
  Future<void> paneRename({
    required String paneId,
    required String name,
  }) async {}

  @override
  Future<void> paneClose({required String paneId}) async {}

  @override
  Future<void> subAgentPeek({required String qualifiedTerminal}) async {
    _peekingTerminal = qualifiedTerminal;
    _emitSnapshot();
  }

  @override
  Future<void> subAgentClearPeek() async {
    _peekingTerminal = null;
    _emitSnapshot();
  }

  @override
  Future<String> subAgentKeep({
    required String qualifiedTerminal,
    required FfiKeepPlacement placement,
  }) async =>
      '$demoMachineId/p-${_nextId++}';

  @override
  Future<bool> subAgentPark({required String qualifiedTerminal}) async => true;

  @override
  Future<FfiTerminalFrame> terminalShow({
    required String machineId,
    required String terminalAddr,
    required int cols,
    required int rows,
  }) async {
    _terminalModes['$machineId/$terminalAddr'] = FfiAttachMode.observer;
    final frame = _makeFrame(machineId, terminalAddr, isThumbnail: false);
    emitTerminalFrame(frame);
    return frame;
  }

  @override
  Future<FfiTerminalFrame> attachTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiAttachMode mode,
    required int cols,
    required int rows,
  }) async {
    _terminalModes['$machineId/$terminalAddr'] = mode;
    final frame = _makeFrame(
      machineId,
      terminalAddr,
      isThumbnail: false,
      cols: mode == FfiAttachMode.fitPhone ? cols : 120,
      rows: mode == FfiAttachMode.fitPhone ? rows : 36,
    );
    emitTerminalFrame(frame);
    return frame;
  }

  @override
  Future<bool> detachTerminal({
    required String machineId,
    required String terminalAddr,
  }) async {
    return _terminalModes.remove('$machineId/$terminalAddr') != null;
  }

  @override
  Future<FfiTerminalFrameDelta> setTerminalMode({
    required String machineId,
    required String terminalAddr,
    required FfiAttachMode mode,
    required int cols,
    required int rows,
  }) async {
    _terminalModes['$machineId/$terminalAddr'] = mode;
    return _makeFrame(
      machineId,
      terminalAddr,
      isThumbnail: false,
      cols: mode == FfiAttachMode.fitPhone ? cols : 120,
      rows: mode == FfiAttachMode.fitPhone ? rows : 36,
    ).delta;
  }

  @override
  Future<FfiTerminalFrameDelta> resizeTerminal({
    required String machineId,
    required String terminalAddr,
    required int cols,
    required int rows,
    required int cellWidthPx,
    required int cellHeightPx,
  }) async =>
      _makeFrame(
        machineId,
        terminalAddr,
        isThumbnail: false,
        cols: cols,
        rows: rows,
      ).delta;

  @override
  Future<List<FfiTerminalFrame>> attachOverviewThumbnails({
    required String machineId,
    required List<String> terminalAddrs,
    required int cols,
    required int rows,
  }) async {
    final list = terminalAddrs
        .map(
          (addr) => _makeFrame(
            machineId,
            addr,
            isThumbnail: true,
            cols: cols,
            rows: rows,
          ),
        )
        .toList(growable: false);
    for (final frame in list) {
      emitTerminalFrame(frame);
    }
    return list;
  }

  @override
  Future<void> clearOverviewThumbnails() async {}

  @override
  Future<void> setTerminalTheme({required FfiTerminalTheme theme}) async {
    final palette = theme.palette;
    if (palette != null && palette.length != 256) {
      throw FfiError(
        code: 'invalid_argument',
        message: 'terminal palette must contain 256 colors, got ${palette.length}',
      );
    }
    recordedTerminalThemes.add(theme);
  }

  @override
  Future<FfiSendResult> sendTerminalText({
    required String machineId,
    required String terminalAddr,
    required String text,
    bool force = false,
  }) async {
    recordedSentTexts.add(text);
    recordedSentForcedTexts.add(force);
    _drafts.remove('$machineId/$terminalAddr');
    return FfiSendResult(started: true, status: 'working', turn: BigInt.from(3));
  }

  @override
  Future<FfiKeysResult> sendTerminalKeys({
    required String machineId,
    required String terminalAddr,
    required List<String> keys,
  }) async {
    recordedSentKeys.add(keys);
    return FfiKeysResult(status: 'working', turn: BigInt.from(3));
  }

  @override
  Future<Uint8List> sendTerminalKeyEvent({
    required String machineId,
    required String terminalAddr,
    required FfiKeyInput input,
  }) async =>
      Uint8List.fromList(utf8.encode(input.text ?? '\r'));

  @override
  Future<void> sendTerminalBytes({
    required String machineId,
    required String terminalAddr,
    required List<int> bytes,
  }) async {}

  @override
  Future<Uint8List> pasteTerminalText({
    required String machineId,
    required String terminalAddr,
    required String text,
  }) async =>
      Uint8List.fromList(utf8.encode(text));

  @override
  Future<FfiPutResult> pasteTerminalImage({
    required String machineId,
    required String terminalAddr,
    required String filename,
    required List<int> bytes,
    required bool pastePath,
  }) async =>
      FfiPutResult(path: '/tmp/$filename', bytes: BigInt.from(bytes.length));

  @override
  Future<FfiTerminalFrameDelta> scrollTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiScrollCommand command,
  }) async =>
      _makeFrame(machineId, terminalAddr, isThumbnail: false).delta;

  @override
  Future<FfiInterruptResult> interruptTerminal({
    required String machineId,
    required String terminalAddr,
    double? timeoutSecs,
  }) async =>
      const FfiInterruptResult(outcome: 'sent', key: 'ctrl+c');

  @override
  Future<FfiSearchState> searchTerminal({
    required String machineId,
    required String terminalAddr,
    String? query,
  }) async {
    final key = '$machineId/$terminalAddr';
    if (query == null || query.isEmpty) {
      _searchQueries.remove(key);
    } else {
      _searchQueries[key] = query;
    }
    return FfiSearchState(
      query: query,
      status: FfiSearchStatus.complete,
      totalMatches: query == null || query.isEmpty ? 0 : 1,
      selectedIndex: query == null || query.isEmpty ? null : 0,
      viewportHighlights: const <FfiSearchHighlight>[],
    );
  }

  FfiSearchStepResult _searchStepResult(String machineId, String terminalAddr) =>
      FfiSearchStepResult(
        state: FfiSearchState(
          query: _searchQueries['$machineId/$terminalAddr'],
          status: FfiSearchStatus.complete,
          totalMatches: 1,
          selectedIndex: 0,
          viewportHighlights: const <FfiSearchHighlight>[],
        ),
        delta: _makeFrame(machineId, terminalAddr, isThumbnail: false).delta,
      );

  @override
  Future<FfiSearchStepResult> searchNext({
    required String machineId,
    required String terminalAddr,
  }) async =>
      _searchStepResult(machineId, terminalAddr);

  @override
  Future<FfiSearchStepResult> searchPrev({
    required String machineId,
    required String terminalAddr,
  }) async =>
      _searchStepResult(machineId, terminalAddr);

  @override
  Future<String?> selectTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiSelectionCommand command,
  }) async {
    final key = '$machineId/$terminalAddr';
    if (command.kind == FfiSelectionKind.clear) {
      _selectedText.remove(key);
      return null;
    }
    if (command.kind == FfiSelectionKind.copy) {
      return _selectedText[key];
    }
    _selectedText[key] = 'Claude Code · lumen-api (main)';
    return _selectedText[key];
  }

  @override
  Future<FfiLinkHit?> hitTestTerminalLink({
    required String machineId,
    required String terminalAddr,
    required int col,
    required int row,
  }) async =>
      null;

  @override
  Future<FfiKittyTickResult> tickKittyAnimations({
    required BigInt nowMs,
  }) async =>
      const FfiKittyTickResult(updatedFrames: <FfiTerminalFrame>[]);

  @override
  Future<FfiKittyImageFrame?> getKittyImageFrame({
    required String machineId,
    required String terminalAddr,
    required int imageId,
  }) async =>
      null;

  @override
  Future<FfiDirectoryListing> listRemoteDirectory({
    String? opId,
    required String machineId,
    required String root,
    required String relPath,
    required int totalSoFar,
  }) async {
    if (relPath.isEmpty) {
      final rootOverride = directoryListingsByRoot[root];
      if (rootOverride != null) return rootOverride;
      if (failUnmatchedDirectoryRoots) {
        throw StateError('directory not found: $root');
      }
    }
    final override = directoryListingsByRelPath[relPath];
    if (override != null) return override;
    return FfiDirectoryListing(
      root: root,
      relPath: relPath,
      entries: const <FfiFileEntry>[
        FfiFileEntry(name: 'src', relPath: 'src', isDir: true),
        FfiFileEntry(name: 'README.md', relPath: 'README.md', isDir: false),
      ],
      limited: false,
    );
  }

  @override
  Future<FfiFilePreview> previewRemoteFile({
    String? opId,
    required String machineId,
    required String path,
  }) async {
    final override = filePreviewsByPath[path];
    if (override != null) return override;
    return FfiFilePreview(
      path: path,
      language: 'py',
      isBinary: false,
      truncated: false,
      totalLines: 3,
      content: 'class RetryPolicy:\n    pass\n',
    );
  }

  @override
  Future<FfiRepoStatus> getRepoStatus({
    String? opId,
    required String machineId,
    required String cwd,
  }) async {
    if (repoStatusOverride != null) return repoStatusOverride!;
    return FfiRepoStatus(
      root: cwd,
      branch: 'main',
      ahead: 2,
      behind: 0,
      dirtyCount: 1,
      stagedCount: 0,
      unstagedCount: 1,
      untrackedCount: 0,
      hasHead: true,
      files: const <FfiChangedFile>[
        FfiChangedFile(
          path: 'src/retry.py',
          status: 'M',
          staged: false,
          unstaged: true,
          untracked: false,
          additions: 4,
          deletions: 1,
          binary: false,
        ),
      ],
      limited: false,
    );
  }

  @override
  Future<FfiFileDiff> getFileDiff({
    String? opId,
    required String machineId,
    required String root,
    required String path,
    required bool isUntracked,
    required bool hasHead,
  }) async {
    if (fileDiffOverride != null) return fileDiffOverride!;
    return FfiFileDiff(
      path: path,
      lines: const <FfiDiffLine>[
        FfiDiffLine(kind: '@', text: '@@ -1,1 +1,2 @@'),
        FfiDiffLine(kind: '+', lineNumber: 2, text: '    jitter = True'),
      ],
      truncated: false,
      isBinary: false,
    );
  }

  @override
  Future<FfiCommitResult> gitCommitAll({
    String? opId,
    required String machineId,
    required String root,
    required String message,
  }) async {
    recordedCommits.add((machineId: machineId, root: root, message: message));
    return FfiCommitResult(hash: '9f8e7d6', summary: '[main 9f8e7d6] $message');
  }

  @override
  Future<List<FfiWorktreeInfo>> listWorktrees({
    String? opId,
    required String machineId,
    required String folder,
  }) async {
    if (worktreesOverride != null) return worktreesOverride!;
    return <FfiWorktreeInfo>[
      FfiWorktreeInfo(
        path: folder,
        branch: 'main',
        isMain: true,
        committedAtUnix: BigInt.from(1_760_000_000),
      ),
    ];
  }

  @override
  Future<FfiWorktreeInfo> createWorktree({
    String? opId,
    required String machineId,
    required String repoFolder,
    required String branch,
    String? baseRef,
    String? worktreeRootOverride,
  }) async {
    recordedWorktreeCreates.add((
      machineId: machineId,
      repoFolder: repoFolder,
      branch: branch,
      baseRef: baseRef,
      override: worktreeRootOverride,
    ));
    return FfiWorktreeInfo(
      path: '$repoFolder-$branch',
      branch: branch,
      isMain: false,
      committedAtUnix: BigInt.zero,
    );
  }

  @override
  Future<String> openWorktree({
    required String machineId,
    required String worktreePath,
    String? mainRepoPath,
  }) async {
    recordedWorktreeOpens.add((
      machineId: machineId,
      worktreePath: worktreePath,
      mainRepoPath: mainRepoPath,
    ));
    return '$machineId/s-wt-${_nextId++}';
  }

  @override
  Future<FfiWorktreeRemovalCheck> inspectWorktreeRemoval({
    String? opId,
    required String machineId,
    required String worktreePath,
  }) async {
    final override = removalChecksByPath[worktreePath];
    if (override != null) return override;
    return FfiWorktreeRemovalCheck(
      repoMain: '/home/demo/lumen-api',
      worktreeTop: worktreePath,
      isLinked: true,
      dirty: false,
      hasSubmodules: false,
      unpushedSubmodules: const <String>[],
    );
  }

  @override
  Future<void> removeWorktree({
    String? opId,
    required String machineId,
    required String worktreePath,
    required bool force,
  }) async {
    recordedWorktreeRemovals.add((
      machineId: machineId,
      worktreePath: worktreePath,
      force: force,
    ));
    worktreesOverride = worktreesOverride
        ?.where((w) => w.path != worktreePath)
        .toList(growable: false);
  }

  @override
  Future<FfiKnownAgentsBundle> getKnownAgentsAndTemplates({
    String? opId,
    required String machineId,
    required bool forceRefresh,
  }) async {
    recordedAgentsRefreshFlags.add(forceRefresh);
    if (agentsBundleOverride != null) return agentsBundleOverride!;
    return const FfiKnownAgentsBundle(
      agents: <FfiKnownAgent>[
        FfiKnownAgent(
          key: 'claude',
          name: 'Claude Code',
          tint: true,
          run: <String>['claude'],
          installed: true,
        ),
        FfiKnownAgent(
          key: 'codex',
          name: 'Codex',
          tint: true,
          run: <String>['codex'],
          installed: true,
        ),
        FfiKnownAgent(
          key: 'pi',
          name: 'pi',
          tint: true,
          run: <String>['pi'],
          installed: true,
        ),
      ],
      templates: <FfiTemplateInfo>[
        FfiTemplateInfo(
          name: 'reviewer',
          description: 'Code review assistant',
          command: 'claude --role reviewer',
        ),
      ],
      fromCache: false,
      stale: false,
    );
  }

  @override
  Future<String> runNewTerminalOrAgent({
    required String machineId,
    required String cwd,
    required List<String> argv,
    String? name,
    String? spaceId,
    String? tabId,
  }) async {
    recordedLaunchedRuns.add((
      machineId: machineId,
      cwd: cwd,
      argv: argv,
      name: name,
      spaceId: spaceId,
    ));
    return '$machineId/t${_nextId++}';
  }

  @override
  Future<bool> cancelRemoteOp({required String opId}) async {
    cancelledRemoteOps.add(opId);
    return true;
  }

  @override
  Future<String?> getComposeDraft({
    required String machineId,
    required String terminalAddr,
  }) async =>
      _drafts['$machineId/$terminalAddr'];

  @override
  Future<void> saveComposeDraft({
    required String machineId,
    required String terminalAddr,
    required String text,
  }) async {
    final key = '$machineId/$terminalAddr';
    if (text.isEmpty) {
      _drafts.remove(key);
    } else {
      _drafts[key] = text;
    }
  }

  @override
  Future<void> updatePreferences({required FfiUserPreferences prefs}) async {
    _preferences = prefs;
    _emitSnapshot();
  }

  @override
  Future<String> exportConfigJson() async => jsonEncode(<String, Object?>{
        'format_version': 1,
        'jump_hosts': _jumpHosts.length,
        'ssh_profiles': _sshProfiles.length,
      });

  @override
  Future<void> importConfigJson({required String jsonText}) async {
    recordedImportedJson.add(jsonText);
  }

  Future<void> dispose() async {
    await _snapshotCtrl.close();
    await _frameCtrl.close();
    await _alertCtrl.close();
    await _hostKeyCtrl.close();
    await _authCtrl.close();
  }
}
