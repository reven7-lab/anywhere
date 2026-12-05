import 'dart:io' show Platform;

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';

import '../bridge/api.dart' as frb;
import '../bridge/frb_generated.dart';
import 'anywhere_client.dart';

/// Production `AnywhereClient` backed by the generated `flutter_rust_bridge v2` bindings.
class FrbAnywhereClient implements AnywhereClient {
  FrbAnywhereClient({this.externalLibrary});

  final ExternalLibrary? externalLibrary;
  bool _bridgeInitialized = false;

  Future<void> _ensureBridgeReady() async {
    if (_bridgeInitialized) return;
    final lib = externalLibrary ?? _defaultExternalLibrary();
    await AnywhereBridge.init(externalLibrary: lib);
    _bridgeInitialized = true;
  }

  ExternalLibrary? _defaultExternalLibrary() {
    if (Platform.isAndroid) {
      return ExternalLibrary.open('libanywhere_ffi.so');
    }
    return null;
  }

  @override
  String vtLibraryVersion() => frb.vtLibraryVersion();

  @override
  Future<FfiAppSnapshot> initCore({required String dbPath}) async {
    await _ensureBridgeReady();
    return frb.initCore(dbPath: dbPath);
  }

  @override
  Future<void> shutdownCore() => frb.shutdownCore();

  @override
  Future<FfiAppSnapshot> getSnapshot() => frb.getSnapshot();

  @override
  Future<FfiAppSnapshot> enableDemoMode() => frb.enableDemoMode();

  @override
  Future<FfiAppSnapshot> disableDemoMode() => frb.disableDemoMode();

  @override
  Future<void> appLifecycleChanged({required FfiLifecycleInput state}) =>
      frb.appLifecycleChanged(state: state);

  @override
  Future<void> networkConnectivityChanged({required bool online}) =>
      frb.networkConnectivityChanged(online: online);

  @override
  Future<void> tickLifecycle() => frb.tickLifecycle();

  @override
  Stream<FfiAppSnapshot> subscribeAppSnapshots() =>
      frb.subscribeAppSnapshots();

  @override
  Stream<FfiTerminalFrame> subscribeTerminalFrames() =>
      frb.subscribeTerminalFrames();

  @override
  Stream<FfiAlertEvent> subscribeAlerts() => frb.subscribeAlerts();

  @override
  Stream<FfiHostKeyPrompt> subscribeHostKeyPrompts() =>
      frb.subscribeHostKeyPrompts();

  @override
  Stream<FfiAuthPrompt> subscribeAuthPrompts() => frb.subscribeAuthPrompts();

  @override
  Future<List<FfiJumpHostRecord>> listJumpHosts() => frb.listJumpHosts();

  @override
  Future<void> upsertJumpHost({required FfiJumpHostRecord record}) =>
      frb.upsertJumpHost(record: record);

  @override
  Future<bool> deleteJumpHost({required String id}) =>
      frb.deleteJumpHost(id: id);

  @override
  Future<List<FfiEasyTierNetworkRecord>> listEasyTierNetworks() =>
      frb.listEasytierNetworks();

  @override
  Future<void> upsertEasyTierNetwork({
    required FfiEasyTierNetworkRecord record,
  }) =>
      frb.upsertEasytierNetwork(record: record);

  @override
  Future<bool> deleteEasyTierNetwork({required String id}) =>
      frb.deleteEasytierNetwork(id: id);

  @override
  Future<List<FfiSshProfileRecord>> listSshProfiles() => frb.listSshProfiles();

  @override
  Future<void> upsertSshProfile({required FfiSshProfileRecord record}) =>
      frb.upsertSshProfile(record: record);

  @override
  Future<bool> deleteSshProfile({required String id}) =>
      frb.deleteSshProfile(id: id);

  @override
  Future<List<FfiSshCredentialMetaRecord>> listCredentialMeta() =>
      frb.listCredentialMeta();

  @override
  Future<void> upsertCredentialMeta({
    required FfiSshCredentialMetaRecord record,
  }) =>
      frb.upsertCredentialMeta(record: record);

  @override
  Future<bool> deleteCredentialMeta({required String slotId}) =>
      frb.deleteCredentialMeta(slotId: slotId);

  @override
  Future<List<String>> listKnownHosts() => frb.listKnownHosts();

  @override
  Future<void> addKnownHost({required String line}) =>
      frb.addKnownHost(line: line);

  @override
  Future<bool> deleteKnownHost({required String line}) =>
      frb.deleteKnownHost(line: line);

