import 'dart:async';

import 'package:flutter/foundation.dart';

import '../bridge/types.dart';
import '../platform/platform_services.dart';

export '../bridge/types.dart';
export '../platform/platform_services.dart';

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

/// Top-level reactive state coordinator binding `AnywhereClient` streams and `PlatformServices`.
class AnywhereController extends ChangeNotifier {
  AnywhereController({
    required this.client,
    required this.platform,
  });

  final AnywhereClient client;
  final PlatformServices platform;

  FfiAppSnapshot? _snapshot;
  bool _initialized = false;
  bool _disposed = false;

  final Map<String, FfiTerminalFrame> _activeFrames =
      <String, FfiTerminalFrame>{};
  final Map<String, FfiTerminalFrame> _thumbnailFrames =
      <String, FfiTerminalFrame>{};
  final Map<String, Map<int, FfiKittyImageFrame>> _kittyCache =
      <String, Map<int, FfiKittyImageFrame>>{};

  final List<FfiAlertEvent> _alertQueue = <FfiAlertEvent>[];
  final List<FfiHostKeyPrompt> _hostKeyPrompts = <FfiHostKeyPrompt>[];
  final List<FfiAuthPrompt> _authPrompts = <FfiAuthPrompt>[];

  final List<StreamSubscription<dynamic>> _subs =
      <StreamSubscription<dynamic>>[];

  bool get isInitialized => _initialized;

  FfiAppSnapshot? get snapshot => _snapshot;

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
      _activeFrames[_termKey(machineId, terminalAddr)];

