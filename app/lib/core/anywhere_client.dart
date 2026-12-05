import 'dart:async';
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart';

import '../bridge/types.dart';
import '../l10n/app_localizations.dart';
import '../platform/platform_services.dart';
import '../theme/anywhere_theme.dart';
import 'credential_coordinator.dart';
import 'default_preferences.dart';

export '../bridge/types.dart';
export '../platform/platform_services.dart';
export 'credential_coordinator.dart';
export 'default_preferences.dart';

/// Convenience copy & zoom helpers for immutable [FfiUserPreferences].
extension FfiUserPreferencesX on FfiUserPreferences {
  FfiUserPreferences copyWith({
    FfiThemePreset? themePreset,
    String? ghosttyScheme,
    String? fontFamily,
    double? fontSize,
    bool? ligatures,
    bool? highContrast,
    double? scrollSpeed,
    List<FfiAgentLaunchArg>? agentLaunchArgs,
    bool? alertSoundEnabled,
    bool? alertMuted,
    FfiVoiceEngine? voiceEngine,
    bool? voiceOfflineWifiOnly,
    String? defaultWorktreeDir,
    bool? demoMode,
    String? locale,
  }) {
    return FfiUserPreferences(
      themePreset: themePreset ?? this.themePreset,
      ghosttyScheme: ghosttyScheme ?? this.ghosttyScheme,
      fontFamily: fontFamily ?? this.fontFamily,
      fontSize: fontSize ?? this.fontSize,
      ligatures: ligatures ?? this.ligatures,
      highContrast: highContrast ?? this.highContrast,
      scrollSpeed: scrollSpeed ?? this.scrollSpeed,
      agentLaunchArgs: agentLaunchArgs ?? this.agentLaunchArgs,
      alertSoundEnabled: alertSoundEnabled ?? this.alertSoundEnabled,
      alertMuted: alertMuted ?? this.alertMuted,
      voiceEngine: voiceEngine ?? this.voiceEngine,
      voiceOfflineWifiOnly: voiceOfflineWifiOnly ?? this.voiceOfflineWifiOnly,
      defaultWorktreeDir: defaultWorktreeDir ?? this.defaultWorktreeDir,
      demoMode: demoMode ?? this.demoMode,
      locale: locale ?? this.locale,
    );
  }

  FfiUserPreferences withClampedFontSize(double nextSize) {
    final clamped =
        nextSize.clamp(kMinTerminalFontSize, kMaxTerminalFontSize).toDouble();
    return copyWith(fontSize: clamped);
  }
}

/// Abstract client boundary between Flutter UI and the Rust Core (live FRB or in-memory fake).
abstract class AnywhereClient {
  // ---- Lifecycle & Initialization ----
  String vtLibraryVersion();

  Future<FfiAppSnapshot> initCore({required String dbPath});

  Future<void> shutdownCore();

  Future<FfiAppSnapshot> getSnapshot();

  Future<FfiAppSnapshot> enableDemoMode();

  Future<FfiAppSnapshot> disableDemoMode();

  Future<void> appLifecycleChanged({required FfiLifecycleInput state});

  Future<void> networkConnectivityChanged({required bool online});

  Future<void> tickLifecycle();

  // ---- Streams ----
  Stream<FfiAppSnapshot> subscribeAppSnapshots();

  Stream<FfiTerminalFrame> subscribeTerminalFrames();

  Stream<FfiAlertEvent> subscribeAlerts();

  Stream<FfiHostKeyPrompt> subscribeHostKeyPrompts();

  Stream<FfiAuthPrompt> subscribeAuthPrompts();

  // ---- Machines / Jump Hosts / Credentials / SSH ----
  Future<List<FfiJumpHostRecord>> listJumpHosts();

  Future<void> upsertJumpHost({required FfiJumpHostRecord record});

  Future<bool> deleteJumpHost({required String id});

  Future<List<FfiEasyTierNetworkRecord>> listEasyTierNetworks();

  Future<void> upsertEasyTierNetwork({
    required FfiEasyTierNetworkRecord record,
  });

  Future<bool> deleteEasyTierNetwork({required String id});

  Future<List<FfiSshProfileRecord>> listSshProfiles();

  Future<void> upsertSshProfile({required FfiSshProfileRecord record});

  Future<bool> deleteSshProfile({required String id});

  Future<List<FfiSshCredentialMetaRecord>> listCredentialMeta();

  Future<void> upsertCredentialMeta({
    required FfiSshCredentialMetaRecord record,
  });

  Future<bool> deleteCredentialMeta({required String slotId});

  Future<List<String>> listKnownHosts();

  Future<void> addKnownHost({required String line});

  Future<bool> deleteKnownHost({required String line});

  Future<void> connectMachine({
    required String machineId,
    FfiConnectCredentials? credentials,
  });

  Future<void> disconnectMachine({
    required String machineId,
    bool rebuilt = false,
  });

  Future<void> reconnectAll();

  Future<bool> resolveHostKeyPrompt({
    required String requestId,
    required FfiHostKeyDecision decision,
  });

  Future<bool> resolveAuthPrompt({
    required String requestId,
    required FfiAuthResponse response,
  });

  Future<FfiGeneratedKeyPair> generateSshKeypair({
    required FfiKeyAlgorithm algorithm,
    required String comment,
    String? passphrase,
  });

  Future<FfiCertificateInfo> inspectSshCertificate({
    required String certOpenssh,
    BigInt? nowUnix,
  });

  Future<FfiCertificateInfo> verifyCertificateMatchesKey({
    required String certOpenssh,
    required String privateKeyPem,
    String? passphrase,
    BigInt? nowUnix,
  });

  Future<FfiSshConfigImportResult> parseSshConfigText({required String text});

  Future<List<FfiDiscoveredMachine>> discoverMachines({
    required String machineId,
  });

  Future<List<FfiHostReadinessIssue>> checkHostReadiness({
    required String machineId,
  });

  // ---- Navigation / Inbox / Spaces / Tabs / Panes / Sub-agents ----
  Future<bool> setActivePane({required String paneId});

  Future<void> setInboxSort({required FfiInboxSortMode mode});

  Future<void> setIdleCollapsed({required bool collapsed});

  Future<void> markSeen({required String qualifiedTerminal});

  Future<void> markUnread({required String qualifiedTerminal});

  Future<void> togglePinned({
    required String qualifiedTerminal,
    required bool pinned,
  });

  Future<bool> toggleSettled({required String tabId});