  @override
  Future<void> connectMachine({
    required String machineId,
    FfiConnectCredentials? credentials,
  }) =>
      frb.connectMachine(machineId: machineId, credentials: credentials);

  @override
  Future<void> disconnectMachine({
    required String machineId,
    bool rebuilt = false,
  }) =>
      frb.disconnectMachine(machineId: machineId, rebuilt: rebuilt);

  @override
  Future<void> reconnectAll() => frb.reconnectAll();

  @override
  Future<bool> resolveHostKeyPrompt({
    required String requestId,
    required FfiHostKeyDecision decision,
  }) =>
      frb.resolveHostKeyPrompt(requestId: requestId, decision: decision);

  @override
  Future<bool> resolveAuthPrompt({
    required String requestId,
    required FfiAuthResponse response,
  }) =>
      frb.resolveAuthPrompt(requestId: requestId, response: response);

  @override
  Future<FfiGeneratedKeyPair> generateSshKeypair({
    required FfiKeyAlgorithm algorithm,
    required String comment,
    String? passphrase,
  }) =>
      frb.generateSshKeypair(
        algorithm: algorithm,
        comment: comment,
        passphrase: passphrase,
      );

  @override
  Future<FfiCertificateInfo> inspectSshCertificate({
    required String certOpenssh,
    BigInt? nowUnix,
  }) =>
      frb.inspectSshCertificate(certOpenssh: certOpenssh, nowUnix: nowUnix);

  @override
  Future<FfiCertificateInfo> verifyCertificateMatchesKey({
    required String certOpenssh,
    required String privateKeyPem,
    String? passphrase,
    BigInt? nowUnix,
  }) =>
      frb.verifyCertificateMatchesKey(
        certOpenssh: certOpenssh,
        privateKeyPem: privateKeyPem,
        passphrase: passphrase,
        nowUnix: nowUnix,
      );

  @override
  Future<FfiSshConfigImportResult> parseSshConfigText({
    required String text,
  }) =>
      frb.parseSshConfigText(text: text);

  @override
  Future<List<FfiDiscoveredMachine>> discoverMachines({
    required String machineId,
  }) =>
      frb.discoverMachines(machineId: machineId);

  @override
  Future<List<FfiHostReadinessIssue>> checkHostReadiness({
    required String machineId,
  }) =>
      frb.checkHostReadiness(machineId: machineId);

  @override
  Future<bool> setActivePane({required String paneId}) =>
      frb.setActivePane(paneId: paneId);

  @override
  Future<void> setInboxSort({required FfiInboxSortMode mode}) =>
      frb.setInboxSort(mode: mode);

  @override
  Future<void> setIdleCollapsed({required bool collapsed}) =>
      frb.setIdleCollapsed(collapsed: collapsed);

  @override
  Future<void> markSeen({required String qualifiedTerminal}) =>
      frb.markSeen(qualifiedTerminal: qualifiedTerminal);

  @override
  Future<void> markUnread({required String qualifiedTerminal}) =>
      frb.markUnread(qualifiedTerminal: qualifiedTerminal);

  @override
  Future<void> togglePinned({
    required String qualifiedTerminal,
    required bool pinned,
  }) =>
      frb.togglePinned(qualifiedTerminal: qualifiedTerminal, pinned: pinned);

  @override
  Future<bool> toggleSettled({required String tabId}) =>
      frb.toggleSettled(tabId: tabId);

  @override
  Future<String?> agentNext() => frb.agentNext();

  @override
  Future<String?> agentPrev() => frb.agentPrev();

  @override
  Future<String> spaceCreate({
    required String machineId,
    required String name,
    required String folder,
    required List<String> argv,
    required FfiSpaceColor color,
    String? emoji,
    String? worktreeParentId,
  }) =>
      frb.spaceCreate(
        machineId: machineId,
        name: name,
        folder: folder,
        argv: argv,
        color: color,
        emoji: emoji,
        worktreeParentId: worktreeParentId,
      );

  @override
  Future<void> spaceRename({
    required String spaceId,
    required String newName,
  }) =>
      frb.spaceRename(spaceId: spaceId, newName: newName);

  @override
  Future<void> spaceRecolor({
    required String spaceId,
    required FfiSpaceColor color,
    String? emoji,
  }) =>
      frb.spaceRecolor(spaceId: spaceId, color: color, emoji: emoji);

  @override
  Future<void> spaceReorder({
    required String spaceId,
    required int index1Based,
  }) =>
      frb.spaceReorder(spaceId: spaceId, index1Based: index1Based);

