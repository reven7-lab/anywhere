import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/snapshot_queries.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import 'credentials_manager_section.dart';
import 'sign_in_fields.dart';
import 'ssh_import_discover_section.dart';
import 'ssh_validators.dart';

enum _MachinesTab { machines, jumpHosts, credentials, discover }

/// Machines & SSH: 0/1-hop SSH Profiles, Jump Hosts, SSH Credentials &
/// OpenSSH CA certs, `~/.ssh/config` import with 3-source discovery, and
/// macOS FDA / Linux linger host readiness diagnostics.
class MachinesManagerScreen extends StatefulWidget {
  const MachinesManagerScreen({
    super.key,
    required this.controller,
    this.embedded = false,
    this.refreshListenable,
  });

  final AnywhereController controller;

  /// When true, renders only the body inside the host shell tab without a
  /// nested [Scaffold] or duplicate [AppBar].
  final bool embedded;

  /// Optional external trigger (e.g. a shell header Refresh action) that
  /// reloads profiles, jump hosts, credentials, and host readiness.
  final Listenable? refreshListenable;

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
  String? _feedback;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.refreshListenable?.addListener(_onRefreshRequested);
    _reloadAll();
  }

  @override
  void didUpdateWidget(covariant MachinesManagerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshListenable != widget.refreshListenable) {
      oldWidget.refreshListenable?.removeListener(_onRefreshRequested);
      widget.refreshListenable?.addListener(_onRefreshRequested);
    }
    if (oldWidget.controller != widget.controller) {
      _reloadAll();
    }
  }

  @override
  void dispose() {
    widget.refreshListenable?.removeListener(_onRefreshRequested);
    super.dispose();
  }

  void _onRefreshRequested() {
    unawaited(_reloadAll());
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
      await widget.controller.refreshConnectedHostReadiness();
    } catch (err) {
      if (mounted) setState(() => _error = '$err');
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

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.controller.snapshotListenable,
        widget.controller.hostReadinessListenable,
      ]),
      builder: (BuildContext context, _) {
        final snapshot = widget.controller.snapshot;
        final body = SafeArea(
          top: false,
          child: Column(
            children: <Widget>[
              Padding(
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  widget.embedded ? 12 : 4,
                  gutter,
                  8,
                ),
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
        );
        if (widget.embedded) return body;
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
          body: body,
        );
      },
    );
  }

  static bool _isConnectingState(FfiMachineConnectionState state) {
    return state == FfiMachineConnectionState.connectingJump ||
        state == FfiMachineConnectionState.connectingTarget ||
        state == FfiMachineConnectionState.authenticating ||
        state == FfiMachineConnectionState.handshaking;
  }

  Future<bool> _confirmDelete({
    required String title,
    required String body,
  }) async {
    final tokens = AnywhereTokens.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogCtx) => AlertDialog(
        backgroundColor: tokens.bgSurfaceRaised,
        surfaceTintColor: Colors.transparent,
        shape: instrumentDialogShape(tokens),
        title: Text(title, style: AnywhereTypography.title(tokens)),
        content: Text(body, style: AnywhereTypography.cardSecondary(tokens)),
        actions: <Widget>[
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(dialogCtx.l10n.commonCancel),
          ),
          FilledButton(
            style: instrumentDangerButtonStyle(dialogCtx),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(dialogCtx.l10n.commonDelete),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Widget _buildEmptyStateCard({
    required AnywhereTokens tokens,
    required IconData icon,
    required String message,
  }) {
    return HerdrGroupCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: tokens.bgCanvas,
              shape: BoxShape.circle,
              border: Border.all(color: tokens.borderHairline),
            ),
            alignment: Alignment.center,
            child: ExcludeSemantics(
              child: Icon(icon, size: 20, color: tokens.fgSecondary),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: AnywhereTypography.cardSecondary(tokens).copyWith(
              height: 1.45,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildMachinesTab(
    FfiAppSnapshot? snapshot,
    AnywhereTokens tokens,
    double gutter,
  ) {
    final entries = joinMachinesAndProfiles(
      profiles: _profiles,
      statuses: snapshot?.machines ?? const <FfiMachineStatus>[],
      profilesFirst: true,
    );
    final connectedCount = entries
        .where((e) => e.state == FfiMachineConnectionState.connected)
        .length;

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
            entries.isEmpty
                ? '0'
                : context.l10n.machinesConnectedSummary(
                    connectedCount,
                    entries.length,
                  ),
            style: AnywhereTypography.microMeta(tokens),
          ),
        ),
        if (entries.isEmpty)
          _buildEmptyStateCard(
            tokens: tokens,
            icon: LucideIcons300.server,
            message: context.l10n.machinesEmpty,
          )
        else
          for (final entry in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildMachineCard(
                id: entry.id,
                profile: entry.profile,
                status: entry.status,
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
          onDismiss: () => setState(() => _error = null),
        ),
      ],
      if (_feedback != null) ...<Widget>[
        const SizedBox(height: 12),
        InstrumentCallout(
          icon: LucideIcons300.check,
          title: _feedback!,
          accentColor: tokens.signalPositive,
          onDismiss: () => setState(() => _feedback = null),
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
    final issues = widget.controller.hostReadinessFor(id);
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

    final isConnecting = _isConnectingState(state);
    final isOffline =
        state == FfiMachineConnectionState.disconnected ||
        state == FfiMachineConnectionState.suspended;
    final badgeBg = isOffline
        ? tokens.bgSurfaceHover
        : (tokens.isLight
              ? (stateColor == tokens.signalNeedsYou
                    ? tokens.signalNeedsYouBg
                    : tokens.bgSurface)
              : stateColor.withValues(alpha: 0.16));
    final badgeBorder = !isOffline && tokens.isLight
        ? stateColor.withValues(alpha: 0.35)
        : null;
    final displayName = profile?.name ?? status?.name ?? id;

    return HerdrGroupCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: <Widget>[
                if (isConnecting)
                  InstrumentSpinner(size: 12, color: stateColor)
                else
                  InstrumentStatusDot(color: stateColor, size: 8),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    displayName,
                    style: AnywhereTypography.cardPrimary(tokens).copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 0,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 140),
                    child: InstrumentBadge(
                      key: ValueKey<String>('machine-state-$id'),
                      label: _stateLabel(state),
                      foreground: isOffline ? tokens.fgSecondary : stateColor,
                      background: badgeBg,
                      borderColor: badgeBorder,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (route != null)
            Padding(
              padding: const EdgeInsets.only(left: 18, top: 5, right: 8),
              child: Text(
                route,
                style: AnywhereTypography.microMeta(tokens),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (duplicateOf != null)
            Padding(
              padding: const EdgeInsets.only(left: 18, top: 4, right: 8),
              child: Text(
                context.l10n.machinesSameCoreAs(duplicateOf),
                key: ValueKey<String>('machine-duplicate-$id'),
                style: AnywhereTypography.microMeta(tokens),
              ),
            ),
          if (showHint)
            Padding(
              padding: const EdgeInsets.only(left: 18, top: 4, right: 8),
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
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Divider(height: 1, color: tokens.borderHairline),
          ),
          const SizedBox(height: 2),
          Row(
            children: <Widget>[
              if (state == FfiMachineConnectionState.connected)
                TextButton(
                  key: ValueKey<String>('machine-disconnect-$id'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: tokens.fgSecondary,
                  ),
                  onPressed: () => widget.controller.disconnectMachine(id),
                  child: Text(context.l10n.commonDisconnect),
                )
              else
                TextButton.icon(
                  key: ValueKey<String>(
                    isRebuilt
                        ? 'machine-rebuilt-connect-$id'
                        : 'machine-connect-$id',
                  ),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor:
                        isConnecting ? tokens.fgMuted : tokens.fgPrimary,
                  ),
                  onPressed: isConnecting
                      ? null
                      : () => unawaited(
                          widget.controller
                              .connectMachineWithVault(id)
                              .catchError((Object err) {
                            if (!mounted) return;
                            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                              SnackBar(content: Text('$err')),
                            );
                          }),
                        ),
                  icon: isConnecting
                      ? InstrumentSpinner(size: 13, color: tokens.signalWorking)
                      : const Icon(LucideIcons300.plugZap, size: 15),
                  label: Text(
                    isConnecting
                        ? _stateLabel(state)
                        : context.l10n.commonConnect,
                  ),
                ),
              if (profile != null) ...<Widget>[
                const SizedBox(width: 4),
                TextButton(
                  key: ValueKey<String>('machine-edit-$id'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: tokens.fgSecondary,
                  ),
                  onPressed: () => _openProfileEditor(existing: profile),
                  child: Text(context.l10n.commonEdit),
                ),
              ],
              const Spacer(),
              if (profile != null)
                InstrumentIconButton(
                  key: ValueKey<String>('machine-delete-$id'),
                  icon: LucideIcons300.trash2,
                  tooltip: context.l10n.machinesDeleteProfile,
                  iconSize: 18,
                  iconColor: tokens.fgMuted,
                  onPressed: () async {
                    final confirmed = await _confirmDelete(
                      title: context.l10n.spacesDeleteTitle(profile.name),
                      body: context.l10n.machinesDeleteProfileBody,
                    );
                    if (!confirmed || !mounted) return;
                    await widget.controller.credentials
                        .deleteProfile(profile.id);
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
          _buildEmptyStateCard(
            tokens: tokens,
            icon: LucideIcons300.route,
            message: context.l10n.machinesJumpHostsEmpty,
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
                          final confirmed = await _confirmDelete(
                            title: context.l10n.spacesDeleteTitle(jh.name),
                            body: context.l10n.machinesDeleteJumpHostBody,
                          );
                          if (!confirmed || !mounted) return;
                          await widget.controller.credentials
                              .deleteJumpHost(jh.id);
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
          _buildEmptyStateCard(
            tokens: tokens,
            icon: LucideIcons300.network,
            message: context.l10n.machinesEasyTierEmpty,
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
                          final confirmed = await _confirmDelete(
                            title: context.l10n.spacesDeleteTitle(net.name),
                            body: context.l10n.machinesDeleteEasyTierBody,
                          );
                          if (!confirmed || !mounted) return;
                          try {
                            await widget.controller.credentials
                                .deleteEasyTierNetwork(net.id);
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
      await widget.controller.credentials.saveProfileWithSignIn(
        profile: FfiSshProfileRecord(
          id: id,
          name: _nameCtrl.text.trim(),
          host: _hostCtrl.text.trim(),
          port: int.parse(_portCtrl.text.trim()),
          username: _userCtrl.text.trim(),
          jumpHostId: _jumpHostId,
          easytierNetworkId: _easyTierNetworkId,
          credentialSlotId: widget.existing?.credentialSlotId,
          hcSession: session.isEmpty ? null : session,
          herdrCoreBin: bin.isEmpty ? null : bin,
          remoteOs: _remoteOs,
          enabled: _enabled,
          lastCoreId: widget.existing?.lastCoreId,
          createdMs: widget.existing?.createdMs ?? nowMs,
          updatedMs: nowMs,
        ),
        signIn: _signIn.toSpec(),
      );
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
      await widget.controller.credentials.saveJumpHostWithSignIn(
        jumpHost: FfiJumpHostRecord(
          id: widget.existing?.id ?? 'jh-$nowMs',
          name: _nameCtrl.text.trim(),
          host: _hostCtrl.text.trim(),
          port: int.parse(_portCtrl.text.trim()),
          username: _userCtrl.text.trim(),
          credentialSlotId: widget.existing?.credentialSlotId,
          createdMs: widget.existing?.createdMs ?? nowMs,
          updatedMs: nowMs,
        ),
        signIn: _signIn.toSpec(),
      );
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
        kEasyTierAllowedAlgorithms.contains(e?.encryptionAlgorithm)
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
      final ipv4Text = _ipv4Ctrl.text.trim();
      await widget.controller.credentials.saveEasyTierNetwork(
        record: FfiEasyTierNetworkRecord(
          id: _networkId,
          name: _nameCtrl.text.trim(),
          networkName: _networkNameCtrl.text.trim(),
          secretSlotId: widget.existing?.secretSlotId,
          peers: parsePeerUrls(_peersCtrl.text),
          ipv4: ipv4Text.isEmpty ? null : ipv4Text,
          encryptionAlgorithm: _encryptionAlgorithm,
          disableP2P: _disableP2p,
          stunServers: _disableP2p
              ? const <String>[]
              : parsePeerUrls(_stunCtrl.text),
          createdMs: widget.existing?.createdMs ?? nowMs,
          updatedMs: nowMs,
        ),
        secret: _secretCtrl.text,
        previous: widget.existing,
      );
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
            final peers = parsePeerUrls(v ?? '');
            if (peers.isEmpty || peers.any((p) => !isValidEasyTierPeerUrl(p))) {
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
            for (final alg in kEasyTierAllowedAlgorithms)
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
            return isValidIpv4Cidr(trimmed) ? null : l10n.easyTierIpv4Invalid;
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
            final stuns = parsePeerUrls(v ?? '');
            if (stuns.any((s) => !isValidStunServer(s))) {
              return l10n.easyTierStunServersInvalid;
            }
            return null;
          },
        ),
      ],
    );
  }
}