  FfiTerminalFrame? thumbnailFrameFor(String machineId, String terminalAddr) =>
      _thumbnailFrames[_termKey(machineId, terminalAddr)];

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
    _snapshot = initial;
    _initialized = true;
    _bindStreams();
    _notify();
    return initial;
  }

  void _bindStreams() {
    for (final sub in _subs) {
      sub.cancel();
    }
    _subs.clear();

    _subs.add(
      client.subscribeAppSnapshots().listen((snap) {
        _snapshot = snap;
        _notify();
      }),
    );

    _subs.add(
      client.subscribeTerminalFrames().listen(_handleTerminalFrame),
    );

    _subs.add(
      client.subscribeAlerts().listen(_handleAlert),
    );

    _subs.add(
      client.subscribeHostKeyPrompts().listen((prompt) {
        final alreadyQueued =
            _hostKeyPrompts.any((p) => p.requestId == prompt.requestId);
        if (!alreadyQueued) {
          _hostKeyPrompts.add(prompt);
          _notify();
        }
      }),
    );

    _subs.add(
      client.subscribeAuthPrompts().listen((prompt) {
        final alreadyQueued =
            _authPrompts.any((p) => p.requestId == prompt.requestId);
        if (!alreadyQueued) {
          _authPrompts.add(prompt);
          _notify();
        }
      }),
    );

    _subs.add(
      platform.lifecycleBridge.stream.listen((phase) {
        final mapped = switch (phase) {
          AppLifecyclePhase.foregroundActive =>
            FfiLifecycleInput.foregroundActive,
          AppLifecyclePhase.backgroundGrace =>
            FfiLifecycleInput.backgroundGrace,
          AppLifecyclePhase.suspended => FfiLifecycleInput.suspended,
        };
        unawaited(client.appLifecycleChanged(state: mapped));
      }),
    );

    _subs.add(
      platform.networkMonitor.stream.listen((status) {
        unawaited(client.networkConnectivityChanged(online: status.online));
      }),
    );
  }

  void _handleTerminalFrame(FfiTerminalFrame frame) {
    final key = _termKey(frame.machineId, frame.terminalAddr);
    final isEmptyNoOp =
        frame.delta.dirty == FfiDirtyKind.clean && frame.delta.dirtyRows.isEmpty;
    if (frame.isThumbnail) {
      if (!isEmptyNoOp || !_thumbnailFrames.containsKey(key)) {
        _thumbnailFrames[key] = frame;
      }
    } else {
      if (!isEmptyNoOp || !_activeFrames.containsKey(key)) {
        _activeFrames[key] = frame;
      }
    }

    // Update Kitty RGBA8888 decoded frame cache and evict removed IDs.
    final delta = frame.delta;
    if (delta.kittyFrames.isNotEmpty || delta.removedImageIds.isNotEmpty) {
      final cache =
          _kittyCache.putIfAbsent(key, () => <int, FfiKittyImageFrame>{});
      for (final removedId in delta.removedImageIds) {
        cache.remove(removedId);
      }
      for (final img in delta.kittyFrames) {
        cache[img.imageId] = img;
      }
    }

    // Forward OSC 52 clipboard writes to platform clipboard marked sensitive.
    for (final clip in frame.clipboardWrites) {
      final text = clip.text;
      if (!clip.clear && text != null && text.isNotEmpty) {
        unawaited(
          platform.mediaAndClipboard.writeClipboardText(text, sensitive: true),
        );
      }
    }

    _notify();
  }

  void _handleAlert(FfiAlertEvent alert) {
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
    _notify();
  }

  void dismissAlert(FfiAlertEvent alert) {
    _alertQueue.remove(alert);
    _notify();
  }

  void clearAlerts() {
    _alertQueue.clear();
    _notify();
  }

  Future<bool> resolveHostKeyPrompt(
    String requestId,
    FfiHostKeyDecision decision,
  ) async {
    _hostKeyPrompts.removeWhere((p) => p.requestId == requestId);
    _notify();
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
    _notify();
    return client.resolveAuthPrompt(requestId: requestId, response: response);
  }

  /// Resolves credentials dynamically from `CredentialVault` (target + optional Jump Host)
  /// and dials `machineId` without ever persisting private keys into SQLite.
  Future<void> connectMachineWithVault(String machineId) async {
    final profiles = await client.listSshProfiles();
    final profile = profiles.where((p) => p.id == machineId).firstOrNull;
    if (profile == null) {
      await client.connectMachine(machineId: machineId);
      return;
    }

    final targetInput = await _loadCredentialInput(
      profile.credentialSlotId,
      promptTitle: 'Unlock key for ${profile.name}',
    );
    FfiCredentialInput? jumpInput;
    if (profile.jumpHostId != null) {
      final jumps = await client.listJumpHosts();
      final jump = jumps.where((j) => j.id == profile.jumpHostId).firstOrNull;
      if (jump != null) {
        jumpInput = await _loadCredentialInput(
          jump.credentialSlotId,
          promptTitle: 'Unlock key for ${jump.name}',
        );
      }
    }

    await client.connectMachine(
      machineId: machineId,
      credentials: FfiConnectCredentials(
        target: targetInput,
        jumpHost: jumpInput,
      ),
    );
  }

  Future<FfiCredentialInput> _loadCredentialInput(
    String? slotId, {
    required String promptTitle,
  }) async {
    if (slotId == null || slotId.isEmpty) {
      return const FfiCredentialInput(kind: FfiCredentialKind.interactive);
    }
    final payload = await platform.credentialVault.readSecret(
      slotId,
      biometricPromptTitle: promptTitle,
    );
    if (payload == null) {
      return const FfiCredentialInput(kind: FfiCredentialKind.interactive);
    }
    final hasCert = payload.certificateOpenssh != null &&
        payload.certificateOpenssh!.trim().isNotEmpty;
    return FfiCredentialInput(
      kind: hasCert
          ? FfiCredentialKind.certificate
          : FfiCredentialKind.privateKey,
      privateKeyPem: payload.privateKeyPem,
      passphrase: payload.passphrase,
      certificateOpenssh: payload.certificateOpenssh,
    );
  }

  Future<FfiAppSnapshot> enableDemoMode() async {
    final snap = await client.enableDemoMode();
    _snapshot = snap;
    _notify();
    return snap;
  }

  Future<FfiAppSnapshot> disableDemoMode() async {
    final snap = await client.disableDemoMode();
    _snapshot = snap;
    _activeFrames.clear();
    _thumbnailFrames.clear();
    _kittyCache.clear();
    _notify();
    return snap;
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

  Future<void> shutdown() async {
    if (_initialized) {
      _initialized = false;
      await client.shutdownCore();
    }
    final subs = List<StreamSubscription<dynamic>>.of(_subs);
    _subs.clear();
    await Future.wait(
      subs.map((sub) => sub.cancel().timeout(const Duration(milliseconds: 500), onTimeout: () {})),
    );
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final sub in _subs) {
      sub.cancel();
    }
    _subs.clear();
    super.dispose();
  }
}