  @override
  Future<void> spaceDelete({required String spaceId}) =>
      frb.spaceDelete(spaceId: spaceId);

  @override
  Future<String> tabCreate({
    required String spaceId,
    required String name,
    required List<String> argv,
  }) =>
      frb.tabCreate(spaceId: spaceId, name: name, argv: argv);

  @override
  Future<void> tabRename({required String tabId, required String newName}) =>
      frb.tabRename(tabId: tabId, newName: newName);

  @override
  Future<void> tabMove({required String tabId, required int index1Based}) =>
      frb.tabMove(tabId: tabId, index1Based: index1Based);

  @override
  Future<void> tabClose({required String tabId}) => frb.tabClose(tabId: tabId);

  @override
  Future<bool> tabSelect({required String tabId}) =>
      frb.tabSelect(tabId: tabId);

  @override
  Future<FfiReopenedTab> reopenRecent() => frb.reopenRecent();

  @override
  Future<String> paneSplit({
    required String targetPaneId,
    required FfiLayoutAxis axis,
    required List<String> argv,
  }) =>
      frb.paneSplit(targetPaneId: targetPaneId, axis: axis, argv: argv);

  @override
  Future<void> paneSwap({required String paneA, required String paneB}) =>
      frb.paneSwap(paneA: paneA, paneB: paneB);

  @override
  Future<void> paneMove({
    required String sourcePaneId,
    required String targetPaneId,
    FfiPaneEdge? edge,
  }) =>
      frb.paneMove(
        sourcePaneId: sourcePaneId,
        targetPaneId: targetPaneId,
        edge: edge,
      );

  @override
  Future<void> paneRename({required String paneId, required String name}) =>
      frb.paneRename(paneId: paneId, name: name);

  @override
  Future<void> paneClose({required String paneId}) =>
      frb.paneClose(paneId: paneId);

  @override
  Future<void> subAgentPeek({required String qualifiedTerminal}) =>
      frb.subAgentPeek(qualifiedTerminal: qualifiedTerminal);

  @override
  Future<void> subAgentClearPeek() => frb.subAgentClearPeek();

  @override
  Future<String> subAgentKeep({
    required String qualifiedTerminal,
    required FfiKeepPlacement placement,
  }) =>
      frb.subAgentKeep(
        qualifiedTerminal: qualifiedTerminal,
        placement: placement,
      );

  @override
  Future<bool> subAgentPark({required String qualifiedTerminal}) =>
      frb.subAgentPark(qualifiedTerminal: qualifiedTerminal);

  @override
  Future<FfiTerminalFrame> terminalShow({
    required String machineId,
    required String terminalAddr,
    required int cols,
    required int rows,
  }) =>
      frb.terminalShow(
        machineId: machineId,
        terminalAddr: terminalAddr,
        cols: cols,
        rows: rows,
      );

