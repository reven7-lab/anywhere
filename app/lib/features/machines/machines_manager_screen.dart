import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import 'credentials_manager_section.dart';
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
        widget.controller.client.listCredentialMeta(),
      ]);
      if (!mounted) return;
      setState(() {
        _profiles = results[0] as List<FfiSshProfileRecord>;
        _jumpHosts = results[1] as List<FfiJumpHostRecord>;
        _credentials = results[2] as List<FfiSshCredentialMetaRecord>;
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
    final isRebuilt = status?.hintKind == FfiDisconnectHintKind.rebuiltConnect;
    final hint = status?.hintLabel;
    final showHint = isRebuilt || (hint != null && hint.isNotEmpty);
    final route = profile == null
        ? null
        : '${profile.username}@${profile.host}:${profile.port}'
            '${jump != null ? ' · ${context.l10n.machinesVia(jump.name)}' : ''}';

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
                  onPressed: () =>
                      widget.controller.connectMachineWithVault(id),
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

Widget _credentialPicker({
  required AnywhereTokens tokens,
  required AppLocalizations l10n,
  Key? key,
  required String? value,
  required List<FfiSshCredentialMetaRecord> credentials,
  required ValueChanged<String?> onChanged,
}) {
  return DropdownButtonFormField<String?>(
    isExpanded: true,
    icon: Icon(
      LucideIcons300.chevronDown,
      size: 18,
      color: tokens.fgMuted,
    ),
    key: key,
    initialValue: value,
    dropdownColor: tokens.bgSurfaceRaised,
    decoration: instrumentInputDecoration(
      tokens,
      labelText: l10n.profileCredential,
    ),
    items: <DropdownMenuItem<String?>>[
      DropdownMenuItem<String?>(
        value: null,
        child: Text(
          l10n.profileAskEachTime,
          style: AnywhereTypography.cardPrimary(tokens),
        ),
      ),
      for (final cred in credentials)
        DropdownMenuItem<String?>(
          value: cred.slotId,
          child: Text(
            cred.label,
            style: AnywhereTypography.cardPrimary(tokens),
          ),
        ),
    ],
    onChanged: onChanged,
  );
}

class _SshProfileEditorPage extends StatefulWidget {
  const _SshProfileEditorPage({
    required this.controller,
    required this.jumpHosts,
    required this.credentials,
    this.existing,
  });

  final AnywhereController controller;
  final List<FfiJumpHostRecord> jumpHosts;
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
  String? _credentialSlotId;
  FfiRemoteOs _remoteOs = FfiRemoteOs.unix;
  bool _enabled = true;
  bool _saving = false;
  late bool _advancedOpen;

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
    _credentialSlotId = e?.credentialSlotId;
    _remoteOs = e?.remoteOs ?? FfiRemoteOs.unix;
    _enabled = e?.enabled ?? true;
    // Open Advanced when an existing profile already customises it.
    _advancedOpen = e != null &&
        ((e.hcSession?.isNotEmpty ?? false) ||
            (e.herdrCoreBin?.isNotEmpty ?? false) ||
            e.remoteOs != FfiRemoteOs.unix ||
            !e.enabled);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _userCtrl.dispose();
    _hcSessionCtrl.dispose();
    _herdrBinCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_formKey.currentState?.validate() != true) return;
    setState(() => _saving = true);
    final nowMs = BigInt.from(DateTime.now().millisecondsSinceEpoch);
    final id = widget.existing?.id ?? 'm-$nowMs';
    final session = _hcSessionCtrl.text.trim();
    final bin = _herdrBinCtrl.text.trim();
    await widget.controller.client.upsertSshProfile(
      record: FfiSshProfileRecord(
        id: id,
        name: _nameCtrl.text.trim(),
        host: _hostCtrl.text.trim(),
        port: int.parse(_portCtrl.text.trim()),
        username: _userCtrl.text.trim(),
        jumpHostId: _jumpHostId,
        credentialSlotId: _credentialSlotId,
        hcSession: session.isEmpty ? null : session,
        herdrCoreBin: bin.isEmpty ? null : bin,
        remoteOs: _remoteOs,
        enabled: _enabled,
        lastCoreId: widget.existing?.lastCoreId,
        createdMs: widget.existing?.createdMs ?? nowMs,
        updatedMs: nowMs,
      ),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final validJumpId =
        widget.jumpHosts.any((j) => j.id == _jumpHostId) ? _jumpHostId : null;
    final validCredId =
        widget.credentials.any((c) => c.slotId == _credentialSlotId)
            ? _credentialSlotId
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
        InstrumentSectionHeader(
          context.l10n.profileSectionAuth,
          padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
        ),
        _credentialPicker(
          tokens: tokens,
          l10n: context.l10n,
          key: const ValueKey<String>('profile-credential-picker'),
          value: validCredId,
          credentials: widget.credentials,
          onChanged: (String? v) => setState(() => _credentialSlotId = v),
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
  String? _credentialSlotId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _hostCtrl = TextEditingController(text: e?.host ?? '');
    _portCtrl = TextEditingController(text: '${e?.port ?? 22}');
    _userCtrl = TextEditingController(text: e?.username ?? '');
    _credentialSlotId = e?.credentialSlotId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _userCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_formKey.currentState?.validate() != true) return;
    setState(() => _saving = true);
    final nowMs = BigInt.from(DateTime.now().millisecondsSinceEpoch);
    await widget.controller.client.upsertJumpHost(
      record: FfiJumpHostRecord(
        id: widget.existing?.id ?? 'jh-$nowMs',
        name: _nameCtrl.text.trim(),
        host: _hostCtrl.text.trim(),
        port: int.parse(_portCtrl.text.trim()),
        username: _userCtrl.text.trim(),
        credentialSlotId: _credentialSlotId,
        createdMs: widget.existing?.createdMs ?? nowMs,
        updatedMs: nowMs,
      ),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final validCred =
        widget.credentials.any((c) => c.slotId == _credentialSlotId)
            ? _credentialSlotId
            : null;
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
        _credentialPicker(
          tokens: tokens,
          l10n: context.l10n,
          value: validCred,
          credentials: widget.credentials,
          onChanged: (String? v) => setState(() => _credentialSlotId = v),
        ),
      ],
    );
  }
}