  Future<String?> agentNext();

  Future<String?> agentPrev();

  Future<String> spaceCreate({
    required String machineId,
    required String name,
    required String folder,
    required List<String> argv,
    required FfiSpaceColor color,
    String? emoji,
    String? worktreeParentId,
  });

  Future<void> spaceRename({required String spaceId, required String newName});

  Future<void> spaceRecolor({
    required String spaceId,
    required FfiSpaceColor color,
    String? emoji,
  });

  Future<void> spaceReorder({
    required String spaceId,
    required int index1Based,
  });

  Future<void> spaceDelete({required String spaceId});

  Future<String> tabCreate({
    required String spaceId,
    required String name,
    required List<String> argv,
  });

  Future<void> tabRename({required String tabId, required String newName});

  Future<void> tabMove({required String tabId, required int index1Based});

  Future<void> tabClose({required String tabId});

  Future<bool> tabSelect({required String tabId});

  Future<FfiReopenedTab> reopenRecent();

  Future<String> paneSplit({
    required String targetPaneId,
    required FfiLayoutAxis axis,
    required List<String> argv,
  });

  Future<void> paneSwap({required String paneA, required String paneB});

  Future<void> paneMove({
    required String sourcePaneId,
    required String targetPaneId,
    FfiPaneEdge? edge,
  });

  Future<void> paneRename({required String paneId, required String name});

  Future<void> paneClose({required String paneId});

  Future<void> subAgentPeek({required String qualifiedTerminal});

  Future<void> subAgentClearPeek();

  Future<String> subAgentKeep({
    required String qualifiedTerminal,
    required FfiKeepPlacement placement,
  });

  Future<bool> subAgentPark({required String qualifiedTerminal});

  Future<FfiTerminalFrame> terminalShow({
    required String machineId,
    required String terminalAddr,
    required int cols,
    required int rows,
  });

  // ---- Terminal IO & Inspection ----
  Future<FfiTerminalFrame> attachTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiAttachMode mode,
    required int cols,
    required int rows,
  });

  Future<bool> detachTerminal({
    required String machineId,
    required String terminalAddr,
  });

  Future<FfiTerminalFrameDelta> setTerminalMode({
    required String machineId,
    required String terminalAddr,
    required FfiAttachMode mode,
    required int cols,
    required int rows,
  });

  Future<FfiTerminalFrameDelta> resizeTerminal({
    required String machineId,
    required String terminalAddr,
    required int cols,
    required int rows,
    required int cellWidthPx,
    required int cellHeightPx,
  });

  Future<List<FfiTerminalFrame>> attachOverviewThumbnails({
    required String machineId,
    required List<String> terminalAddrs,
    required int cols,
    required int rows,
  });

  Future<void> clearOverviewThumbnails();

  Future<void> setTerminalTheme({required FfiTerminalTheme theme});

  Future<FfiSendResult> sendTerminalText({
    required String machineId,
    required String terminalAddr,
    required String text,
    bool force = false,
  });

  Future<FfiKeysResult> sendTerminalKeys({
    required String machineId,
    required String terminalAddr,
    required List<String> keys,
  });

  Future<Uint8List> sendTerminalKeyEvent({
    required String machineId,
    required String terminalAddr,
    required FfiKeyInput input,
  });

  Future<void> sendTerminalBytes({
    required String machineId,
    required String terminalAddr,
    required List<int> bytes,
  });

  Future<Uint8List> pasteTerminalText({
    required String machineId,
    required String terminalAddr,
    required String text,
  });

  Future<FfiPutResult> pasteTerminalImage({
    required String machineId,
    required String terminalAddr,
    required String filename,
    required List<int> bytes,
    required bool pastePath,
  });

  Future<FfiTerminalFrameDelta> scrollTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiScrollCommand command,
  });

  Future<FfiInterruptResult> interruptTerminal({
    required String machineId,
    required String terminalAddr,
    double? timeoutSecs,
  });

  Future<FfiSearchState> searchTerminal({
    required String machineId,
    required String terminalAddr,
    String? query,
  });

  Future<FfiSearchStepResult> searchNext({
    required String machineId,
    required String terminalAddr,
  });

  Future<FfiSearchStepResult> searchPrev({
    required String machineId,
    required String terminalAddr,
  });

  Future<String?> selectTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiSelectionCommand command,
  });

  Future<FfiLinkHit?> hitTestTerminalLink({
    required String machineId,
    required String terminalAddr,
    required int col,
    required int row,
  });

  Future<FfiKittyTickResult> tickKittyAnimations({required BigInt nowMs});

  Future<FfiKittyImageFrame?> getKittyImageFrame({
    required String machineId,
    required String terminalAddr,
    required int imageId,
  });

  // ---- Remote Ops ----
  Future<FfiDirectoryListing> listRemoteDirectory({
    String? opId,
    required String machineId,
    required String root,
    required String relPath,
    required int totalSoFar,
  });

  Future<FfiFilePreview> previewRemoteFile({
    String? opId,
    required String machineId,
    required String path,
  });

  Future<FfiRepoStatus> getRepoStatus({
    String? opId,
    required String machineId,
    required String cwd,
  });

  Future<FfiFileDiff> getFileDiff({
    String? opId,
    required String machineId,
    required String root,
    required String path,
    required bool isUntracked,
    required bool hasHead,
  });

  Future<FfiCommitResult> gitCommitAll({
    String? opId,
    required String machineId,
    required String root,
    required String message,
  });

  Future<List<FfiWorktreeInfo>> listWorktrees({
    String? opId,
    required String machineId,
    required String folder,
  });

  Future<FfiWorktreeInfo> createWorktree({
    String? opId,
    required String machineId,
    required String repoFolder,
    required String branch,
    String? baseRef,
    String? worktreeRootOverride,
  });

  Future<String> openWorktree({
    required String machineId,
    required String worktreePath,
    String? mainRepoPath,
  });

  Future<FfiWorktreeRemovalCheck> inspectWorktreeRemoval({
    String? opId,
    required String machineId,
    required String worktreePath,
  });

  Future<void> removeWorktree({
    String? opId,
    required String machineId,
    required String worktreePath,
    required bool force,
  });

  Future<FfiKnownAgentsBundle> getKnownAgentsAndTemplates({
    String? opId,
    required String machineId,
    required bool forceRefresh,
  });

  Future<String> runNewTerminalOrAgent({
    required String machineId,
    required String cwd,
    required List<String> argv,
    String? name,
    String? spaceId,
    String? tabId,
  });

  Future<bool> cancelRemoteOp({required String opId});

  // ---- Drafts, Preferences, Config ----
  Future<String?> getComposeDraft({
    required String machineId,
    required String terminalAddr,
  });

  Future<void> saveComposeDraft({
    required String machineId,
    required String terminalAddr,
    required String text,
  });

  Future<void> updatePreferences({required FfiUserPreferences prefs});

  Future<String> exportConfigJson();

  Future<void> importConfigJson({required String jsonText});
}