  @override
  Future<FfiTerminalFrame> attachTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiAttachMode mode,
    required int cols,
    required int rows,
  }) =>
      frb.attachTerminal(
        machineId: machineId,
        terminalAddr: terminalAddr,
        mode: mode,
        cols: cols,
        rows: rows,
      );

  @override
  Future<bool> detachTerminal({
    required String machineId,
    required String terminalAddr,
  }) =>
      frb.detachTerminal(machineId: machineId, terminalAddr: terminalAddr);

  @override
  Future<FfiTerminalFrameDelta> setTerminalMode({
    required String machineId,
    required String terminalAddr,
    required FfiAttachMode mode,
    required int cols,
    required int rows,
  }) =>
      frb.setTerminalMode(
        machineId: machineId,
        terminalAddr: terminalAddr,
        mode: mode,
        cols: cols,
        rows: rows,
      );

  @override
  Future<FfiTerminalFrameDelta> resizeTerminal({
    required String machineId,
    required String terminalAddr,
    required int cols,
    required int rows,
    required int cellWidthPx,
    required int cellHeightPx,
  }) =>
      frb.resizeTerminal(
        machineId: machineId,
        terminalAddr: terminalAddr,
        cols: cols,
        rows: rows,
        cellWidthPx: cellWidthPx,
        cellHeightPx: cellHeightPx,
      );

  @override
  Future<List<FfiTerminalFrame>> attachOverviewThumbnails({
    required String machineId,
    required List<String> terminalAddrs,
    required int cols,
    required int rows,
  }) =>
      frb.attachOverviewThumbnails(
        machineId: machineId,
        terminalAddrs: terminalAddrs,
        cols: cols,
        rows: rows,
      );

  @override
  Future<void> clearOverviewThumbnails() => frb.clearOverviewThumbnails();

  @override
  Future<void> setTerminalTheme({required FfiTerminalTheme theme}) =>
      frb.setTerminalTheme(theme: theme);

  @override
  Future<FfiSendResult> sendTerminalText({
    required String machineId,
    required String terminalAddr,
    required String text,
    bool force = false,
  }) =>
      frb.sendTerminalText(
        machineId: machineId,
        terminalAddr: terminalAddr,
        text: text,
        force: force,
      );

  @override
  Future<FfiKeysResult> sendTerminalKeys({
    required String machineId,
    required String terminalAddr,
    required List<String> keys,
  }) =>
      frb.sendTerminalKeys(
        machineId: machineId,
        terminalAddr: terminalAddr,
        keys: keys,
      );

  @override
  Future<Uint8List> sendTerminalKeyEvent({
    required String machineId,
    required String terminalAddr,
    required FfiKeyInput input,
  }) =>
      frb.sendTerminalKeyEvent(
        machineId: machineId,
        terminalAddr: terminalAddr,
        input: input,
      );

  @override
  Future<void> sendTerminalBytes({
    required String machineId,
    required String terminalAddr,
    required List<int> bytes,
  }) =>
      frb.sendTerminalBytes(
        machineId: machineId,
        terminalAddr: terminalAddr,
        bytes: bytes,
      );

  @override
  Future<Uint8List> pasteTerminalText({
    required String machineId,
    required String terminalAddr,
    required String text,
  }) =>
      frb.pasteTerminalText(
        machineId: machineId,
        terminalAddr: terminalAddr,
        text: text,
      );

  @override
  Future<FfiPutResult> pasteTerminalImage({
    required String machineId,
    required String terminalAddr,
    required String filename,
    required List<int> bytes,
    required bool pastePath,
  }) =>
      frb.pasteTerminalImage(
        machineId: machineId,
        terminalAddr: terminalAddr,
        filename: filename,
        bytes: bytes,
        pastePath: pastePath,
      );

  @override
  Future<FfiTerminalFrameDelta> scrollTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiScrollCommand command,
  }) =>
      frb.scrollTerminal(
        machineId: machineId,
        terminalAddr: terminalAddr,
        command: command,
      );

  @override
  Future<FfiInterruptResult> interruptTerminal({
    required String machineId,
    required String terminalAddr,
    double? timeoutSecs,
  }) =>
      frb.interruptTerminal(
        machineId: machineId,
        terminalAddr: terminalAddr,
        timeoutSecs: timeoutSecs,
      );

  @override
  Future<FfiSearchState> searchTerminal({
    required String machineId,
    required String terminalAddr,
    String? query,
  }) =>
      frb.searchTerminal(
        machineId: machineId,
        terminalAddr: terminalAddr,
        query: query,
      );

  @override
  Future<FfiSearchStepResult> searchNext({
    required String machineId,
    required String terminalAddr,
  }) =>
      frb.searchNext(machineId: machineId, terminalAddr: terminalAddr);

  @override
  Future<FfiSearchStepResult> searchPrev({
    required String machineId,
    required String terminalAddr,
  }) =>
      frb.searchPrev(machineId: machineId, terminalAddr: terminalAddr);

  @override
  Future<String?> selectTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiSelectionCommand command,
  }) =>
      frb.selectTerminal(
        machineId: machineId,
        terminalAddr: terminalAddr,
        command: command,
      );

  @override
  Future<FfiLinkHit?> hitTestTerminalLink({
    required String machineId,
    required String terminalAddr,
    required int col,
    required int row,
  }) =>
      frb.hitTestTerminalLink(
        machineId: machineId,
        terminalAddr: terminalAddr,
        col: col,
        row: row,
      );

  @override
  Future<FfiKittyTickResult> tickKittyAnimations({required BigInt nowMs}) =>
      frb.tickKittyAnimations(nowMs: nowMs);

  @override
  Future<FfiKittyImageFrame?> getKittyImageFrame({
    required String machineId,
    required String terminalAddr,
    required int imageId,
  }) =>
      frb.getKittyImageFrame(
        machineId: machineId,
        terminalAddr: terminalAddr,
        imageId: imageId,
      );

  @override
  Future<FfiDirectoryListing> listRemoteDirectory({
    String? opId,
    required String machineId,
    required String root,
    required String relPath,
    required int totalSoFar,
  }) =>
      frb.listRemoteDirectory(
        opId: opId,
        machineId: machineId,
        root: root,
        relPath: relPath,
        totalSoFar: totalSoFar,
      );

  @override
  Future<FfiFilePreview> previewRemoteFile({
    String? opId,
    required String machineId,
    required String path,
  }) =>
      frb.previewRemoteFile(opId: opId, machineId: machineId, path: path);

  @override
  Future<FfiRepoStatus> getRepoStatus({
    String? opId,
    required String machineId,
    required String cwd,
  }) =>
      frb.getRepoStatus(opId: opId, machineId: machineId, cwd: cwd);

  @override
  Future<FfiFileDiff> getFileDiff({
    String? opId,
    required String machineId,
    required String root,
    required String path,
    required bool isUntracked,
    required bool hasHead,
  }) =>
      frb.getFileDiff(
        opId: opId,
        machineId: machineId,
        root: root,
        path: path,
        isUntracked: isUntracked,
        hasHead: hasHead,
      );

  @override
  Future<FfiCommitResult> gitCommitAll({
    String? opId,
    required String machineId,
    required String root,
    required String message,
  }) =>
      frb.gitCommitAll(
        opId: opId,
        machineId: machineId,
        root: root,
        message: message,
      );

  @override
  Future<List<FfiWorktreeInfo>> listWorktrees({
    String? opId,
    required String machineId,
    required String folder,
  }) =>
      frb.listWorktrees(opId: opId, machineId: machineId, folder: folder);

  @override
  Future<FfiWorktreeInfo> createWorktree({
    String? opId,
    required String machineId,
    required String repoFolder,
    required String branch,
    String? baseRef,
    String? worktreeRootOverride,
  }) =>
      frb.createWorktree(
        opId: opId,
        machineId: machineId,
        repoFolder: repoFolder,
        branch: branch,
        baseRef: baseRef,
        worktreeRootOverride: worktreeRootOverride,
      );

  @override
  Future<String> openWorktree({
    required String machineId,
    required String worktreePath,
    String? mainRepoPath,
  }) =>
      frb.openWorktree(
        machineId: machineId,
        worktreePath: worktreePath,
        mainRepoPath: mainRepoPath,
      );

  @override
  Future<FfiWorktreeRemovalCheck> inspectWorktreeRemoval({
    String? opId,
    required String machineId,
    required String worktreePath,
  }) =>
      frb.inspectWorktreeRemoval(
        opId: opId,
        machineId: machineId,
        worktreePath: worktreePath,
      );

  @override
  Future<void> removeWorktree({
    String? opId,
    required String machineId,
    required String worktreePath,
    required bool force,
  }) =>
      frb.removeWorktree(
        opId: opId,
        machineId: machineId,
        worktreePath: worktreePath,
        force: force,
      );

  @override
  Future<FfiKnownAgentsBundle> getKnownAgentsAndTemplates({
    String? opId,
    required String machineId,
    required bool forceRefresh,
  }) =>
      frb.getKnownAgentsAndTemplates(
        opId: opId,
        machineId: machineId,
        forceRefresh: forceRefresh,
      );

  @override
  Future<String> runNewTerminalOrAgent({
    required String machineId,
    required String cwd,
    required List<String> argv,
    String? name,
    String? spaceId,
    String? tabId,
  }) =>
      frb.runNewTerminalOrAgent(
        machineId: machineId,
        cwd: cwd,
        argv: argv,
        name: name,
        spaceId: spaceId,
        tabId: tabId,
      );

  @override
  Future<bool> cancelRemoteOp({required String opId}) =>
      frb.cancelRemoteOp(opId: opId);

  @override
  Future<String?> getComposeDraft({
    required String machineId,
    required String terminalAddr,
  }) =>
      frb.getComposeDraft(machineId: machineId, terminalAddr: terminalAddr);

  @override
  Future<void> saveComposeDraft({
    required String machineId,
    required String terminalAddr,
    required String text,
  }) =>
      frb.saveComposeDraft(
        machineId: machineId,
        terminalAddr: terminalAddr,
        text: text,
      );

  @override
  Future<void> updatePreferences({required FfiUserPreferences prefs}) =>
      frb.updatePreferences(prefs: prefs);

  @override
  Future<String> exportConfigJson() => frb.exportConfigJson();

  @override
  Future<void> importConfigJson({required String jsonText}) =>
      frb.importConfigJson(jsonText: jsonText);
}
