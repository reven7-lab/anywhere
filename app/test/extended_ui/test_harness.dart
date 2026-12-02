import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/fake_anywhere_client.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Extended test double wrapping `FakeAnywhereClient` with configurable remote ops,
/// worktree guards, SSH import/discovery, readiness diagnostics, and call logs.
class TestAnywhereClient extends FakeAnywhereClient {
  TestAnywhereClient({super.startWithDemoData = true});

  final List<({String machineId, String cwd, List<String> argv, String? name, String? spaceId})>
      recordedLaunchedRuns =
      <({String machineId, String cwd, List<String> argv, String? name, String? spaceId})>[];
  final List<({String machineId, String root, String message})> recordedCommits =
      <({String machineId, String root, String message})>[];
  final List<({String machineId, String worktreePath, bool force})> recordedWorktreeRemovals =
      <({String machineId, String worktreePath, bool force})>[];
  final List<({String machineId, String worktreePath, String? mainRepoPath})>
      recordedWorktreeOpens =
      <({String machineId, String worktreePath, String? mainRepoPath})>[];
  final List<({String machineId, String repoFolder, String branch, String? baseRef, String? override})>
      recordedWorktreeCreates =
      <({String machineId, String repoFolder, String branch, String? baseRef, String? override})>[];
  final List<bool> recordedAgentsRefreshFlags = <bool>[];
  final List<String> recordedImportedJson = <String>[];
  final List<FfiTerminalTheme> recordedTerminalThemes = <FfiTerminalTheme>[];
  int reopenRecentCalls = 0;

  Map<String, FfiDirectoryListing> directoryListingsByRelPath =
      <String, FfiDirectoryListing>{};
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

  @override
  Future<FfiDirectoryListing> listRemoteDirectory({
    String? opId,
    required String machineId,
    required String root,
    required String relPath,
    required int totalSoFar,
  }) async {
    final override = directoryListingsByRelPath[relPath];
    if (override != null) return override;
    return super.listRemoteDirectory(
      opId: opId,
      machineId: machineId,
      root: root,
      relPath: relPath,
      totalSoFar: totalSoFar,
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
    return super.previewRemoteFile(
      opId: opId,
      machineId: machineId,
      path: path,
    );
  }

  @override
  Future<FfiRepoStatus> getRepoStatus({
    String? opId,
    required String machineId,
    required String cwd,
  }) async {
    if (repoStatusOverride != null) return repoStatusOverride!;
    return super.getRepoStatus(opId: opId, machineId: machineId, cwd: cwd);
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
    return super.getFileDiff(
      opId: opId,
      machineId: machineId,
      root: root,
      path: path,
      isUntracked: isUntracked,
      hasHead: hasHead,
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
    return super.gitCommitAll(
      opId: opId,
      machineId: machineId,
      root: root,
      message: message,
    );
  }

  @override
  Future<List<FfiWorktreeInfo>> listWorktrees({
    String? opId,
    required String machineId,
    required String folder,
  }) async {
    if (worktreesOverride != null) return worktreesOverride!;
    return super.listWorktrees(opId: opId, machineId: machineId, folder: folder);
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
    return super.createWorktree(
      opId: opId,
      machineId: machineId,
      repoFolder: repoFolder,
      branch: branch,
      baseRef: baseRef,
      worktreeRootOverride: worktreeRootOverride,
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
    return super.openWorktree(
      machineId: machineId,
      worktreePath: worktreePath,
      mainRepoPath: mainRepoPath,
    );
  }

  @override
  Future<FfiWorktreeRemovalCheck> inspectWorktreeRemoval({
    String? opId,
    required String machineId,
    required String worktreePath,
  }) async {
    final override = removalChecksByPath[worktreePath];
    if (override != null) return override;
    return super.inspectWorktreeRemoval(
      opId: opId,
      machineId: machineId,
      worktreePath: worktreePath,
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
    return super.removeWorktree(
      opId: opId,
      machineId: machineId,
      worktreePath: worktreePath,
      force: force,
    );
  }

  @override
  Future<FfiKnownAgentsBundle> getKnownAgentsAndTemplates({
    String? opId,
    required String machineId,
    required bool forceRefresh,
  }) async {
    recordedAgentsRefreshFlags.add(forceRefresh);
    if (agentsBundleOverride != null) return agentsBundleOverride!;
    return super.getKnownAgentsAndTemplates(
      opId: opId,
      machineId: machineId,
      forceRefresh: forceRefresh,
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
    return super.runNewTerminalOrAgent(
      machineId: machineId,
      cwd: cwd,
      argv: argv,
      name: name,
      spaceId: spaceId,
      tabId: tabId,
    );
  }

  @override
  Future<FfiSshConfigImportResult> parseSshConfigText({
    required String text,
  }) async {
    if (sshConfigImportOverride != null) return sshConfigImportOverride!;
    return super.parseSshConfigText(text: text);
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
  Future<FfiCertificateInfo> inspectSshCertificate({
    required String certOpenssh,
    BigInt? nowUnix,
  }) async {
    if (certInspectorOverride != null) {
      return certInspectorOverride!(certOpenssh);
    }
    return super.inspectSshCertificate(
      certOpenssh: certOpenssh,
      nowUnix: nowUnix,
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
  Future<FfiReopenedTab> reopenRecent() async {
    reopenRecentCalls++;
    return super.reopenRecent();
  }

  @override
  Future<void> setTerminalTheme({required FfiTerminalTheme theme}) async {
    recordedTerminalThemes.add(theme);
    return super.setTerminalTheme(theme: theme);
  }

  @override
  Future<void> importConfigJson({required String jsonText}) async {
    recordedImportedJson.add(jsonText);
    return super.importConfigJson(jsonText: jsonText);
  }
}

/// Wraps a widget under test in a reactive `MaterialApp` driven by `controller` theme preset.
Widget buildTestHost({
  required AnywhereController controller,
  required Widget child,
  bool disableAnimations = false,
  Size? mediaSize,
}) {
  return ListenableBuilder(
    listenable: controller,
    builder: (BuildContext context, _) {
      final preset = AnywhereThemePresetMapping.fromFfi(
        controller.snapshot?.preferences.themePreset ?? FfiThemePreset.graphite,
      );
      Widget app = MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAnywhereTheme(preset),
        home: Scaffold(body: child),
      );
      if (disableAnimations || mediaSize != null) {
        app = MediaQuery(
          data: MediaQueryData(
            size: mediaSize ?? const Size(412, 915),
            disableAnimations: disableAnimations,
          ),
          child: app,
        );
      }
      return app;
    },
  );
}