class _TerminalFrameBuffer {
  _TerminalFrameBuffer(this.latestFrame) {
    _applyRows(latestFrame);
  }

  FfiTerminalFrame latestFrame;
  final Map<int, FfiDirtyRow> rowsByY = <int, FfiDirtyRow>{};
  int revision = 1;
  FfiTerminalFrame? _mergedCache;

  void update(FfiTerminalFrame next) {
    final prev = latestFrame.delta;
    final d = next.delta;
    final reset = d.dirty == FfiDirtyKind.full ||
        prev.cols != d.cols ||
        prev.rows != d.rows;
    latestFrame = next;
    if (reset) {
      rowsByY.clear();
    }
    _applyRows(next);
    revision++;
    _mergedCache = null;
  }

  void _applyRows(FfiTerminalFrame frame) {
    final maxRows = frame.delta.rows;
    for (final row in frame.delta.dirtyRows) {
      if (row.y >= 0 && row.y < maxRows) {
        rowsByY[row.y] = row;
      }
    }
  }

  FfiTerminalFrame materializeFullFrame() {
    final cached = _mergedCache;
    if (cached != null) return cached;
    final d = latestFrame.delta;
    final sortedKeys = rowsByY.keys.toList()..sort();
    final built = FfiTerminalFrame(
      machineId: latestFrame.machineId,
      terminalAddr: latestFrame.terminalAddr,
      isThumbnail: latestFrame.isThumbnail,
      delta: FfiTerminalFrameDelta(
        dirty: FfiDirtyKind.full,
        cols: d.cols,
        rows: d.rows,
        defaultFg: d.defaultFg,
        defaultBg: d.defaultBg,
        cursorColor: d.cursorColor,
        cursor: d.cursor,
        dirtyRows: sortedKeys.map((y) => rowsByY[y]!).toList(growable: false),
        hyperlinks: d.hyperlinks,
        selectionRanges: d.selectionRanges,
        searchMatches: d.searchMatches,
        scrollOffset: d.scrollOffset,
        totalLines: d.totalLines,
        isAltScreen: d.isAltScreen,
        imagePlacementsGeneration: d.imagePlacementsGeneration,
        imagePlacements: d.imagePlacements,
        kittyFrames: d.kittyFrames,
        removedImageIds: d.removedImageIds,
      ),
      clipboardWrites: latestFrame.clipboardWrites,
      notifications: latestFrame.notifications,
      bellCount: latestFrame.bellCount,
      streamClosed: latestFrame.streamClosed,
    );
    _mergedCache = built;
    return built;
  }
}

class _ObservableValueNotifier<T> extends ValueNotifier<T> {
  _ObservableValueNotifier(super.value);

  bool get isObserved => hasListeners;
}

class _TerminalFrameNotifier extends ValueNotifier<FfiTerminalFrame?> {
  _TerminalFrameNotifier(super.value);

  bool get isObserved => hasListeners;

  void emit(FfiTerminalFrame? next) {
    if (identical(value, next) && next == null) return;
    if (value == next) {
      notifyListeners();
    } else {
      value = next;
    }
  }
}

/// Tracks a single active remote operation ID for a UI scope, automatically
/// cancelling superseded operations on start and in-flight operations on dispose.
class RemoteOpScope {
  RemoteOpScope(this._controller);

  final AnywhereController _controller;
  int _counter = 0;
  String? _activeOpId;
  bool _disposed = false;

  String? get activeOpId => _activeOpId;

  bool get isBusy => _activeOpId != null;

  /// Generates a monotonic op ID, cancelling any previously active operation.
  String start(String prefix) {
    final previous = _activeOpId;
    if (previous != null) {
      unawaited(_controller.client.cancelRemoteOp(opId: previous));
    }
    final next = '$prefix-${++_counter}';
    _activeOpId = next;
    return next;
  }

  /// Clears [opId] if it is still the active operation.
  void finish(String opId) {
    if (_activeOpId == opId) {
      _activeOpId = null;
    }
  }

  /// Runs [action] under a fresh op ID (cancelling any superseded op) and
  /// guarantees [finish] runs whether [action] succeeds or throws.
  Future<T> run<T>(
    String prefix,
    Future<T> Function(String opId) action,
  ) async {
    final opId = start(prefix);
    try {
      return await action(opId);
    } finally {
      finish(opId);
    }
  }

  /// Cancels the currently active remote operation, if any.
  Future<void> cancelActive() async {
    final opId = _activeOpId;
    if (opId == null) return;
    _activeOpId = null;
    await _controller.client.cancelRemoteOp(opId: opId);
  }

  /// Cancels any in-flight remote operation when the owning widget disposes.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final opId = _activeOpId;
    _activeOpId = null;
    if (opId != null) {
      unawaited(_controller.client.cancelRemoteOp(opId: opId));
    }
  }
}

/// Top-level reactive state coordinator binding [AnywhereClient] streams and
/// [PlatformServices] into scoped [ValueListenable]s so high-frequency Terminal
/// frames only repaint their target canvas.
class AnywhereController {
  AnywhereController({
    required this.client,
    required this.platform,
  });

  final AnywhereClient client;
  final PlatformServices platform;
  late final CredentialCoordinator credentials = CredentialCoordinator(this);

  FfiAppSnapshot? _snapshot;
  bool _initialized = false;
  bool _disposed = false;

  final ValueNotifier<FfiAppSnapshot?> _snapshotNotifier =
      ValueNotifier<FfiAppSnapshot?>(null);
  final ValueNotifier<FfiThemePreset> _themePresetNotifier =
      ValueNotifier<FfiThemePreset>(FfiThemePreset.system);
  final ValueNotifier<String> _localeNotifier = ValueNotifier<String>('');
  final ValueNotifier<List<FfiAlertEvent>> _alertsNotifier =
      ValueNotifier<List<FfiAlertEvent>>(const <FfiAlertEvent>[]);
  final ValueNotifier<FfiHostKeyPrompt?> _hostKeyPromptNotifier =
      ValueNotifier<FfiHostKeyPrompt?>(null);
  final ValueNotifier<FfiAuthPrompt?> _authPromptNotifier =
      ValueNotifier<FfiAuthPrompt?>(null);
  final _ObservableValueNotifier<Map<String, List<FfiHostReadinessIssue>>>
      _hostReadinessNotifier =
      _ObservableValueNotifier<Map<String, List<FfiHostReadinessIssue>>>(
    const <String, List<FfiHostReadinessIssue>>{},
  );

