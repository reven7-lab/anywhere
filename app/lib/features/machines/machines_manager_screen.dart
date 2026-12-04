import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import 'credentials_manager_section.dart';
import 'sign_in_fields.dart';
import 'ssh_import_discover_section.dart';

enum _MachinesTab { machines, jumpHosts, credentials, discover }

/// Machines & SSH: 0/1-hop SSH Profiles, Jump Hosts, SSH Credentials &
/// OpenSSH CA certs, `~/.ssh/config` import with 3-source discovery, and
/// macOS FDA / Linux linger host readiness diagnostics.
class MachinesManagerScreen extends StatefulWidget {
  const MachinesManagerScreen({
    super.key,
    required this.controller,
  });

  final AnywhereController controller;

  @override
  State<MachinesManagerScreen> createState() => _MachinesManagerScreenState();
}

class _MachinesManagerScreenState extends State<MachinesManagerScreen> {
  _MachinesTab _tab = _MachinesTab.machines;
  List<FfiSshProfileRecord> _profiles = const <FfiSshProfileRecord>[];
  List<FfiJumpHostRecord> _jumpHosts = const <FfiJumpHostRecord>[];
  List<FfiEasyTierNetworkRecord> _easyTierNetworks =
      const <FfiEasyTierNetworkRecord>[];
  List<FfiSshCredentialMetaRecord> _credentials =
      const <FfiSshCredentialMetaRecord>[];
  final Map<String, List<FfiHostReadinessIssue>> _readinessByMachine =
      <String, List<FfiHostReadinessIssue>>{};
  final Set<String> _checkedReadiness = <String>{};
  String? _feedback;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.controller.snapshotListenable.addListener(_onControllerUpdated);
    _reloadAll();
  }

  @override
  void didUpdateWidget(covariant MachinesManagerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.snapshotListenable
          .removeListener(_onControllerUpdated);
      widget.controller.snapshotListenable.addListener(_onControllerUpdated);
      _checkedReadiness.clear();
      _reloadAll();
    }
  }

  @override
  void dispose() {
    widget.controller.snapshotListenable.removeListener(_onControllerUpdated);
    super.dispose();
  }

  void _onControllerUpdated() {
    _checkReadinessForConnectedMachines();
  }

  Future<void> _reloadAll() async {
    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        widget.controller.client.listSshProfiles(),
        widget.controller.client.listJumpHosts(),
        widget.controller.client.listEasyTierNetworks(),
        widget.controller.client.listCredentialMeta(),
      ]);
      if (!mounted) return;
      setState(() {
        _profiles = results[0] as List<FfiSshProfileRecord>;
        _jumpHosts = results[1] as List<FfiJumpHostRecord>;
        _easyTierNetworks = results[2] as List<FfiEasyTierNetworkRecord>;
        _credentials = results[3] as List<FfiSshCredentialMetaRecord>;
      });
      await _checkReadinessForConnectedMachines(force: true);
    } catch (err) {
      if (mounted) setState(() => _error = '$err');
    }
  }

  Future<void> _checkReadinessForConnectedMachines({bool force = false}) async {
    final machines =
        widget.controller.snapshot?.machines ?? const <FfiMachineStatus>[];
    for (final m in machines) {
      if (m.state != FfiMachineConnectionState.connected) continue;
      if (!force && _checkedReadiness.contains(m.machineId)) continue;
      _checkedReadiness.add(m.machineId);
      try {
        final issues = await widget.controller.client.checkHostReadiness(
          machineId: m.machineId,
        );
        if (!mounted) return;
        setState(() => _readinessByMachine[m.machineId] = issues);
      } catch (_) {}
    }
  }

  Future<void> _openProfileEditor({FfiSshProfileRecord? existing}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (BuildContext pageContext) => _SshProfileEditorPage(
          controller: widget.controller,
          jumpHosts: _jumpHosts,
          easyTierNetworks: _easyTierNetworks,
          credentials: _credentials,
          existing: existing,
        ),
      ),
    );
    if (saved == true && mounted) {
      setState(() => _feedback = context.l10n.machinesProfileSaved);
      await _reloadAll();
    }
  }

  Future<void> _openJumpHostEditor({FfiJumpHostRecord? existing}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (BuildContext pageContext) => _JumpHostEditorPage(
          controller: widget.controller,
          credentials: _credentials,
          existing: existing,
        ),
      ),
    );
    if (saved == true && mounted) {
      setState(() => _feedback = context.l10n.machinesJumpHostSaved);
      await _reloadAll();
    }
  }

  Future<void> _openEasyTierEditor({FfiEasyTierNetworkRecord? existing}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (BuildContext pageContext) => _EasyTierNetworkEditorPage(
          controller: widget.controller,
          existing: existing,
        ),
      ),
    );
    if (saved == true && mounted) {
      setState(() => _feedback = context.l10n.machinesEasyTierSaved);
      await _reloadAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final gutter = instrumentGutter(context);

    return ValueListenableBuilder<FfiAppSnapshot?>(
      valueListenable: widget.controller.snapshotListenable,
      builder: (BuildContext context, FfiAppSnapshot? snapshot, _) {
        return Scaffold(
          backgroundColor: tokens.bgCanvas,
          appBar: AppBar(
            backgroundColor: tokens.bgCanvas,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: Navigator.of(context).canPop()
                ? InstrumentIconButton(
                    icon: LucideIcons300.arrowLeft,
                    tooltip: context.l10n.commonBack,
                    iconColor: tokens.fgPrimary,
                    iconSize: 20,
                    onPressed: () => Navigator.of(context).maybePop(),
                  )
                : null,
            titleSpacing: Navigator.of(context).canPop() ? 4 : null,
            title: Text(
              context.l10n.machinesTitle,
              style: AnywhereTypography.title(tokens),
            ),
            actions: <Widget>[
              InstrumentIconButton(
                icon: LucideIcons300.refreshCw,
                tooltip: context.l10n.machinesRefresh,
                iconColor: tokens.fgSecondary,
                onPressed: _reloadAll,
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: Column(
              children: <Widget>[
                Padding(
                  padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 8),
                  child: InstrumentSegmentedControl<_MachinesTab>(
                    compact: true,
                    selected: _tab,
                    onChanged: (_MachinesTab next) =>
                        setState(() => _tab = next),
                    segments: <InstrumentSegment<_MachinesTab>>[
                      InstrumentSegment<_MachinesTab>(
                        key: const ValueKey<String>('machines-tab-list'),
                        value: _MachinesTab.machines,
                        label: context.l10n.machinesTabMachines,
                      ),
                      InstrumentSegment<_MachinesTab>(
                        key: const ValueKey<String>('machines-tab-jumps'),
                        value: _MachinesTab.jumpHosts,
                        label: context.l10n.machinesTabJumpHosts,
                        semanticsLabel:
                            context.l10n.machinesTabJumpHostsSemantics,
                      ),
                      InstrumentSegment<_MachinesTab>(
                        key: const ValueKey<String>('machines-tab-creds'),
                        value: _MachinesTab.credentials,
                        label: context.l10n.machinesTabCredentials,
                      ),
                      InstrumentSegment<_MachinesTab>(
                        key: const ValueKey<String>('machines-tab-discover'),
                        value: _MachinesTab.discover,
                        label: context.l10n.machinesTabImport,
                        semanticsLabel: context.l10n.machinesTabImportSemantics,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: switch (_tab) {
                    _MachinesTab.machines =>
                      _buildMachinesTab(snapshot, tokens, gutter),
                    _MachinesTab.jumpHosts =>
                      _buildJumpHostsTab(tokens, gutter),
                    _MachinesTab.credentials => CredentialsManagerSection(
                        controller: widget.controller,
                        credentials: _credentials,
                        onChanged: _reloadAll,
                      ),
                    _MachinesTab.discover => SshImportDiscoverSection(
                        controller: widget.controller,
                        onImported: _reloadAll,
                      ),
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMachinesTab(
    FfiAppSnapshot? snapshot,
    AnywhereTokens tokens,
    double gutter,
  ) {
    final runtimeById = <String, FfiMachineStatus>{
      for (final m in snapshot?.machines ?? const <FfiMachineStatus>[])
        m.machineId: m,
    };
    final profileById = <String, FfiSshProfileRecord>{
      for (final p in _profiles) p.id: p,
    };
    final allIds = <String>{
      ...profileById.keys,
      ...runtimeById.keys,
    }.toList(growable: false);

    return ListView(
      padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 32),
      children: <Widget>[
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton.icon(
            key: const ValueKey<String>('add-profile-btn'),
            style: instrumentPrimaryButtonStyle(context),
            onPressed: () => _openProfileEditor(),
            icon: const Icon(LucideIcons300.plus, size: 18),
            label: Text(context.l10n.machinesAddProfile),
          ),
        ),
        ..._buildMessages(tokens),
        InstrumentSectionHeader(
          context.l10n.machinesTabMachines,
          trailing: Text(
            '${allIds.length}',
            style: AnywhereTypography.microMeta(tokens),
          ),
        ),
        if (allIds.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Text(
              context.l10n.machinesEmpty,
              style: AnywhereTypography.cardSecondary(tokens),
            ),
          )
        else
          for (final id in allIds)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildMachineCard(
                id: id,
                profile: profileById[id],
                status: runtimeById[id],
                tokens: tokens,
              ),
            ),
      ],
    );
  }

  List<Widget> _buildMessages(AnywhereTokens tokens) {
    return <Widget>[
      if (_error != null) ...<Widget>[
        const SizedBox(height: 12),
        InstrumentCallout(
          icon: LucideIcons300.triangleAlert,
          title: context.l10n.machinesError,
          body: _error,
          accentColor: tokens.signalDanger,
        ),
      ],
      if (_feedback != null) ...<Widget>[
        const SizedBox(height: 12),
        InstrumentCallout(
          icon: LucideIcons300.check,
          title: _feedback!,
          accentColor: tokens.signalPositive,
        ),
      ],
    ];
  }

  Widget _buildMachineCard({
    required String id,
    required FfiSshProfileRecord? profile,
    required FfiMachineStatus? status,
    required AnywhereTokens tokens,
  }) {
    final issues = _readinessByMachine[id] ?? const <FfiHostReadinessIssue>[];
    final state = status?.state ?? FfiMachineConnectionState.disconnected;
    final stateColor = tokens.colorForMachineState(state);
    final jump = profile?.jumpHostId != null
        ? _jumpHosts.where((j) => j.id == profile!.jumpHostId).firstOrNull
        : null;
    final easyTier = profile?.easytierNetworkId != null
        ? _easyTierNetworks
            .where((n) => n.id == profile!.easytierNetworkId)
            .firstOrNull
        : null;
    final isRebuilt = status?.hintKind == FfiDisconnectHintKind.rebuiltConnect;
    final hint = status?.hintLabel;
    final showHint = isRebuilt || (hint != null && hint.isNotEmpty);
    final duplicateId = status?.deduplicatedBy;
    final duplicateOf = duplicateId == null
        ? null
        : (_profiles.where((p) => p.id == duplicateId).firstOrNull?.name ??
              duplicateId);
    final route = profile == null
        ? null
        : '${profile.username}@${profile.host}:${profile.port}'
            '${jump != null ? ' · ${context.l10n.machinesVia(jump.name)}' : ''}'
            '${easyTier != null ? ' · ${context.l10n.machinesViaEasyTier(easyTier.name)}' : ''}';

    return HerdrGroupCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: <Widget>[
                InstrumentStatusDot(color: stateColor, size: 8),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    profile?.name ?? id,
                    style: AnywhereTypography.cardPrimary(tokens),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _stateLabel(state),
                  key: ValueKey<String>('machine-state-$id'),
                  style: AnywhereTypography.microMeta(
                    tokens,
                  ).copyWith(color: stateColor),
                ),
              ],
            ),
          ),
          if (route != null)
            Padding(
              padding: const EdgeInsets.only(left: 20, top: 4, right: 8),
              child: Text(
                route,
                style: AnywhereTypography.microMeta(tokens),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (duplicateOf != null)
            Padding(
              padding: const EdgeInsets.only(left: 20, top: 4, right: 8),
              child: Text(
                context.l10n.machinesSameCoreAs(duplicateOf),
                key: ValueKey<String>('machine-duplicate-$id'),
                style: AnywhereTypography.microMeta(tokens),
              ),
            ),
          if (showHint)
            Padding(
              padding: const EdgeInsets.only(left: 20, top: 4, right: 8),
              child: Text(
                hint != null && hint.isNotEmpty
                    ? hint
                    : context.l10n.machinesRebuiltHint,
                key: ValueKey<String>('machine-hint-$id'),
                style: AnywhereTypography.microMeta(
                  tokens,
                ).copyWith(color: tokens.signalDanger),
              ),
            ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              const SizedBox(width: 12),
              if (state == FfiMachineConnectionState.connected)
                TextButton(
                  key: ValueKey<String>('machine-disconnect-$id'),
                  onPressed: () => widget.controller.client
                      .disconnectMachine(machineId: id),
                  child: Text(context.l10n.commonDisconnect),
                )
              else
                TextButton(
                  key: ValueKey<String>(
                    isRebuilt
                        ? 'machine-rebuilt-connect-$id'
                        : 'machine-connect-$id',
                  ),
                  onPressed: () => unawaited(
                    widget.controller
                        .connectMachineWithVault(id)
                        .catchError((Object err) {
                      if (!mounted) return;
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        SnackBar(content: Text('$err')),
                      );
                    }),
                  ),
                  child: Text(context.l10n.commonConnect),
                ),
              if (profile != null)
                TextButton(
                  key: ValueKey<String>('machine-edit-$id'),
                  style: TextButton.styleFrom(
                    foregroundColor: tokens.fgSecondary,
                  ),
                  onPressed: () => _openProfileEditor(existing: profile),
                  child: Text(context.l10n.commonEdit),
                ),
              const Spacer(),
              if (profile != null)
                InstrumentIconButton(
                  key: ValueKey<String>('machine-delete-$id'),
                  icon: LucideIcons300.trash2,
                  tooltip: context.l10n.machinesDeleteProfile,
                  iconSize: 18,
                  iconColor: tokens.fgMuted,
                  onPressed: () async {
                    await widget.controller.client
                        .deleteSshProfile(id: profile.id);
                    await _reloadAll();
                  },
                ),
            ],
          ),
          // Host readiness diagnostics (macOS FDA & Linux loginctl linger).
          for (final issue in issues) ...<Widget>[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 4),
              child: _buildReadinessCard(issue, tokens),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReadinessCard(
    FfiHostReadinessIssue issue,
    AnywhereTokens tokens,
  ) {
    final l10n = context.l10n;
    final isFda = issue.kind == FfiHostReadinessKind.macOsFullDiskAccess;
    final title = isFda ? l10n.machinesFdaTitle : l10n.machinesLingerTitle;
    final fixCommand = isFda
        ? (issue.command ??
            issue.settingsUrl ??
            'open "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"')
        : (issue.command ??
            'sudo loginctl enable-linger ${issue.user ?? r'$USER'}');
    final body = isFda
        ? '${l10n.machinesFdaBody(issue.binaryPath ?? 'herdr-core')}\n$fixCommand'
        : '${l10n.machinesLingerBody(issue.user ?? l10n.machinesThisUser)}\n$fixCommand';

    return InstrumentCallout(
      icon: isFda ? LucideIcons300.shieldAlert : LucideIcons300.triangleAlert,
      title: title,
      body: body,
      accentColor: tokens.signalNeedsYou,
      trailing: InstrumentIconButton(
        key: ValueKey<String>('readiness-copy-${issue.kind.name}'),
        icon: LucideIcons300.copy,
        tooltip: l10n.machinesCopyFix,
        iconSize: 18,
        iconColor: tokens.fgSecondary,
        onPressed: () async {
          await widget.controller.platform.mediaAndClipboard
              .writeClipboardText(fixCommand);
          if (mounted) {
            setState(() => _feedback = context.l10n.machinesFixCopied);
          }
        },
      ),
    );
  }

  Widget _buildJumpHostsTab(AnywhereTokens tokens, double gutter) {
    return ListView(
      padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 32),
      children: <Widget>[
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton.icon(
            key: const ValueKey<String>('add-jump-host-btn'),
            style: instrumentPrimaryButtonStyle(context),
            onPressed: () => _openJumpHostEditor(),
            icon: const Icon(LucideIcons300.plus, size: 18),
            label: Text(context.l10n.machinesAddJumpHost),
          ),
        ),
        InstrumentSectionHeader(
          context.l10n.machinesJumpHostsHeader,
          trailing: Text(
            '${_jumpHosts.length}',
            style: AnywhereTypography.microMeta(tokens),
          ),
        ),
        if (_jumpHosts.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Text(
              context.l10n.machinesJumpHostsEmpty,
              style: AnywhereTypography.cardSecondary(tokens),
            ),
          )
        else
          HerdrGroupCard.list(
            children: <Widget>[
              for (final jh in _jumpHosts)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              jh.name,
                              style: AnywhereTypography.cardPrimary(tokens),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${jh.username}@${jh.host}:${jh.port}',
                              style: AnywhereTypography.microMeta(tokens),
                            ),
                          ],
                        ),
                      ),
                      InstrumentIconButton(
                        icon: LucideIcons300.pencil,
                        tooltip: context.l10n.machinesEditJumpHost,
                        iconSize: 18,
                        iconColor: tokens.fgSecondary,
                        onPressed: () => _openJumpHostEditor(existing: jh),
                      ),
                      InstrumentIconButton(
                        icon: LucideIcons300.trash2,
                        tooltip: context.l10n.machinesDeleteJumpHost,
                        iconSize: 18,
                        iconColor: tokens.fgMuted,
                        onPressed: () async {
                          await widget.controller.client
                              .deleteJumpHost(id: jh.id);
                          await _reloadAll();
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        const SizedBox(height: 24),
        InstrumentSectionHeader(
          context.l10n.machinesEasyTierHeader,
          trailing: Text(
            '${_easyTierNetworks.length}',
            style: AnywhereTypography.microMeta(tokens),
          ),
        ),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton.icon(
            key: const ValueKey<String>('add-easytier-btn'),
            style: OutlinedButton.styleFrom(
              foregroundColor: tokens.fgPrimary,
              side: BorderSide(color: tokens.borderHairline),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => _openEasyTierEditor(),
            icon: const Icon(LucideIcons300.plus, size: 18),
            label: Text(context.l10n.machinesAddEasyTier),
          ),
        ),
        const SizedBox(height: 10),
        if (_easyTierNetworks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Text(
              context.l10n.machinesEasyTierEmpty,
              style: AnywhereTypography.cardSecondary(tokens),
            ),
          )
        else
          HerdrGroupCard.list(
            children: <Widget>[
              for (final net in _easyTierNetworks)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              net.name,
                              style: AnywhereTypography.cardPrimary(tokens),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${net.networkName} · '
                              '${context.l10n.machinesEasyTierPeersCount(net.peers.length)} · '
                              '${net.encryptionAlgorithm}',
                              style: AnywhereTypography.microMeta(tokens),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      InstrumentIconButton(
                        key: ValueKey<String>('easytier-edit-${net.id}'),
                        icon: LucideIcons300.pencil,
                        tooltip: context.l10n.machinesEditEasyTier,
                        iconSize: 18,
                        iconColor: tokens.fgSecondary,
                        onPressed: () => _openEasyTierEditor(existing: net),
                      ),
                      InstrumentIconButton(
                        key: ValueKey<String>('easytier-delete-${net.id}'),
                        icon: LucideIcons300.trash2,
                        tooltip: context.l10n.machinesDeleteEasyTier,
                        iconSize: 18,
                        iconColor: tokens.fgMuted,
                        onPressed: () async {
                          try {
                            final deleted = await widget.controller.client
                                .deleteEasyTierNetwork(id: net.id);
                            final slotId = net.secretSlotId;
                            if (deleted &&
                                slotId != null &&
                                slotId.isNotEmpty) {
                              await widget.controller.platform.credentialVault
                                  .deleteSecret(slotId);
                            }
                            await _reloadAll();
                          } catch (err) {
                            if (mounted) setState(() => _error = '$err');
                          }
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }

  String _stateLabel(FfiMachineConnectionState state) {
    final l10n = context.l10n;
    return switch (state) {
      FfiMachineConnectionState.connected => l10n.machinesStateConnected,
      FfiMachineConnectionState.degraded => l10n.machinesStateDegraded,
      FfiMachineConnectionState.authPaused => l10n.machinesStateAuthPaused,
      FfiMachineConnectionState.suspended => l10n.machinesStateSuspended,
      FfiMachineConnectionState.connectingJump =>
        l10n.machinesStateConnectingJump,
      FfiMachineConnectionState.connectingTarget =>
        l10n.machinesStateConnecting,
      FfiMachineConnectionState.verifyingHostKey =>
        l10n.machinesStateVerifyingHostKey,
      FfiMachineConnectionState.authenticating =>
        l10n.machinesStateAuthenticating,
      FfiMachineConnectionState.handshaking => l10n.machinesStateHandshaking,
      FfiMachineConnectionState.disconnected => l10n.machinesStateOffline,
    };
  }
}

/// Full-screen editor scaffold: close button, titled bar, scrolling form, and
/// a docked `Cancel` / `Save` bar.
class _EditorPage extends StatelessWidget {
  const _EditorPage({
    required this.title,
    required this.formKey,
    required this.saveKey,
    required this.saving,
    required this.onSave,
    required this.children,
  });

  final String title;
  final GlobalKey<FormState> formKey;
  final Key saveKey;
  final bool saving;
  final VoidCallback onSave;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final gutter = instrumentGutter(context);
    return Scaffold(
      backgroundColor: tokens.bgCanvas,
      appBar: AppBar(
        backgroundColor: tokens.bgCanvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: InstrumentIconButton(
          icon: LucideIcons300.x,
          tooltip: context.l10n.commonClose,
          iconColor: tokens.fgPrimary,
          onPressed: saving ? null : () => Navigator.of(context).pop(false),
        ),
        titleSpacing: 4,
        title: Text(title, style: AnywhereTypography.title(tokens)),
      ),
      body: Form(
        key: formKey,
        child: ListView(
          padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 24),
          children: children,
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.bgCanvas,
            border: Border(top: BorderSide(color: tokens.borderHairline)),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 10),
            child: Row(
              children: <Widget>[
                TextButton(
                  onPressed:
                      saving ? null : () => Navigator.of(context).pop(false),
                  child: Text(context.l10n.commonCancel),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: FilledButton(
                      key: saveKey,
                      style: instrumentPrimaryButtonStyle(context),
                      onPressed: saving ? null : onSave,
                      child: Text(context.l10n.commonSave),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Collapsible `Advanced` group: a 48dp toggle row revealing optional fields.
class _AdvancedSection extends StatelessWidget {
  const _AdvancedSection({
    required this.expanded,
    required this.onToggle,
    required this.children,
  });

  final bool expanded;
  final VoidCallback onToggle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 16),
        Semantics(
          button: true,
          expanded: expanded,
          child: InkWell(
            key: const ValueKey<String>('editor-advanced-toggle'),
            onTap: onToggle,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.l10n.profileAdvanced,
                        style: AnywhereTypography.sectionKicker(tokens),
                      ),
                    ),
                    ExcludeSemantics(
                      child: Icon(
                        expanded
                            ? LucideIcons300.chevronUp
                            : LucideIcons300.chevronDown,
                        size: 18,
                        color: tokens.fgMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (expanded) ...children,
      ],
    );
  }
}

String? _requiredField(String? v, String message) =>
    (v == null || v.trim().isEmpty) ? message : null;

String? _validPort(String? v) {
  final p = int.tryParse(v?.trim() ?? '');
  if (p == null || p < 1 || p > 65535) return '1-65535';
  return null;
}

Widget _hostPortRow({
  required AnywhereTokens tokens,
  required AppLocalizations l10n,
  required Key hostKey,
  required Key portKey,
  required TextEditingController hostCtrl,
  required TextEditingController portCtrl,
}) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Expanded(
        flex: 3,
        child: TextFormField(
          key: hostKey,
          controller: hostCtrl,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: instrumentInputDecoration(
            tokens,
            labelText: l10n.profileHost,
            hintText: l10n.profileHostHint,
          ),
          validator: (String? v) => _requiredField(v, l10n.profileRequired),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: TextFormField(
          key: portKey,
          controller: portCtrl,
          keyboardType: TextInputType.number,
          decoration: instrumentInputDecoration(
            tokens,
            labelText: l10n.profilePort,
          ),
          validator: _validPort,
        ),
      ),
    ],
  );
}

class _SshProfileEditorPage extends StatefulWidget {
  const _SshProfileEditorPage({
    required this.controller,
    required this.jumpHosts,
    required this.easyTierNetworks,
    required this.credentials,
    this.existing,
  });

  final AnywhereController controller;
  final List<FfiJumpHostRecord> jumpHosts;
  final List<FfiEasyTierNetworkRecord> easyTierNetworks;
  final List<FfiSshCredentialMetaRecord> credentials;
  final FfiSshProfileRecord? existing;

  @override
  State<_SshProfileEditorPage> createState() => _SshProfileEditorPageState();
}

class _SshProfileEditorPageState extends State<_SshProfileEditorPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _hostCtrl;
  late final TextEditingController _portCtrl;
  late final TextEditingController _userCtrl;
  late final TextEditingController _hcSessionCtrl;
  late final TextEditingController _herdrBinCtrl;
  String? _jumpHostId;
  String? _easyTierNetworkId;
  late final SignInChoice _signIn;
  FfiRemoteOs _remoteOs = FfiRemoteOs.unix;
  bool _enabled = true;
  bool _saving = false;
  bool _advancedOpen = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _hostCtrl = TextEditingController(text: e?.host ?? '');
    _portCtrl = TextEditingController(text: '${e?.port ?? 22}');
    _userCtrl = TextEditingController(text: e?.username ?? '');
    _hcSessionCtrl = TextEditingController(text: e?.hcSession ?? '');
    _herdrBinCtrl = TextEditingController(text: e?.herdrCoreBin ?? '');
    _jumpHostId = e?.jumpHostId;
    _easyTierNetworkId = e?.easytierNetworkId;
    _signIn = SignInChoice(
      boundSlotId: e?.credentialSlotId,
      credentials: widget.credentials,
      isNew: e == null,
    );
    _remoteOs = e?.remoteOs ?? FfiRemoteOs.unix;
    _enabled = e?.enabled ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _userCtrl.dispose();
    _hcSessionCtrl.dispose();
    _herdrBinCtrl.dispose();
    _signIn.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_formKey.currentState?.validate() != true) return;
    setState(() => _saving = true);
    try {
      final nowMs = BigInt.from(DateTime.now().millisecondsSinceEpoch);
      final id = widget.existing?.id ?? 'm-$nowMs';
      final session = _hcSessionCtrl.text.trim();
      final bin = _herdrBinCtrl.text.trim();
      final credentialSlotId = await _signIn.save(
        widget.controller,
        label: passwordCredentialLabel(
          _userCtrl.text.trim(),
          _hostCtrl.text.trim(),
          int.parse(_portCtrl.text.trim()),
        ),
      );
      await widget.controller.client.upsertSshProfile(
        record: FfiSshProfileRecord(
          id: id,
          name: _nameCtrl.text.trim(),
          host: _hostCtrl.text.trim(),
          port: int.parse(_portCtrl.text.trim()),
          username: _userCtrl.text.trim(),
          jumpHostId: _jumpHostId,
          easytierNetworkId: _easyTierNetworkId,
          credentialSlotId: credentialSlotId,
          hcSession: session.isEmpty ? null : session,
          herdrCoreBin: bin.isEmpty ? null : bin,
          remoteOs: _remoteOs,
          enabled: _enabled,
          lastCoreId: widget.existing?.lastCoreId,
          createdMs: widget.existing?.createdMs ?? nowMs,
          updatedMs: nowMs,
        ),
      );
      await _signIn.cleanupSupersededPassword(widget.controller);
      if (mounted) Navigator.of(context).pop(true);
    } catch (err) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('$err')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final validJumpId =
        widget.jumpHosts.any((j) => j.id == _jumpHostId) ? _jumpHostId : null;
    final validEasyTierId =
        widget.easyTierNetworks.any((n) => n.id == _easyTierNetworkId)
            ? _easyTierNetworkId
            : null;

    return _EditorPage(
      title: widget.existing == null
          ? context.l10n.profileNewTitle
          : context.l10n.profileEditTitle,
      formKey: _formKey,
      saveKey: const ValueKey<String>('profile-save-btn'),
      saving: _saving,
      onSave: () => _save(),
      children: <Widget>[
        InstrumentSectionHeader(
          context.l10n.profileSectionMachine,
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
        ),
        TextFormField(
          key: const ValueKey<String>('profile-name-field'),
          controller: _nameCtrl,
          decoration: instrumentInputDecoration(
            tokens,
            labelText: context.l10n.profileName,
            hintText: context.l10n.profileNameHint,
          ),
          validator: (String? v) =>
              _requiredField(v, context.l10n.profileNameRequired),
        ),
        const SizedBox(height: 12),
        _hostPortRow(
          tokens: tokens,
          l10n: context.l10n,
          hostKey: const ValueKey<String>('profile-host-field'),
          portKey: const ValueKey<String>('profile-port-field'),
          hostCtrl: _hostCtrl,
          portCtrl: _portCtrl,
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const ValueKey<String>('profile-user-field'),
          controller: _userCtrl,
          autocorrect: false,
          decoration: instrumentInputDecoration(
            tokens,
            labelText: context.l10n.profileUsername,
            hintText: context.l10n.profileUsernameHint,
          ),
          validator: (String? v) =>
              _requiredField(v, context.l10n.profileUsernameRequired),
        ),
        InstrumentSectionHeader(
          context.l10n.profileSectionRoute,
          padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
        ),
        DropdownButtonFormField<String?>(
          isExpanded: true,
          icon: Icon(
            LucideIcons300.chevronDown,
            size: 18,
            color: tokens.fgMuted,
          ),
          key: const ValueKey<String>('profile-jump-picker'),
          initialValue: validJumpId,
          dropdownColor: tokens.bgSurfaceRaised,
          decoration: instrumentInputDecoration(
            tokens,
            labelText: context.l10n.profileJumpHost,
            helperText: context.l10n.profileJumpHostHelper,
          ),
          items: <DropdownMenuItem<String?>>[
            DropdownMenuItem<String?>(
              value: null,
              child: Text(
                context.l10n.profileDirect,
                style: AnywhereTypography.cardPrimary(tokens),
              ),
            ),
            for (final jh in widget.jumpHosts)
              DropdownMenuItem<String?>(
                value: jh.id,
                child: Text(
                  '${jh.name} (${jh.host})',
                  style: AnywhereTypography.cardPrimary(tokens),
                ),
              ),
          ],
          onChanged: (String? v) => setState(() => _jumpHostId = v),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          isExpanded: true,
          icon: Icon(
            LucideIcons300.chevronDown,
            size: 18,
            color: tokens.fgMuted,
          ),
          key: const ValueKey<String>('profile-easytier-picker'),
          initialValue: validEasyTierId,
          dropdownColor: tokens.bgSurfaceRaised,
          decoration: instrumentInputDecoration(
            tokens,
            labelText: context.l10n.profileEasyTierNetwork,
            helperText: context.l10n.profileEasyTierHelper,
          ),
          items: <DropdownMenuItem<String?>>[
            DropdownMenuItem<String?>(
              value: null,
              child: Text(
                context.l10n.profileEasyTierNone,
                style: AnywhereTypography.cardPrimary(tokens),
              ),
            ),
            for (final net in widget.easyTierNetworks)
              DropdownMenuItem<String?>(
                value: net.id,
                child: Text(
                  '${net.name} (${net.networkName})',
                  style: AnywhereTypography.cardPrimary(tokens),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (String? v) => setState(() => _easyTierNetworkId = v),
        ),
        InstrumentSectionHeader(
          context.l10n.profileSectionAuth,
          padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
        ),
        SignInFields(
          choice: _signIn,
          credentials: widget.credentials,
          keyPickerKey: const ValueKey<String>('profile-credential-picker'),
          onChanged: () => setState(() {}),
        ),
        _AdvancedSection(
          expanded: _advancedOpen,
          onToggle: () => setState(() => _advancedOpen = !_advancedOpen),
          children: <Widget>[
            const SizedBox(height: 8),
            TextFormField(
              key: const ValueKey<String>('profile-hc-session-field'),
              controller: _hcSessionCtrl,
              decoration: instrumentInputDecoration(
                tokens,
                labelText: context.l10n.profileHcSession,
                hintText: context.l10n.profileOptional,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const ValueKey<String>('profile-herdr-bin-field'),
              controller: _herdrBinCtrl,
              autocorrect: false,
              decoration: instrumentInputDecoration(
                tokens,
                labelText: context.l10n.profileHerdrBin,
                hintText: context.l10n.profileHerdrBinHint,
              ),
            ),
            const SizedBox(height: 12),
            InstrumentSegmentedControl<FfiRemoteOs>(
              selected: _remoteOs,
              onChanged: (FfiRemoteOs next) => setState(() => _remoteOs = next),
              segments: const <InstrumentSegment<FfiRemoteOs>>[
                InstrumentSegment<FfiRemoteOs>(
                  value: FfiRemoteOs.unix,
                  label: 'Unix / macOS',
                ),
                InstrumentSegment<FfiRemoteOs>(
                  value: FfiRemoteOs.windows,
                  label: 'Windows',
                ),
              ],
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              key: const ValueKey<String>('profile-enabled-switch'),
              value: _enabled,
              onChanged: (bool v) => setState(() => _enabled = v),
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(
                context.l10n.profileEnabled,
                style: AnywhereTypography.title(tokens),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _JumpHostEditorPage extends StatefulWidget {
  const _JumpHostEditorPage({
    required this.controller,
    required this.credentials,
    this.existing,
  });

  final AnywhereController controller;
  final List<FfiSshCredentialMetaRecord> credentials;
  final FfiJumpHostRecord? existing;

  @override
  State<_JumpHostEditorPage> createState() => _JumpHostEditorPageState();
}

class _JumpHostEditorPageState extends State<_JumpHostEditorPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _hostCtrl;
  late final TextEditingController _portCtrl;
  late final TextEditingController _userCtrl;
  late final SignInChoice _signIn;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _hostCtrl = TextEditingController(text: e?.host ?? '');
    _portCtrl = TextEditingController(text: '${e?.port ?? 22}');
    _userCtrl = TextEditingController(text: e?.username ?? '');
    _signIn = SignInChoice(
      boundSlotId: e?.credentialSlotId,
      credentials: widget.credentials,
      isNew: e == null,
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _userCtrl.dispose();
    _signIn.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_formKey.currentState?.validate() != true) return;
    setState(() => _saving = true);
    try {
      final nowMs = BigInt.from(DateTime.now().millisecondsSinceEpoch);
      final credentialSlotId = await _signIn.save(
        widget.controller,
        label: passwordCredentialLabel(
          _userCtrl.text.trim(),
          _hostCtrl.text.trim(),
          int.parse(_portCtrl.text.trim()),
        ),
      );
      await widget.controller.client.upsertJumpHost(
        record: FfiJumpHostRecord(
          id: widget.existing?.id ?? 'jh-$nowMs',
          name: _nameCtrl.text.trim(),
          host: _hostCtrl.text.trim(),
          port: int.parse(_portCtrl.text.trim()),
          username: _userCtrl.text.trim(),
          credentialSlotId: credentialSlotId,
          createdMs: widget.existing?.createdMs ?? nowMs,
          updatedMs: nowMs,
        ),
      );
      await _signIn.cleanupSupersededPassword(widget.controller);
      if (mounted) Navigator.of(context).pop(true);
    } catch (err) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('$err')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return _EditorPage(
      title: widget.existing == null
          ? context.l10n.jumpHostNewTitle
          : context.l10n.jumpHostEditTitle,
      formKey: _formKey,
      saveKey: const ValueKey<String>('jump-save-btn'),
      saving: _saving,
      onSave: () => _save(),
      children: <Widget>[
        InstrumentSectionHeader(
          context.l10n.jumpHostSection,
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
        ),
        TextFormField(
          key: const ValueKey<String>('jump-name-field'),
          controller: _nameCtrl,
          decoration: instrumentInputDecoration(
            tokens,
            labelText: context.l10n.profileName,
            hintText: context.l10n.jumpHostNameHint,
          ),
          validator: (String? v) =>
              _requiredField(v, context.l10n.profileNameRequired),
        ),
        const SizedBox(height: 12),
        _hostPortRow(
          tokens: tokens,
          l10n: context.l10n,
          hostKey: const ValueKey<String>('jump-host-field'),
          portKey: const ValueKey<String>('jump-port-field'),
          hostCtrl: _hostCtrl,
          portCtrl: _portCtrl,
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const ValueKey<String>('jump-user-field'),
          controller: _userCtrl,
          autocorrect: false,
          decoration: instrumentInputDecoration(
            tokens,
            labelText: context.l10n.profileUsername,
          ),
          validator: (String? v) =>
              _requiredField(v, context.l10n.profileUsernameRequired),
        ),
        InstrumentSectionHeader(
          context.l10n.profileSectionAuth,
          padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
        ),
        SignInFields(
          choice: _signIn,
          credentials: widget.credentials,
          keyPickerKey: const ValueKey<String>('jump-credential-picker'),
          onChanged: () => setState(() {}),
        ),
      ],
    );
  }
}

const List<String> _kEasyTierAllowedAlgorithms = <String>[
  'aes-gcm',
  'aes-256-gcm',
  'chacha20',
];

const Set<String> _kEasyTierAllowedSchemes = <String>{
  'tcp',
  'udp',
  'ws',
  'wss',
};

List<String> _parsePeerUrls(String raw) => raw
    .split(RegExp(r'[\r\n,]+'))
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty)
    .toList(growable: false);

bool _isValidEasyTierPeerUrl(String raw) {
  final uri = Uri.tryParse(raw);
  if (uri == null || !_kEasyTierAllowedSchemes.contains(uri.scheme)) {
    return false;
  }
  if (uri.host.isEmpty) return false;
  if (uri.scheme == 'tcp' || uri.scheme == 'udp') {
    return uri.hasPort && uri.port > 0 && uri.port <= 65535;
  }
  return !uri.hasPort || (uri.port > 0 && uri.port <= 65535);
}

bool _isValidIpv4Cidr(String raw) {
  final parts = raw.split('/');
  if (parts.length != 2) return false;
  final prefix = int.tryParse(parts[1]);
  if (prefix == null || prefix < 0 || prefix > 32) return false;
  final octets = parts[0].split('.');
  if (octets.length != 4) return false;
  for (final o in octets) {
    final n = int.tryParse(o);
    if (n == null || n < 0 || n > 255) return false;
  }
  return true;
}

bool _isValidStunServer(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return false;
  if (RegExp(r'[\s\x00-\x1f\x7f]').hasMatch(trimmed)) return false;
  if (trimmed.contains('://') ||
      trimmed.contains('/') ||
      trimmed.toLowerCase().startsWith('txt:')) {
    return false;
  }
  if (trimmed.startsWith('[')) {
    final endBracket = trimmed.indexOf(']');
    if (endBracket <= 1) return false;
    final rest = trimmed.substring(endBracket + 1);
    if (rest.isEmpty) return true;
    if (!rest.startsWith(':')) return false;
    final port = int.tryParse(rest.substring(1));
    return port != null && port >= 1 && port <= 65535;
  }
  final firstColon = trimmed.indexOf(':');
  final lastColon = trimmed.lastIndexOf(':');
  if (firstColon != -1) {
    if (firstColon != lastColon) {
      // Bare IPv6 literal without port: allow hex + colons only.
      return RegExp(r'^[0-9a-fA-F:]+$').hasMatch(trimmed);
    }
    final host = trimmed.substring(0, lastColon);
    final port = int.tryParse(trimmed.substring(lastColon + 1));
    if (host.isEmpty || port == null || port < 1 || port > 65535) {
      return false;
    }
  }
  return true;
}

class _EasyTierNetworkEditorPage extends StatefulWidget {
  const _EasyTierNetworkEditorPage({
    required this.controller,
    this.existing,
  });

  final AnywhereController controller;
  final FfiEasyTierNetworkRecord? existing;

  @override
  State<_EasyTierNetworkEditorPage> createState() =>
      _EasyTierNetworkEditorPageState();
}

class _EasyTierNetworkEditorPageState
    extends State<_EasyTierNetworkEditorPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _networkNameCtrl;
  late final TextEditingController _secretCtrl;
  late final TextEditingController _peersCtrl;
  late final TextEditingController _ipv4Ctrl;
  late final TextEditingController _stunCtrl;
  late String _encryptionAlgorithm;
  late bool _disableP2p;
  late final String _networkId;
  bool _obscureSecret = true;
  bool _saving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _networkId = e?.id ?? 'et-${DateTime.now().millisecondsSinceEpoch}';
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _networkNameCtrl = TextEditingController(text: e?.networkName ?? '');
    _secretCtrl = TextEditingController();
    _peersCtrl = TextEditingController(text: e?.peers.join('\n') ?? '');
    _ipv4Ctrl = TextEditingController(text: e?.ipv4 ?? '');
    _stunCtrl = TextEditingController(text: e?.stunServers.join('\n') ?? '');
    _encryptionAlgorithm =
        _kEasyTierAllowedAlgorithms.contains(e?.encryptionAlgorithm)
            ? e!.encryptionAlgorithm
            : 'aes-gcm';
    _disableP2p = e?.disableP2P ?? false;
  }

  @override
  void dispose() {
    _secretCtrl.clear();
    _nameCtrl.dispose();
    _networkNameCtrl.dispose();
    _secretCtrl.dispose();
    _peersCtrl.dispose();
    _ipv4Ctrl.dispose();
    _stunCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_formKey.currentState?.validate() != true) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final nowMs = BigInt.from(DateTime.now().millisecondsSinceEpoch);
      final id = _networkId;
      final secret = _secretCtrl.text;
      final existingSlotId = widget.existing?.secretSlotId;
      final secretSlotId =
          secret.isNotEmpty ? (existingSlotId ?? 'et-secret-$id') : existingSlotId;
      final ipv4Text = _ipv4Ctrl.text.trim();
      // Persist validated record in Rust BEFORE mutating CredentialVault so a
      // rejected config never orphans or overwrites an existing Vault secret.
      await widget.controller.client.upsertEasyTierNetwork(
        record: FfiEasyTierNetworkRecord(
          id: id,
          name: _nameCtrl.text.trim(),
          networkName: _networkNameCtrl.text.trim(),
          secretSlotId: secretSlotId,
          peers: _parsePeerUrls(_peersCtrl.text),
          ipv4: ipv4Text.isEmpty ? null : ipv4Text,
          encryptionAlgorithm: _encryptionAlgorithm,
          disableP2P: _disableP2p,
          stunServers: _disableP2p
              ? const <String>[]
              : _parsePeerUrls(_stunCtrl.text),
          createdMs: widget.existing?.createdMs ?? nowMs,
          updatedMs: nowMs,
        ),
      );
      if (secret.isNotEmpty && secretSlotId != null) {
        await widget.controller.platform.credentialVault.writeSecret(
          secretSlotId,
          CredentialSecretPayload.password(secret),
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (err) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = '$err';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final l10n = context.l10n;
    final hasSavedSecret = widget.existing?.secretSlotId != null &&
        widget.existing!.secretSlotId!.isNotEmpty;

    return _EditorPage(
      title: widget.existing == null
          ? l10n.easyTierNewTitle
          : l10n.easyTierEditTitle,
      formKey: _formKey,
      saveKey: const ValueKey<String>('easytier-save-btn'),
      saving: _saving,
      onSave: () => _save(),
      children: <Widget>[
        const SizedBox(height: 8),
        InstrumentCallout(
          icon: LucideIcons300.shieldCheck,
          title: l10n.machinesEasyTierHeader,
          body: l10n.easyTierInAppNotice,
          accentColor: tokens.fgSecondary,
        ),
        if (_saveError != null) ...<Widget>[
          const SizedBox(height: 12),
          InstrumentCallout(
            icon: LucideIcons300.triangleAlert,
            title: l10n.machinesError,
            body: _saveError,
            accentColor: tokens.signalDanger,
          ),
        ],
        InstrumentSectionHeader(
          l10n.easyTierSectionNetwork,
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
        ),
        TextFormField(
          key: const ValueKey<String>('easytier-name-field'),
          controller: _nameCtrl,
          decoration: instrumentInputDecoration(
            tokens,
            labelText: l10n.profileName,
            hintText: l10n.easyTierNameHint,
          ),
          validator: (String? v) =>
              _requiredField(v, l10n.profileNameRequired),
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const ValueKey<String>('easytier-network-name-field'),
          controller: _networkNameCtrl,
          autocorrect: false,
          decoration: instrumentInputDecoration(
            tokens,
            labelText: l10n.easyTierNetworkName,
            hintText: l10n.easyTierNetworkNameHint,
          ),
          validator: (String? v) =>
              _requiredField(v, l10n.easyTierNetworkNameRequired),
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const ValueKey<String>('easytier-secret-field'),
          controller: _secretCtrl,
          obscureText: _obscureSecret,
          autocorrect: false,
          enableSuggestions: false,
          decoration: instrumentInputDecoration(
            tokens,
            labelText: l10n.easyTierNetworkSecret,
            hintText: hasSavedSecret ? l10n.easyTierNetworkSecretSaved : null,
            helperText: l10n.easyTierNetworkSecretHelper,
          ).copyWith(
            suffixIcon: IconButton(
              icon: Icon(
                _obscureSecret ? LucideIcons300.eye : LucideIcons300.eyeOff,
                size: 18,
                color: tokens.fgMuted,
              ),
              tooltip: _obscureSecret
                  ? l10n.signInShowPassword
                  : l10n.signInHidePassword,
              onPressed: () =>
                  setState(() => _obscureSecret = !_obscureSecret),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const ValueKey<String>('easytier-peers-field'),
          controller: _peersCtrl,
          keyboardType: TextInputType.multiline,
          minLines: 2,
          maxLines: 4,
          autocorrect: false,
          decoration: instrumentInputDecoration(
            tokens,
            labelText: l10n.easyTierPeers,
            hintText: l10n.easyTierPeersHint,
            helperText: l10n.easyTierPeersHelper,
          ),
          validator: (String? v) {
            final peers = _parsePeerUrls(v ?? '');
            if (peers.isEmpty || peers.any((p) => !_isValidEasyTierPeerUrl(p))) {
              return l10n.easyTierPeersRequired;
            }
            return null;
          },
        ),
        InstrumentSectionHeader(
          l10n.easyTierSectionSecurity,
          padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
        ),
        DropdownButtonFormField<String>(
          isExpanded: true,
          icon: Icon(
            LucideIcons300.chevronDown,
            size: 18,
            color: tokens.fgMuted,
          ),
          key: const ValueKey<String>('easytier-encryption-picker'),
          initialValue: _encryptionAlgorithm,
          dropdownColor: tokens.bgSurfaceRaised,
          decoration: instrumentInputDecoration(
            tokens,
            labelText: l10n.easyTierEncryption,
          ),
          items: <DropdownMenuItem<String>>[
            for (final alg in _kEasyTierAllowedAlgorithms)
              DropdownMenuItem<String>(
                value: alg,
                child: Text(
                  alg,
                  style: AnywhereTypography.cardPrimary(tokens),
                ),
              ),
          ],
          onChanged: (String? v) {
            if (v != null) setState(() => _encryptionAlgorithm = v);
          },
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const ValueKey<String>('easytier-ipv4-field'),
          controller: _ipv4Ctrl,
          autocorrect: false,
          decoration: instrumentInputDecoration(
            tokens,
            labelText: l10n.easyTierIpv4,
            hintText: l10n.easyTierIpv4Hint,
          ),
          validator: (String? v) {
            final trimmed = v?.trim() ?? '';
            if (trimmed.isEmpty) return null;
            return _isValidIpv4Cidr(trimmed) ? null : l10n.easyTierIpv4Invalid;
          },
        ),
        const SizedBox(height: 4),
        SwitchListTile(
          key: const ValueKey<String>('easytier-disable-p2p-switch'),
          value: _disableP2p,
          onChanged: (bool v) => setState(() => _disableP2p = v),
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: Text(
            l10n.easyTierDisableP2p,
            style: AnywhereTypography.title(tokens),
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          key: const ValueKey<String>('easytier-stun-field'),
          controller: _stunCtrl,
          enabled: !_disableP2p,
          keyboardType: TextInputType.multiline,
          minLines: 1,
          maxLines: 3,
          autocorrect: false,
          decoration: instrumentInputDecoration(
            tokens,
            labelText: l10n.easyTierStunServers,
            hintText: l10n.easyTierStunServersHint,
            helperText: l10n.easyTierStunServersHelper,
          ),
          validator: (String? v) {
            if (_disableP2p) return null;
            final stuns = _parsePeerUrls(v ?? '');
            if (stuns.any((s) => !_isValidStunServer(s))) {
              return l10n.easyTierStunServersInvalid;
            }
            return null;
          },
        ),
      ],
    );
  }
}
