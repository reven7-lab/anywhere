import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import '../settings/instrument_chrome.dart';
import 'credentials_manager_section.dart';
import 'ssh_import_discover_section.dart';

enum _MachinesTab { machines, jumpHosts, credentials, discover }

/// Full Machines Manager: Demo mode toggle, 0/1-hop SSH Profiles, Jump Hosts,
/// SSH Credentials & OpenSSH CA Certs, `~/.ssh/config` importer, 3-source discovery,
/// and macOS FDA / Linux linger host readiness diagnostics.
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
    widget.controller.addListener(_onControllerUpdated);
    _reloadAll();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerUpdated);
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

  Future<void> _toggleDemoMode(bool next) async {
    setState(() {
      _error = null;
      _feedback = null;
    });
    try {
      if (next) {
        await widget.controller.enableDemoMode();
      } else {
        await widget.controller.disableDemoMode();
      }
      await _checkReadinessForConnectedMachines(force: true);
    } catch (err) {
      if (mounted) setState(() => _error = '$err');
    }
  }

  Future<void> _openProfileEditor({FfiSshProfileRecord? existing}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => _SshProfileEditorDialog(
        controller: widget.controller,
        jumpHosts: _jumpHosts,
        credentials: _credentials,
        existing: existing,
      ),
    );
    if (saved == true && mounted) {
      setState(() => _feedback = 'Saved SSH Profile.');
      await _reloadAll();
    }
  }

  Future<void> _openJumpHostEditor({FfiJumpHostRecord? existing}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => _JumpHostEditorDialog(
        controller: widget.controller,
        credentials: _credentials,
        existing: existing,
      ),
    );
    if (saved == true && mounted) {
      setState(() => _feedback = 'Saved Jump Host.');
      await _reloadAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final gutter = instrumentGutter(context);

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (BuildContext context, _) {
        final snapshot = widget.controller.snapshot;
        final demoEnabled = snapshot?.demoMode ?? false;

        return Scaffold(
          backgroundColor: tokens.bgCanvas,
          appBar: AppBar(
            backgroundColor: tokens.bgSurface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            title: Text(
              'Machines & SSH',
              style: AnywhereTypography.cardPrimary(
                tokens,
              ).copyWith(fontSize: 17),
            ),
            actions: <Widget>[
              InstrumentIconButton(
                icon: LucideIcons.refreshCw,
                tooltip: 'Refresh machines and readiness',
                onPressed: _reloadAll,
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Divider(height: 1, color: tokens.borderHairline),
            ),
          ),
          body: SafeArea(
            top: false,
            child: Column(
              children: <Widget>[
                // Prominent Try the Demo toggle banner
                Padding(
                  padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 8),
                  child: InstrumentCard(
                    color: demoEnabled
                        ? tokens.signalDone.withValues(alpha: 0.12)
                        : tokens.bgSurface,
                    borderColor: demoEnabled
                        ? tokens.signalDone.withValues(alpha: 0.4)
                        : tokens.borderHairline,
                    child: SwitchListTile(
                      key: const ValueKey<String>('demo-mode-toggle'),
                      value: demoEnabled,
                      onChanged: _toggleDemoMode,
                      secondary: ExcludeSemantics(
                        child: Icon(
                          LucideIcons.sparkles,
                          size: 18,
                          color: demoEnabled
                              ? tokens.signalDone
                              : tokens.fgSecondary,
                        ),
                      ),
                      title: Text(
                        'Try the Demo',
                        style: AnywhereTypography.cardPrimary(tokens),
                      ),
                      subtitle: Text(
                        demoEnabled
                            ? 'Interactive offline demo Machine active'
                            : 'Explore Inbox, Spaces, Sub-agents, and Diff offline',
                        style: AnywhereTypography.microMeta(tokens),
                      ),
                    ),
                  ),
                ),
                // Top 4-tab switcher
                Padding(
                  padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 8),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        _tabButton(
                          key: const ValueKey<String>('machines-tab-list'),
                          tab: _MachinesTab.machines,
                          icon: LucideIcons.server,
                          label: 'Machines',
                          tokens: tokens,
                        ),
                        const SizedBox(width: 6),
                        _tabButton(
                          key: const ValueKey<String>('machines-tab-jumps'),
                          tab: _MachinesTab.jumpHosts,
                          icon: LucideIcons.network,
                          label: 'Jump Hosts',
                          tokens: tokens,
                        ),
                        const SizedBox(width: 6),
                        _tabButton(
                          key: const ValueKey<String>('machines-tab-creds'),
                          tab: _MachinesTab.credentials,
                          icon: LucideIcons.keyRound,
                          label: 'Credentials',
                          tokens: tokens,
                        ),
                        const SizedBox(width: 6),
                        _tabButton(
                          key: const ValueKey<String>('machines-tab-discover'),
                          tab: _MachinesTab.discover,
                          icon: LucideIcons.download,
                          label: 'Import & Discover',
                          tokens: tokens,
                        ),
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, color: tokens.borderHairline),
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

  Widget _tabButton({
    required Key key,
    required _MachinesTab tab,
    required IconData icon,
    required String label,
    required AnywhereTokens tokens,
  }) {
    final active = _tab == tab;
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        key: key,
        color: active ? tokens.signalDone : tokens.bgSurfaceRaised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: active ? tokens.signalDone : tokens.borderHairline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _tab = tab),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  ExcludeSemantics(
                    child: Icon(
                      icon,
                      size: 15,
                      color: active ? tokens.bgCanvas : tokens.fgSecondary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: AnywhereTypography.cardPrimary(tokens).copyWith(
                      fontSize: 13,
                      color: active ? tokens.bgCanvas : tokens.fgPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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
      padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 32),
      children: <Widget>[
        Row(
          children: <Widget>[
            FilledButton.icon(
              key: const ValueKey<String>('add-profile-btn'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: tokens.signalDone,
                foregroundColor: tokens.bgCanvas,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => _openProfileEditor(),
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text('Add SSH Profile'),
            ),
          ],
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 10),
          InstrumentCallout(
            icon: LucideIcons.triangleAlert,
            title: 'Machine error',
            body: _error,
            accentColor: tokens.signalDanger,
          ),
        ],
        if (_feedback != null) ...<Widget>[
          const SizedBox(height: 10),
          InstrumentCallout(
            icon: LucideIcons.check,
            title: _feedback!,
            accentColor: tokens.signalPositive,
          ),
        ],
        InstrumentSectionKicker(
          'Configured & Active Machines',
          trailing: Text(
            '${allIds.length}',
            style: AnywhereTypography.microMeta(tokens),
          ),
        ),
        if (allIds.isEmpty)
          InstrumentCard(
            padding: const EdgeInsets.all(14),
            child: Text(
              'No Machines configured yet. Add an SSH Profile, import ~/.ssh/config, or toggle Try the Demo above.',
              style: AnywhereTypography.cardSecondary(tokens),
            ),
          )
        else
          ...allIds.map((id) {
            final profile = profileById[id];
            final status = runtimeById[id];
            final issues =
                _readinessByMachine[id] ?? const <FfiHostReadinessIssue>[];
            final state =
                status?.state ?? FfiMachineConnectionState.disconnected;
            final pill = _connectionPill(state, tokens);
            final jump = profile?.jumpHostId != null
                ? _jumpHosts
                    .where((j) => j.id == profile!.jumpHostId)
                    .firstOrNull
                : null;
            final isRebuilt =
                status?.hintKind == FfiDisconnectHintKind.rebuiltConnect;

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InstrumentCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        ExcludeSemantics(
                          child: Icon(
                            LucideIcons.server,
                            size: 16,
                            color: pill.color,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            profile?.name ?? id,
                            style: AnywhereTypography.cardPrimary(tokens),
                          ),
                        ),
                        InstrumentBadge(
                          label: pill.label,
                          foreground: pill.color,
                          background: pill.color.withValues(alpha: 0.14),
                        ),
                      ],
                    ),
                    if (profile != null) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        '${profile.username}@${profile.host}:${profile.port}${jump != null ? ' · via ${jump.name} (1-hop)' : ' · Direct (0-hop)'}',
                        style: AnywhereTypography.terminalMono(
                          color: tokens.fgSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    if (isRebuilt ||
                        (status?.hintLabel != null &&
                            status!.hintLabel!.isNotEmpty)) ...<Widget>[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: ValueKey<String>('machine-rebuilt-connect-$id'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          foregroundColor: tokens.signalNeedsYou,
                          side: BorderSide(
                            color:
                                tokens.signalNeedsYou.withValues(alpha: 0.5),
                          ),
                        ),
                        onPressed: () =>
                            widget.controller.connectMachineWithVault(id),
                        icon: const Icon(LucideIcons.refreshCw, size: 15),
                        label: Text(status?.hintLabel ?? 'rebuilt · Connect'),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        if (state == FfiMachineConnectionState.connected)
                          OutlinedButton.icon(
                            key: ValueKey<String>('machine-disconnect-$id'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              foregroundColor: tokens.fgPrimary,
                              side: BorderSide(color: tokens.borderHairline),
                            ),
                            onPressed: () => widget.controller.client
                                .disconnectMachine(machineId: id),
                            icon: const Icon(LucideIcons.power, size: 15),
                            label: const Text('Disconnect'),
                          )
                        else
                          FilledButton.icon(
                            key: ValueKey<String>('machine-connect-$id'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              backgroundColor: tokens.signalDone,
                              foregroundColor: tokens.bgCanvas,
                            ),
                            onPressed: () =>
                                widget.controller.connectMachineWithVault(id),
                            icon: const Icon(LucideIcons.play, size: 15),
                            label: const Text('Connect'),
                          ),
                        if (profile != null) ...<Widget>[
                          OutlinedButton.icon(
                            key: ValueKey<String>('machine-edit-$id'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              foregroundColor: tokens.fgPrimary,
                              side: BorderSide(color: tokens.borderHairline),
                            ),
                            onPressed: () =>
                                _openProfileEditor(existing: profile),
                            icon: const Icon(LucideIcons.pencil, size: 15),
                            label: const Text('Edit'),
                          ),
                          InstrumentIconButton(
                            key: ValueKey<String>('machine-delete-$id'),
                            icon: LucideIcons.trash2,
                            tooltip: 'Delete SSH Profile',
                            color: tokens.signalDanger,
                            onPressed: () async {
                              await widget.controller.client
                                  .deleteSshProfile(id: profile.id);
                              await _reloadAll();
                            },
                          ),
                        ],
                      ],
                    ),
                    // Host readiness diagnostic cards (macOS FDA & Linux loginctl linger)
                    for (final issue in issues) ...<Widget>[
                      const SizedBox(height: 10),
                      _buildReadinessCard(issue, tokens),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildReadinessCard(
    FfiHostReadinessIssue issue,
    AnywhereTokens tokens,
  ) {
    final isFda = issue.kind == FfiHostReadinessKind.macOsFullDiskAccess;
    final title = isFda
        ? 'macOS Full Disk Access Required'
        : 'Linux loginctl Linger Disabled';
    final fixCommand = isFda
        ? (issue.command ??
            issue.settingsUrl ??
            'open "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"')
        : (issue.command ??
            'sudo loginctl enable-linger ${issue.user ?? r'$USER'}');
    final body = isFda
        ? 'Grant Full Disk Access to ${issue.binaryPath ?? 'herdr-core'} so agents can access protected folders.\n$fixCommand'
        : 'Enable linger for ${issue.user ?? 'this user'} so Core stays alive after SSH disconnects.\n$fixCommand';

    return InstrumentCallout(
      icon: isFda ? LucideIcons.shieldAlert : LucideIcons.triangleAlert,
      title: title,
      body: body,
      accentColor: tokens.signalNeedsYou,
      trailing: InstrumentIconButton(
        key: ValueKey<String>('readiness-copy-${issue.kind.name}'),
        icon: LucideIcons.copy,
        tooltip: 'Copy fix command',
        color: tokens.signalNeedsYou,
        onPressed: () async {
          await widget.controller.platform.mediaAndClipboard
              .writeClipboardText(fixCommand);
          if (mounted) {
            setState(() => _feedback = 'Copied readiness command to clipboard.');
          }
        },
      ),
    );
  }

  Widget _buildJumpHostsTab(AnywhereTokens tokens, double gutter) {
    return ListView(
      padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 32),
      children: <Widget>[
        Row(
          children: <Widget>[
            FilledButton.icon(
              key: const ValueKey<String>('add-jump-host-btn'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: tokens.signalDone,
                foregroundColor: tokens.bgCanvas,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => _openJumpHostEditor(),
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text('Add Jump Host'),
            ),
          ],
        ),
        InstrumentSectionKicker(
          'Reusable Jump Hosts (Max 1 Hop)',
          trailing: Text(
            '${_jumpHosts.length}',
            style: AnywhereTypography.microMeta(tokens),
          ),
        ),
        if (_jumpHosts.isEmpty)
          InstrumentCard(
            padding: const EdgeInsets.all(14),
            child: Text(
              'No Jump Hosts configured. Add a reusable Jump Host to attach to 1-hop SSH Profiles.',
              style: AnywhereTypography.cardSecondary(tokens),
            ),
          )
        else
          ..._jumpHosts.map(
            (jh) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InstrumentCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: <Widget>[
                    ExcludeSemantics(
                      child: Icon(
                        LucideIcons.network,
                        size: 16,
                        color: tokens.signalDone,
                      ),
                    ),
                    const SizedBox(width: 10),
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
                            style: AnywhereTypography.terminalMono(
                              color: tokens.fgSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    InstrumentIconButton(
                      icon: LucideIcons.pencil,
                      tooltip: 'Edit Jump Host',
                      onPressed: () => _openJumpHostEditor(existing: jh),
                    ),
                    InstrumentIconButton(
                      icon: LucideIcons.trash2,
                      tooltip: 'Delete Jump Host',
                      color: tokens.signalDanger,
                      onPressed: () async {
                        await widget.controller.client
                            .deleteJumpHost(id: jh.id);
                        await _reloadAll();
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  ({String label, Color color}) _connectionPill(
    FfiMachineConnectionState state,
    AnywhereTokens tokens,
  ) {
    return switch (state) {
      FfiMachineConnectionState.connected => (
          label: 'Connected',
          color: tokens.signalPositive,
        ),
      FfiMachineConnectionState.degraded => (
          label: 'Degraded',
          color: tokens.signalNeedsYou,
        ),
      FfiMachineConnectionState.authPaused => (
          label: 'AuthPaused',
          color: tokens.signalNeedsYou,
        ),
      FfiMachineConnectionState.suspended => (
          label: 'Suspended',
          color: tokens.fgMuted,
        ),
      FfiMachineConnectionState.connectingJump => (
          label: 'Connecting Jump',
          color: tokens.signalDone,
        ),
      FfiMachineConnectionState.connectingTarget => (
          label: 'Connecting Target',
          color: tokens.signalDone,
        ),
      FfiMachineConnectionState.verifyingHostKey => (
          label: 'Verifying Host Key',
          color: tokens.signalNeedsYou,
        ),
      FfiMachineConnectionState.authenticating => (
          label: 'Authenticating',
          color: tokens.signalDone,
        ),
      FfiMachineConnectionState.handshaking => (
          label: 'Handshaking',
          color: tokens.signalDone,
        ),
      FfiMachineConnectionState.disconnected => (
          label: 'Disconnected',
          color: tokens.fgMuted,
        ),
    };
  }
}

class _SshProfileEditorDialog extends StatefulWidget {
  const _SshProfileEditorDialog({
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
  State<_SshProfileEditorDialog> createState() =>
      _SshProfileEditorDialogState();
}

class _SshProfileEditorDialogState extends State<_SshProfileEditorDialog> {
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

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final validJumpId = widget.jumpHosts.any((j) => j.id == _jumpHostId)
        ? _jumpHostId
        : null;
    final validCredId =
        widget.credentials.any((c) => c.slotId == _credentialSlotId)
            ? _credentialSlotId
            : null;

    return AlertDialog(
      backgroundColor: tokens.bgSurface,
      title: Text(
        widget.existing == null ? 'New SSH Profile' : 'Edit SSH Profile',
        style: AnywhereTypography.cardPrimary(tokens),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextFormField(
                key: const ValueKey<String>('profile-name-field'),
                controller: _nameCtrl,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Machine Name',
                  hintText: 'e.g. gpu-box',
                ),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'Name required' : null,
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      key: const ValueKey<String>('profile-host-field'),
                      controller: _hostCtrl,
                      decoration: instrumentInputDecoration(
                        tokens,
                        labelText: 'Host / IP',
                      ),
                      validator: (String? v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 1,
                    child: TextFormField(
                      controller: _portCtrl,
                      keyboardType: TextInputType.number,
                      decoration: instrumentInputDecoration(
                        tokens,
                        labelText: 'Port',
                      ),
                      validator: (String? v) {
                        final p = int.tryParse(v?.trim() ?? '');
                        if (p == null || p < 1 || p > 65535) return '1-65535';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('profile-user-field'),
                controller: _userCtrl,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Username',
                  hintText: 'e.g. ubuntu',
                ),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'Username required' : null,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                key: const ValueKey<String>('profile-jump-picker'),
                initialValue: validJumpId,
                dropdownColor: tokens.bgSurfaceRaised,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Jump Host (0-hop direct or 1-hop max)',
                ),
                items: <DropdownMenuItem<String?>>[
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(
                      'Direct (0-hop)',
                      style: AnywhereTypography.cardPrimary(
                        tokens,
                      ).copyWith(fontSize: 13.5),
                    ),
                  ),
                  for (final jh in widget.jumpHosts)
                    DropdownMenuItem<String?>(
                      value: jh.id,
                      child: Text(
                        '${jh.name} (${jh.host})',
                        style: AnywhereTypography.cardPrimary(
                          tokens,
                        ).copyWith(fontSize: 13.5),
                      ),
                    ),
                ],
                onChanged: (String? v) => setState(() => _jumpHostId = v),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                initialValue: validCredId,
                dropdownColor: tokens.bgSurfaceRaised,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'SSH Credential',
                ),
                items: <DropdownMenuItem<String?>>[
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(
                      'Interactive (Password / MFA)',
                      style: AnywhereTypography.cardPrimary(
                        tokens,
                      ).copyWith(fontSize: 13.5),
                    ),
                  ),
                  for (final cred in widget.credentials)
                    DropdownMenuItem<String?>(
                      value: cred.slotId,
                      child: Text(
                        cred.label,
                        style: AnywhereTypography.cardPrimary(
                          tokens,
                        ).copyWith(fontSize: 13.5),
                      ),
                    ),
                ],
                onChanged: (String? v) => setState(() => _credentialSlotId = v),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _hcSessionCtrl,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'HC_SESSION override (optional)',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _herdrBinCtrl,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'herdr-core binary override (optional)',
                ),
              ),
              const SizedBox(height: 10),
              SegmentedButton<FfiRemoteOs>(
                showSelectedIcon: false,
                segments: const <ButtonSegment<FfiRemoteOs>>[
                  ButtonSegment<FfiRemoteOs>(
                    value: FfiRemoteOs.unix,
                    label: Text('Unix / macOS'),
                  ),
                  ButtonSegment<FfiRemoteOs>(
                    value: FfiRemoteOs.windows,
                    label: Text('Windows'),
                  ),
                ],
                selected: <FfiRemoteOs>{_remoteOs},
                onSelectionChanged: (Set<FfiRemoteOs> next) =>
                    setState(() => _remoteOs = next.first),
              ),
              SwitchListTile(
                value: _enabled,
                onChanged: (bool v) => setState(() => _enabled = v),
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Enabled',
                  style: AnywhereTypography.cardPrimary(
                    tokens,
                  ).copyWith(fontSize: 13.5),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('profile-save-btn'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: tokens.signalDone,
            foregroundColor: tokens.bgCanvas,
          ),
          onPressed: _saving
              ? null
              : () async {
                  if (_formKey.currentState?.validate() != true) return;
                  setState(() => _saving = true);
                  final nowMs = BigInt.from(
                    DateTime.now().millisecondsSinceEpoch,
                  );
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
                  if (context.mounted) Navigator.of(context).pop(true);
                },
          child: const Text('Save Profile'),
        ),
      ],
    );
  }
}

class _JumpHostEditorDialog extends StatefulWidget {
  const _JumpHostEditorDialog({
    required this.controller,
    required this.credentials,
    this.existing,
  });

  final AnywhereController controller;
  final List<FfiSshCredentialMetaRecord> credentials;
  final FfiJumpHostRecord? existing;

  @override
  State<_JumpHostEditorDialog> createState() => _JumpHostEditorDialogState();
}

class _JumpHostEditorDialogState extends State<_JumpHostEditorDialog> {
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

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final validCred =
        widget.credentials.any((c) => c.slotId == _credentialSlotId)
            ? _credentialSlotId
            : null;
    return AlertDialog(
      backgroundColor: tokens.bgSurface,
      title: Text(
        widget.existing == null ? 'New Jump Host' : 'Edit Jump Host',
        style: AnywhereTypography.cardPrimary(tokens),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextFormField(
                key: const ValueKey<String>('jump-name-field'),
                controller: _nameCtrl,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Jump Host Name',
                  hintText: 'e.g. corp-jump',
                ),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'Name required' : null,
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      key: const ValueKey<String>('jump-host-field'),
                      controller: _hostCtrl,
                      decoration: instrumentInputDecoration(
                        tokens,
                        labelText: 'Host / IP',
                      ),
                      validator: (String? v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 1,
                    child: TextFormField(
                      controller: _portCtrl,
                      keyboardType: TextInputType.number,
                      decoration: instrumentInputDecoration(
                        tokens,
                        labelText: 'Port',
                      ),
                      validator: (String? v) {
                        final p = int.tryParse(v?.trim() ?? '');
                        if (p == null || p < 1 || p > 65535) return '1-65535';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('jump-user-field'),
                controller: _userCtrl,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Username',
                ),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'Username required' : null,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                initialValue: validCred,
                dropdownColor: tokens.bgSurfaceRaised,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'SSH Credential',
                ),
                items: <DropdownMenuItem<String?>>[
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(
                      'Interactive (Password / MFA)',
                      style: AnywhereTypography.cardPrimary(
                        tokens,
                      ).copyWith(fontSize: 13.5),
                    ),
                  ),
                  for (final c in widget.credentials)
                    DropdownMenuItem<String?>(
                      value: c.slotId,
                      child: Text(
                        c.label,
                        style: AnywhereTypography.cardPrimary(
                          tokens,
                        ).copyWith(fontSize: 13.5),
                      ),
                    ),
                ],
                onChanged: (String? v) => setState(() => _credentialSlotId = v),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('jump-save-btn'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: tokens.signalDone,
            foregroundColor: tokens.bgCanvas,
          ),
          onPressed: _saving
              ? null
              : () async {
                  if (_formKey.currentState?.validate() != true) return;
                  setState(() => _saving = true);
                  final nowMs = BigInt.from(
                    DateTime.now().millisecondsSinceEpoch,
                  );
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
                  if (context.mounted) Navigator.of(context).pop(true);
                },
          child: const Text('Save Jump Host'),
        ),
      ],
    );
  }
}