  final Map<String, List<FfiHostReadinessIssue>> _readinessByMachine =
      <String, List<FfiHostReadinessIssue>>{};
  final Set<String> _checkedReadiness = <String>{};
  final Set<String> _inFlightReadiness = <String>{};
  final Map<String, int> _readinessEpoch = <String, int>{};
  final Map<String, FfiMachineConnectionState> _lastMachineStates =
      <String, FfiMachineConnectionState>{};

  final Map<String, _TerminalFrameBuffer> _activeBuffers =
      <String, _TerminalFrameBuffer>{};
  final Map<String, _TerminalFrameBuffer> _thumbnailBuffers =
      <String, _TerminalFrameBuffer>{};
  final Map<String, _TerminalFrameNotifier> _activeFrameNotifiers =
      <String, _TerminalFrameNotifier>{};
  final Map<String, _TerminalFrameNotifier> _thumbnailFrameNotifiers =
      <String, _TerminalFrameNotifier>{};
  final Map<String, Map<int, FfiKittyImageFrame>> _kittyCache =
      <String, Map<int, FfiKittyImageFrame>>{};
  Timer? _kittyAnimTimer;
  String? _focusedTerminalKey;

  final List<FfiAlertEvent> _alertQueue = <FfiAlertEvent>[];
  final List<FfiHostKeyPrompt> _hostKeyPrompts = <FfiHostKeyPrompt>[];
  final List<FfiAuthPrompt> _authPrompts = <FfiAuthPrompt>[];

  final List<StreamSubscription<dynamic>> _subs =
      <StreamSubscription<dynamic>>[];
  Future<void> _lifecycleQueue = Future<void>.value();
  bool _lastReportedNetworkOnline = true;
  final Set<String> _userDisconnectedMachines = <String>{};
  final Set<String> _vaultReconnectInFlight = <String>{};

  bool get isInitialized => _initialized;

  FfiAppSnapshot? get snapshot => _snapshot;

  ValueListenable<FfiAppSnapshot?> get snapshotListenable => _snapshotNotifier;

  ValueListenable<FfiThemePreset> get themePresetListenable =>
      _themePresetNotifier;

  /// Stored UI language code; empty follows the device.
  ValueListenable<String> get localeListenable => _localeNotifier;

  ValueListenable<List<FfiAlertEvent>> get alertsListenable => _alertsNotifier;

  ValueListenable<FfiHostKeyPrompt?> get hostKeyPromptListenable =>
      _hostKeyPromptNotifier;

  ValueListenable<FfiAuthPrompt?> get authPromptListenable =>
      _authPromptNotifier;

  ValueListenable<Map<String, List<FfiHostReadinessIssue>>>
      get hostReadinessListenable => _hostReadinessNotifier;

  Map<String, List<FfiHostReadinessIssue>> get readinessByMachine =>
      _hostReadinessNotifier.value;

  List<FfiHostReadinessIssue> hostReadinessFor(String machineId) =>
      _readinessByMachine[machineId] ?? const <FfiHostReadinessIssue>[];

  List<FfiAlertEvent> get pendingAlerts =>
      List<FfiAlertEvent>.unmodifiable(_alertQueue);

  List<FfiHostKeyPrompt> get pendingHostKeyPrompts =>
      List<FfiHostKeyPrompt>.unmodifiable(_hostKeyPrompts);

  List<FfiAuthPrompt> get pendingAuthPrompts =>
      List<FfiAuthPrompt>.unmodifiable(_authPrompts);

  FfiHostKeyPrompt? get currentHostKeyPrompt =>
      _hostKeyPrompts.isEmpty ? null : _hostKeyPrompts.first;

  FfiAuthPrompt? get currentAuthPrompt =>
      _authPrompts.isEmpty ? null : _authPrompts.first;

  String _termKey(String machineId, String terminalAddr) =>
      '$machineId/$terminalAddr';

  FfiTerminalFrame? activeFrameFor(String machineId, String terminalAddr) =>
      _activeBuffers[_termKey(machineId, terminalAddr)]?.materializeFullFrame();

  FfiTerminalFrame? thumbnailFrameFor(String machineId, String terminalAddr) =>
      _thumbnailBuffers[_termKey(machineId, terminalAddr)]
          ?.materializeFullFrame();

  /// Returns the live accumulated row map maintained in-place for
  /// `(machineId, terminalAddr, isThumbnail)` so canvases read directly
  /// without copying or rebuilding a second map.
  Map<int, FfiDirtyRow>? frameRowsFor(
    String machineId,
    String terminalAddr, {
    bool isThumbnail = false,
  }) {
    final key = _termKey(machineId, terminalAddr);
    final map = isThumbnail ? _thumbnailBuffers : _activeBuffers;
    return map[key]?.rowsByY;
  }

  /// Monotonic per-terminal frame revision incremented on every frame update.
  int frameRevisionFor(
    String machineId,
    String terminalAddr, {
    bool isThumbnail = false,
  }) {
    final key = _termKey(machineId, terminalAddr);
    final map = isThumbnail ? _thumbnailBuffers : _activeBuffers;
    return map[key]?.revision ?? 0;
  }

  /// Returns a lazily-allocated [ValueListenable] notified exclusively when
  /// frames arrive for `(machineId, terminalAddr, isThumbnail)`.
  ValueListenable<FfiTerminalFrame?> frameListenableFor(
    String machineId,
    String terminalAddr, {
    bool isThumbnail = false,
  }) {
    final key = _termKey(machineId, terminalAddr);
    final notifierMap =
        isThumbnail ? _thumbnailFrameNotifiers : _activeFrameNotifiers;
    final bufferMap = isThumbnail ? _thumbnailBuffers : _activeBuffers;
    return notifierMap.putIfAbsent(
      key,
      () => _TerminalFrameNotifier(bufferMap[key]?.latestFrame),
    );
  }

  Map<int, FfiKittyImageFrame> kittyFramesFor(
    String machineId,
    String terminalAddr,
  ) =>
      Map<int, FfiKittyImageFrame>.unmodifiable(
        _kittyCache[_termKey(machineId, terminalAddr)] ??
            const <int, FfiKittyImageFrame>{},
      );

  /// Initializes Rust Core, subscribes to all 5 FFI streams, and binds platform lifecycle & network.
  Future<FfiAppSnapshot> initialize({required String dbPath}) async {
    final initial = await client.initCore(dbPath: dbPath);
    _initialized = true;
    _applySnapshot(initial);
    _bindStreams();
    return initial;
  }

  void _applySnapshot(FfiAppSnapshot snap) {
    if (_disposed) return;
    _snapshot = snap;
    _reconcileHostReadinessWithSnapshot(snap);
    _snapshotNotifier.value = snap;
    final nextPreset = snap.preferences.themePreset;
    if (_themePresetNotifier.value != nextPreset) {
      _themePresetNotifier.value = nextPreset;
    }
    _localeNotifier.value = snap.preferences.locale;
  }

  void _reconcileHostReadinessWithSnapshot(FfiAppSnapshot snap) {
    final currentStates = <String, FfiMachineConnectionState>{
      for (final m in snap.machines) m.machineId: m.state,
    };
    var changed = false;
    final trackedIds = <String>{
      ..._lastMachineStates.keys,
      ..._readinessByMachine.keys,
      ..._checkedReadiness,
      ...currentStates.keys,
    };
    for (final id in trackedIds) {
      final prev = _lastMachineStates[id];
      final next = currentStates[id];
      final leftConnected = prev == FfiMachineConnectionState.connected &&
          next != FfiMachineConnectionState.connected;
      final removed = next == null;
      if (removed) {
        _userDisconnectedMachines.remove(id);
      }
      if (leftConnected || removed) {
        _checkedReadiness.remove(id);
        _readinessEpoch[id] = (_readinessEpoch[id] ?? 0) + 1;
        if (_readinessByMachine.remove(id) != null) {
          changed = true;
        }
      }
    }
    _lastMachineStates
      ..clear()
      ..addAll(currentStates);
    if (changed) {
      _publishHostReadiness();
    }
    if (_hostReadinessNotifier.isObserved) {
      for (final m in snap.machines) {
        if (m.state == FfiMachineConnectionState.connected &&
            !_checkedReadiness.contains(m.machineId) &&
            !_inFlightReadiness.contains(m.machineId)) {
          unawaited(
            ensureHostReadiness(m.machineId).catchError(
              (_) => const <FfiHostReadinessIssue>[],
            ),
          );
        }
      }
    }
  }

  void _publishHostReadiness() {
    if (_disposed) return;
    _hostReadinessNotifier.value =
        Map<String, List<FfiHostReadinessIssue>>.unmodifiable(
      <String, List<FfiHostReadinessIssue>>{
        for (final entry in _readinessByMachine.entries)
          entry.key: List<FfiHostReadinessIssue>.unmodifiable(entry.value),
      },
    );
  }

  /// Checks host readiness for [machineId] if not already checked successfully.
  /// Transient errors are NOT cached so subsequent calls retry automatically.
  Future<List<FfiHostReadinessIssue>> ensureHostReadiness(String machineId) =>
      _loadHostReadiness(machineId, force: false);

  /// Forces a fresh host readiness check for [machineId].
  Future<List<FfiHostReadinessIssue>> refreshHostReadiness(String machineId) =>
      _loadHostReadiness(machineId, force: true);

  /// Checks readiness for all currently connected machines not yet checked.
  Future<void> ensureConnectedHostReadiness() async {
    final machines = _snapshot?.machines ?? const <FfiMachineStatus>[];
    for (final m in machines) {
      if (m.state != FfiMachineConnectionState.connected) continue;
      if (_checkedReadiness.contains(m.machineId) ||
          _inFlightReadiness.contains(m.machineId)) {
        continue;
      }
      try {
        await ensureHostReadiness(m.machineId);
      } catch (_) {
        // Leave unchecked so the next snapshot or refresh retries cleanly.
      }
    }
  }

  /// Re-checks readiness for all currently connected machines.
  Future<void> refreshConnectedHostReadiness() async {
    final machines = _snapshot?.machines ?? const <FfiMachineStatus>[];
    for (final m in machines) {
      if (m.state != FfiMachineConnectionState.connected) continue;
      try {
        await refreshHostReadiness(m.machineId);
      } catch (_) {
        // Leave unchecked so a subsequent refresh retries cleanly.
      }
    }
  }

  Future<List<FfiHostReadinessIssue>> _loadHostReadiness(
    String machineId, {
    required bool force,
  }) async {
    if (!force && _checkedReadiness.contains(machineId)) {
      return hostReadinessFor(machineId);
    }
    if (_inFlightReadiness.contains(machineId)) {
      return hostReadinessFor(machineId);
    }
    final epoch = _readinessEpoch[machineId] ?? 0;
    _inFlightReadiness.add(machineId);
    try {
      final issues = await client.checkHostReadiness(machineId: machineId);
      if (_disposed || (_readinessEpoch[machineId] ?? 0) != epoch) {
        return const <FfiHostReadinessIssue>[];
      }
      _checkedReadiness.add(machineId);
      _readinessByMachine[machineId] = issues;
      _publishHostReadiness();
      return issues;
    } finally {
      _inFlightReadiness.remove(machineId);
    }
  }

  /// Marks an unread Inbox item seen and focuses its Pane.
  Future<void> openInboxItem(FfiInboxItem item) async {
    if (item.unread) {
      await client.markSeen(qualifiedTerminal: item.qualifiedTerminal);
    }
    await client.setActivePane(paneId: item.paneId);
  }

  void _bindStreams() {
    for (final sub in _subs) {
      sub.cancel();
    }
    _subs.clear();

    _subs.add(
      client.subscribeAppSnapshots().listen(_applySnapshot),
    );

    _subs.add(
      client.subscribeTerminalFrames().listen(_handleTerminalFrame),
    );

    _subs.add(
      client.subscribeAlerts().listen(_handleAlert),
    );

    _subs.add(
      client.subscribeHostKeyPrompts().listen((prompt) {
        if (_disposed) return;
        final alreadyQueued =
            _hostKeyPrompts.any((p) => p.requestId == prompt.requestId);
        if (!alreadyQueued) {
          _hostKeyPrompts.add(prompt);
          _hostKeyPromptNotifier.value = currentHostKeyPrompt;
        }
      }),
    );

    _subs.add(
      client.subscribeAuthPrompts().listen((prompt) {
        if (_disposed) return;
        final alreadyQueued =
            _authPrompts.any((p) => p.requestId == prompt.requestId);
        if (!alreadyQueued) {
          _authPrompts.add(prompt);
          _authPromptNotifier.value = currentAuthPrompt;
        }
      }),
    );

    _subs.add(
      platform.lifecycleBridge.stream.listen((phase) {
        _lifecycleQueue = _lifecycleQueue
            .then((_) => _handleLifecyclePhase(phase))
            .catchError((_) {});
      }),
    );

    _subs.add(
      platform.networkMonitor.stream.listen((status) {
        _lastReportedNetworkOnline = status.online;
        unawaited(
          client.networkConnectivityChanged(online: status.online).then((_) {
            if (status.online &&
                !_disposed &&
                platform.lifecycleBridge.current ==
                    AppLifecyclePhase.foregroundActive) {
              unawaited(_restoreUncachedVaultMachines());
            }
          }).catchError((_) {}),
        );
      }),
    );
  }

  Future<void> _handleLifecyclePhase(AppLifecyclePhase phase) async {
    if (_disposed || !_initialized) return;
    if (phase == AppLifecyclePhase.foregroundActive) {
      final online = await _refreshAndSyncNetwork();
      if (_disposed || !_initialized) return;
      await client.appLifecycleChanged(
        state: FfiLifecycleInput.foregroundActive,
      );
      if (online &&
          !_disposed &&
          _initialized &&
          platform.lifecycleBridge.current ==
              AppLifecyclePhase.foregroundActive) {
        unawaited(_restoreUncachedVaultMachines());
      }
      return;
    }
    final mapped = switch (phase) {
      AppLifecyclePhase.backgroundGrace => FfiLifecycleInput.backgroundGrace,
      AppLifecyclePhase.suspended => FfiLifecycleInput.suspended,
      AppLifecyclePhase.foregroundActive => FfiLifecycleInput.foregroundActive,
    };
    await client.appLifecycleChanged(state: mapped);
  }

  Future<bool> _refreshAndSyncNetwork() async {
    var online = _lastReportedNetworkOnline;
    try {
      final status = await platform.networkMonitor.refresh().timeout(
            const Duration(seconds: 2),
          );
      online = status.online;
    } catch (_) {
      // Fall back to the last observed connectivity state if the platform query fails.
    }
    if (_disposed || !_initialized) return false;
    if (online != _lastReportedNetworkOnline) {
      _lastReportedNetworkOnline = online;
      await client.networkConnectivityChanged(online: online);
    }
    return online;
  }

  Future<void> _restoreUncachedVaultMachines() async {
    if (_disposed || !_initialized || !_lastReportedNetworkOnline) return;
    final snap = await client.getSnapshot();
    if (_disposed || !_initialized) return;
    _applySnapshot(snap);

    final candidates = snap.machines
        .where(
          (m) =>
              m.enabled &&
              m.deduplicatedBy == null &&
              !_userDisconnectedMachines.contains(m.machineId) &&
              !_vaultReconnectInFlight.contains(m.machineId) &&
              (m.state == FfiMachineConnectionState.disconnected ||
                  m.state == FfiMachineConnectionState.suspended ||
                  m.state == FfiMachineConnectionState.degraded),
        )
        .map((m) => m.machineId)
        .toSet();
    if (candidates.isEmpty) return;

    final profiles = await client.listSshProfiles();
    final jumps = await client.listJumpHosts();
    final networks = await client.listEasyTierNetworks();
    if (_disposed || !_initialized) return;

    bool hasSlot(String? id) => id != null && id.trim().isNotEmpty;
    final jumpsWithVault = <String>{
      for (final j in jumps)
        if (hasSlot(j.credentialSlotId)) j.id,
    };
    final networksWithVault = <String>{
      for (final n in networks)
        if (hasSlot(n.secretSlotId)) n.id,
    };

    final targets = <String>[];
    for (final profile in profiles) {
      if (!profile.enabled || !candidates.contains(profile.id)) continue;
      final usesVault = hasSlot(profile.credentialSlotId) ||
          (profile.jumpHostId != null &&
              jumpsWithVault.contains(profile.jumpHostId)) ||
          (profile.easytierNetworkId != null &&
              networksWithVault.contains(profile.easytierNetworkId));
      if (!usesVault) continue;
      targets.add(profile.id);
    }
    if (targets.isEmpty) return;

    await Future.wait(
      targets.map((machineId) async {
        if (_disposed ||
            !_initialized ||
            _userDisconnectedMachines.contains(machineId) ||
            platform.lifecycleBridge.current !=
                AppLifecyclePhase.foregroundActive) {
          return;
        }
        if (!_vaultReconnectInFlight.add(machineId)) return;
        try {
          await credentials.connectMachine(machineId);
        } catch (_) {
          // Leave per-machine status diagnostics updated by the bridge; one failure must not block peers.
        } finally {
          _vaultReconnectInFlight.remove(machineId);
        }
      }),
    );
  }

  void _handleTerminalFrame(FfiTerminalFrame frame) {
    if (_disposed) return;
    final key = _termKey(frame.machineId, frame.terminalAddr);
    final isEmptyNoOp =
        frame.delta.dirty == FfiDirtyKind.clean && frame.delta.dirtyRows.isEmpty;

    // Update Kitty RGBA8888 decoded frame cache and evict removed IDs.
    final delta = frame.delta;
    final hasKittyChange =
        delta.kittyFrames.isNotEmpty || delta.removedImageIds.isNotEmpty;
    if (hasKittyChange) {
      final cache =
          _kittyCache.putIfAbsent(key, () => <int, FfiKittyImageFrame>{});
      for (final removedId in delta.removedImageIds) {
        cache.remove(removedId);
      }
      for (final img in delta.kittyFrames) {
        cache[img.imageId] = img;
      }
    }

    // Forward OSC 52 clipboard writes to platform clipboard marked sensitive,
    // strictly ignoring thumbnail frames and non-focused background terminals.
    final allowOsc52 = !frame.isThumbnail &&
        (_focusedTerminalKey == null || _focusedTerminalKey == key);
    if (allowOsc52) {
      for (final clip in frame.clipboardWrites) {
        final text = clip.text;
        if (!clip.clear && text != null && text.isNotEmpty) {
          unawaited(
            platform.mediaAndClipboard.writeClipboardText(text, sensitive: true),
          );
        }
      }
    }

    final bufferMap = frame.isThumbnail ? _thumbnailBuffers : _activeBuffers;
    final notifierMap =
        frame.isThumbnail ? _thumbnailFrameNotifiers : _activeFrameNotifiers;
    final existing = bufferMap[key];
    if (!isEmptyNoOp || existing == null) {
      if (existing == null) {
        bufferMap[key] = _TerminalFrameBuffer(frame);
      } else {
        existing.update(frame);
      }
    }
    if (!frame.isThumbnail) {
      _syncKittyAnimationTimer();
    }
    if (!isEmptyNoOp || existing == null || hasKittyChange) {
      notifierMap[key]?.emit(bufferMap[key]?.latestFrame);
    }
  }

  bool get _hasActiveKittyContent {
    for (final entry in _kittyCache.entries) {
      if (entry.value.isNotEmpty) return true;
    }
    for (final buffer in _activeBuffers.values) {
      if (buffer.latestFrame.delta.imagePlacements.isNotEmpty) return true;
    }
    return false;
  }

  void _syncKittyAnimationTimer() {
    if (_disposed ||
        !_hasActiveKittyContent ||
        PlatformDispatcher.instance.accessibilityFeatures.disableAnimations) {
      _kittyAnimTimer?.cancel();
      _kittyAnimTimer = null;
      return;
    }
    _scheduleKittyTick();
  }

  void _scheduleKittyTick([
    Duration delay = const Duration(milliseconds: 120),
  ]) {
    if (_disposed || !_hasActiveKittyContent) return;
    if (_kittyAnimTimer != null && _kittyAnimTimer!.isActive) return;
    _kittyAnimTimer = Timer(delay, () async {
      _kittyAnimTimer = null;
      if (_disposed || !_hasActiveKittyContent) return;
      if (PlatformDispatcher.instance.accessibilityFeatures.disableAnimations) {
        return;
      }
      try {
        final nowMs = BigInt.from(DateTime.now().millisecondsSinceEpoch);
        final res = await client.tickKittyAnimations(nowMs: nowMs);
        if (_disposed || !_hasActiveKittyContent) return;
        for (final frame in res.updatedFrames) {
          _handleTerminalFrame(frame);
        }
        final nextMs = res.nextDueMs;
        if (nextMs != null) {
          final deltaMs = (nextMs - nowMs).toInt().clamp(16, 1000);
          _scheduleKittyTick(Duration(milliseconds: deltaMs));
        }
      } catch (_) {
        // Ignore transient bridge errors during teardown.
      }
    });
  }

  /// Applies a freshly returned local frame delta (such as from scrolling) immediately
  /// so the canvas and gesture state stay in lockstep.
  void applyTerminalDelta({
    required String machineId,
    required String terminalAddr,
    required FfiTerminalFrameDelta delta,
  }) {
    if (_disposed) return;
    if (delta.dirty == FfiDirtyKind.clean && delta.dirtyRows.isEmpty) return;
    _handleTerminalFrame(
      FfiTerminalFrame(
        machineId: machineId,
        terminalAddr: terminalAddr,
        isThumbnail: false,
        delta: delta,
        clipboardWrites: const <FfiClipboardWriteEvent>[],
        notifications: const <FfiDesktopNotification>[],
        bellCount: BigInt.zero,
        streamClosed: false,
      ),
    );
  }

  void _handleAlert(FfiAlertEvent alert) {
    if (_disposed) return;
    _alertQueue.add(alert);
    if (_alertQueue.length > 32) {
      _alertQueue.removeAt(0);
    }
    final prefs = _snapshot?.preferences;
    final muted =
        (prefs?.alertMuted ?? false) || !(prefs?.alertSoundEnabled ?? true);
    final tone = alert.kind == FfiAlertKind.blocked
        ? AlertToneKind.blocked
        : AlertToneKind.done;
    unawaited(platform.soundAlertPlayer.playAlert(tone, muted: muted));
    _alertsNotifier.value = List<FfiAlertEvent>.unmodifiable(_alertQueue);
  }

  void dismissAlert(FfiAlertEvent alert) {
    if (_disposed) return;
    _alertQueue.remove(alert);
    _alertsNotifier.value = List<FfiAlertEvent>.unmodifiable(_alertQueue);
  }

  void clearAlerts() {
    if (_disposed) return;
    _alertQueue.clear();
    _alertsNotifier.value = const <FfiAlertEvent>[];
  }

  Future<bool> resolveHostKeyPrompt(
    String requestId,
    FfiHostKeyDecision decision,
  ) async {
    _hostKeyPrompts.removeWhere((p) => p.requestId == requestId);
    if (!_disposed) {
      _hostKeyPromptNotifier.value = currentHostKeyPrompt;
    }
    return client.resolveHostKeyPrompt(
      requestId: requestId,
      decision: decision,
    );
  }

  Future<bool> resolveAuthPrompt(
    String requestId,
    FfiAuthResponse response,
  ) async {
    _authPrompts.removeWhere((p) => p.requestId == requestId);
    if (!_disposed) {
      _authPromptNotifier.value = currentAuthPrompt;
    }
    return client.resolveAuthPrompt(requestId: requestId, response: response);
  }

  /// Resolves credentials dynamically from `CredentialVault` (target + optional Jump Host)
  /// and dials `machineId` without ever persisting private keys into SQLite.
  Future<void> connectMachineWithVault(String machineId) {
    _userDisconnectedMachines.remove(machineId);
    return credentials.connectMachine(machineId);
  }

  /// Explicitly disconnects `machineId` and suppresses automatic foreground
  /// reconnect until the user reconnects it manually.
  Future<void> disconnectMachine(String machineId, {bool rebuilt = false}) {
    _userDisconnectedMachines.add(machineId);
    return client.disconnectMachine(machineId: machineId, rebuilt: rebuilt);
  }

  /// Refreshes connectivity after a cold launch and reconnects saved enabled
  /// profiles backed by `CredentialVault` without prompting interactive-only profiles.
  Future<void> restoreConnectionsOnStartup() async {
    if (_disposed || !_initialized) return;
    final online = await _refreshAndSyncNetwork();
    if (!online || _disposed || !_initialized) return;
    await _restoreUncachedVaultMachines();
  }

  /// Strings for system prompts raised without a widget, in the chosen
  /// language (or the device's when it is supported, else English).
  AppLocalizations get systemLocalizations {
    final code = _snapshot?.preferences.locale ?? '';
    final language = code.isEmpty
        ? PlatformDispatcher.instance.locale.languageCode
        : code;
    final supported = AppLocalizations.supportedLocales.any(
      (locale) => locale.languageCode == language,
    );
    return lookupAppLocalizations(Locale(supported ? language : 'en'));
  }

  Future<FfiAppSnapshot> enableDemoMode() async {
    final snap = await client.enableDemoMode();
    _applySnapshot(snap);
    return snap;
  }

  Future<FfiAppSnapshot> disableDemoMode() async {
    final snap = await client.disableDemoMode();
    _clearBufferMap(_activeBuffers, _activeFrameNotifiers);
    _clearBufferMap(_thumbnailBuffers, _thumbnailFrameNotifiers);
    _kittyCache.clear();
    _syncKittyAnimationTimer();
    _applySnapshot(snap);
    return snap;
  }

  /// Persists the UI language (`''` follows the device, else `en` / `zh`).
  Future<void> updateLocale(String code) async {
    final current = _snapshot?.preferences ?? defaultUserPreferences();
    await client.updatePreferences(prefs: current.copyWith(locale: code));
  }

  /// Persists appearance preferences and immediately pushes the resolved
  /// [FfiTerminalTheme] to the Rust VT engine.
  Future<void> updateAppearance({
    FfiThemePreset? preset,
    String? ghosttyScheme,
  }) async {
    final current = _snapshot?.preferences ?? defaultUserPreferences();
    final nextPreference = preset ?? current.themePreset;
    final nextScheme = ghosttyScheme ?? current.ghosttyScheme;
    final updated = current.copyWith(
      themePreset: nextPreference,
      ghosttyScheme: nextScheme,
    );
    await client.updatePreferences(prefs: updated);
    final nextPreset = AnywhereThemePresetMapping.fromFfi(nextPreference);
    final tokens = AnywhereTokens.forPreset(nextPreset);
    final palette = GhosttyTerminalPalette.resolve(
      schemeIdOrConfig: nextScheme,
      tokens: tokens,
      preset: nextPreset,
    );
    await client.setTerminalTheme(theme: palette.toFfiTerminalTheme());
  }

  /// Attaches a live Terminal stream and immediately ingests the returned frame
  /// into its scoped frame listenable.
  Future<FfiTerminalFrame> attachTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiAttachMode mode,
    int? cols,
    int? rows,
  }) async {
    _focusedTerminalKey = _termKey(machineId, terminalAddr);
    final frame = await client.attachTerminal(
      machineId: machineId,
      terminalAddr: terminalAddr,
      mode: mode,
      cols: cols ?? 120,
      rows: rows ?? 36,
    );
    _handleTerminalFrame(frame);
    return frame;
  }

  /// Detaches a live Terminal stream and clears or prunes its frame state.
  Future<bool> detachTerminal({
    required String machineId,
    required String terminalAddr,
  }) async {
    final key = _termKey(machineId, terminalAddr);
    if (_focusedTerminalKey == key) {
      _focusedTerminalKey = null;
    }
    _activeBuffers.remove(key);
    _kittyCache.remove(key);
    _syncKittyAnimationTimer();
    _resetOrPruneNotifier(_activeFrameNotifiers, key);
    return client.detachTerminal(
      machineId: machineId,
      terminalAddr: terminalAddr,
    );
  }

  Future<FfiTerminalFrame> showTerminal(
    String machineId,
    String terminalAddr, {
    required int cols,
    required int rows,
  }) async {
    final frame = await client.terminalShow(
      machineId: machineId,
      terminalAddr: terminalAddr,
      cols: cols,
      rows: rows,
    );
    _handleTerminalFrame(frame);
    return frame;
  }

  /// Attaches live overview thumbnail streams and immediately ingests returned frames.
  Future<List<FfiTerminalFrame>> attachOverviewThumbnails({
    required String machineId,
    required List<String> terminalAddrs,
    required int cols,
    required int rows,
  }) async {
    final frames = await client.attachOverviewThumbnails(
      machineId: machineId,
      terminalAddrs: terminalAddrs,
      cols: cols,
      rows: rows,
    );
    for (final frame in frames) {
      _handleTerminalFrame(frame);
    }
    return frames;
  }

  /// Clears live overview thumbnail subscriptions and prunes idle notifiers.
  Future<void> clearOverviewThumbnails() async {
    _clearBufferMap(_thumbnailBuffers, _thumbnailFrameNotifiers);
    await client.clearOverviewThumbnails();
  }

  void _resetOrPruneNotifier(
    Map<String, _TerminalFrameNotifier> map,
    String key,
  ) {
    final notifier = map[key];
    if (notifier == null) return;
    if (notifier.isObserved) {
      notifier.emit(null);
    } else {
      map.remove(key);
      notifier.dispose();
    }
  }

  void _clearBufferMap(
    Map<String, _TerminalFrameBuffer> buffers,
    Map<String, _TerminalFrameNotifier> notifiers,
  ) {
    buffers.clear();
    for (final key in notifiers.keys.toList(growable: false)) {
      _resetOrPruneNotifier(notifiers, key);
    }
  }

  Future<void> shutdown() async {
    _kittyAnimTimer?.cancel();
    _kittyAnimTimer = null;
    if (_initialized) {
      _initialized = false;
      await client.shutdownCore();
    }
    final subs = List<StreamSubscription<dynamic>>.of(_subs);
    _subs.clear();
    await Future.wait(
      subs.map(
        (sub) => sub.cancel().timeout(
              const Duration(milliseconds: 500),
              onTimeout: () {},
            ),
      ),
    );
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _kittyAnimTimer?.cancel();
    _kittyAnimTimer = null;
    for (final sub in _subs) {
      sub.cancel();
    }
    _subs.clear();
    _snapshotNotifier.dispose();
    _themePresetNotifier.dispose();
    _localeNotifier.dispose();
    _alertsNotifier.dispose();
    _hostKeyPromptNotifier.dispose();
    _authPromptNotifier.dispose();
    _hostReadinessNotifier.dispose();
    for (final notifier in _activeFrameNotifiers.values) {
      notifier.dispose();
    }
    _activeFrameNotifiers.clear();
    for (final notifier in _thumbnailFrameNotifiers.values) {
      notifier.dispose();
    }
    _thumbnailFrameNotifiers.clear();
  }
}
