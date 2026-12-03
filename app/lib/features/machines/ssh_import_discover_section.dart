import 'dart:convert';

import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';

/// Single-hop `~/.ssh/config` importer and 3-source cascade machine discovery panel.
class SshImportDiscoverSection extends StatefulWidget {
  const SshImportDiscoverSection({
    super.key,
    required this.controller,
    required this.onImported,
  });

  final AnywhereController controller;
  final Future<void> Function() onImported;

  @override
  State<SshImportDiscoverSection> createState() =>
      _SshImportDiscoverSectionState();
}

class _SshImportDiscoverSectionState extends State<SshImportDiscoverSection> {
  final TextEditingController _configCtrl = TextEditingController();
  FfiSshConfigImportResult? _parseResult;
  List<FfiDiscoveredMachine> _discovered = const <FfiDiscoveredMachine>[];
  String? _selectedDiscoveryMachineId;
  bool _parsing = false;
  bool _importing = false;
  bool _discovering = false;
  String? _feedback;
  String? _error;

  @override
  void dispose() {
    _configCtrl.dispose();
    super.dispose();
  }

  String? _effectiveDiscoveryMachineId() {
    final machines =
        widget.controller.snapshot?.machines ?? const <FfiMachineStatus>[];
    if (_selectedDiscoveryMachineId != null &&
        machines.any((m) => m.machineId == _selectedDiscoveryMachineId)) {
      return _selectedDiscoveryMachineId;
    }
    final connected = machines
        .where((m) => m.state == FfiMachineConnectionState.connected)
        .firstOrNull;
    return connected?.machineId ?? machines.firstOrNull?.machineId;
  }

  Future<void> _pickSshConfigFile() async {
    final doc =
        await widget.controller.platform.mediaAndClipboard.pickDocument();
    if (doc == null) return;
    _configCtrl.text = utf8.decode(doc.bytes, allowMalformed: true);
    await _parseConfig();
  }

  Future<void> _parseConfig() async {
    final text = _configCtrl.text.trim();
    if (text.isEmpty) {
      setState(() => _error = context.l10n.importerNeedConfig);
      return;
    }
    setState(() {
      _parsing = true;
      _error = null;
      _feedback = null;
    });
    try {
      final result =
          await widget.controller.client.parseSshConfigText(text: text);
      if (!mounted) return;
      setState(() {
        _parseResult = result;
        _parsing = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _parsing = false;
      });
    }
  }

  Future<void> _importParsed() async {
    final res = _parseResult;
    if (res == null || _importing) return;
    setState(() {
      _importing = true;
      _error = null;
    });
    try {
      final now = BigInt.from(DateTime.now().millisecondsSinceEpoch);
      for (final jh in res.jumpHosts) {
        await widget.controller.client.upsertJumpHost(
          record: FfiJumpHostRecord(
            id: jh.id,
            name: jh.id,
            host: jh.host,
            port: jh.port,
            username: jh.user ?? 'root',
            createdMs: now,
            updatedMs: now,
          ),
        );
      }
      for (final prof in res.profiles) {
        await widget.controller.client.upsertSshProfile(
          record: FfiSshProfileRecord(
            id: 'ssh-${prof.alias}',
            name: prof.alias,
            host: prof.host,
            port: prof.port,
            username: prof.user ?? 'root',
            jumpHostId: prof.jumpHostId,
            remoteOs: FfiRemoteOs.unix,
            enabled: true,
            createdMs: now,
            updatedMs: now,
          ),
        );
      }
      await widget.onImported();
      if (!mounted) return;
      setState(() {
        _importing = false;
        _feedback = context.l10n.importerImported(
          res.jumpHosts.length,
          res.profiles.length,
        );
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _error = '$err';
      });
    }
  }

  Future<void> _runDiscovery() async {
    final machineId = _effectiveDiscoveryMachineId();
    if (machineId == null) {
      setState(
        () => _error = context.l10n.importerNeedMachine,
      );
      return;
    }
    setState(() {
      _discovering = true;
      _error = null;
      _feedback = null;
    });
    try {
      final found = await widget.controller.client.discoverMachines(
        machineId: machineId,
      );
      if (!mounted) return;
      setState(() {
        _discovered = found;
        _discovering = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _discovering = false;
      });
    }
  }

  Future<void> _addDiscoveredMachine(FfiDiscoveredMachine m) async {
    final now = BigInt.from(DateTime.now().millisecondsSinceEpoch);
    await widget.controller.client.upsertSshProfile(
      record: FfiSshProfileRecord(
        id: 'disc-${m.name}',
        name: m.name,
        host: m.host,
        port: m.port,
        username: m.username ?? 'root',
        remoteOs: FfiRemoteOs.unix,
        enabled: true,
        lastCoreId: m.coreId,
        createdMs: now,
        updatedMs: now,
      ),
    );
    await widget.onImported();
    if (mounted) {
      setState(() => _feedback = context.l10n.importerAdded(m.name));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final gutter = instrumentGutter(context);
    final machines =
        widget.controller.snapshot?.machines ?? const <FfiMachineStatus>[];
    final selectedMachineId = _effectiveDiscoveryMachineId();
    final res = _parseResult;

    return ListView(
      padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 32),
      children: <Widget>[
        if (_error != null) ...<Widget>[
          InstrumentCallout(
            icon: LucideIcons300.triangleAlert,
            title: context.l10n.importerFailed,
            body: _error,
            accentColor: tokens.signalDanger,
          ),
          const SizedBox(height: 10),
        ],
        if (_feedback != null) ...<Widget>[
          InstrumentCallout(
            icon: LucideIcons300.check,
            title: _feedback!,
            accentColor: tokens.signalPositive,
          ),
          const SizedBox(height: 10),
        ],

        // 1. ~/.ssh/config Single-Hop Importer
        InstrumentSectionHeader(
          context.l10n.importerSection,
          padding: const EdgeInsets.fromLTRB(0, 4, 0, 8),
        ),
        HerdrGroupCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                context.l10n.importerDescription,
                style: AnywhereTypography.caption(tokens),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey<String>('ssh-config-paste-field'),
                controller: _configCtrl,
                maxLines: 5,
                style: AnywhereTypography.terminalMono(
                  color: tokens.fgPrimary,
                  fontSize: 12,
                ),
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: context.l10n.importerPasteConfig,
                  hintText: 'Host dev\n  HostName 10.0.0.5\n  User ubuntu',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  OutlinedButton.icon(
                    key: const ValueKey<String>('ssh-config-pick-btn'),
                    style: instrumentSecondaryButtonStyle(context),
                    onPressed: _pickSshConfigFile,
                    icon: const Icon(LucideIcons300.folderOpen, size: 15),
                    label: Text(context.l10n.importerPickFile),
                  ),
                  FilledButton.icon(
                    key: const ValueKey<String>('ssh-config-parse-btn'),
                    style: instrumentPrimaryButtonStyle(context),
                    onPressed: _parsing ? null : _parseConfig,
                    icon: const Icon(LucideIcons300.search, size: 15),
                    label: Text(
                      _parsing
                          ? context.l10n.importerParsing
                          : context.l10n.importerParse,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (res != null) ...<Widget>[
          const SizedBox(height: 10),
          HerdrGroupCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  context.l10n.importerImportable(
                    res.profiles.length,
                    res.jumpHosts.length,
                  ),
                  style: AnywhereTypography.cardPrimary(tokens),
                ),
                const SizedBox(height: 8),
                for (final jh in res.jumpHosts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: <Widget>[
                        InstrumentBadge(
                          label: context.l10n.importerJumpHostBadge,
                          foreground: tokens.fgSecondary,
                          background: tokens.bgSurfaceHover,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${jh.id} (${jh.user ?? 'root'}@${jh.host}:${jh.port})',
                            style: AnywhereTypography.terminalMono(
                              color: tokens.fgPrimary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                for (final p in res.profiles)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: <Widget>[
                        InstrumentBadge(
                          label: p.jumpHostId != null
                              ? context.l10n.importerOneHop
                              : context.l10n.importerDirect,
                          foreground: tokens.fgSecondary,
                          background: tokens.bgSurfaceHover,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                p.alias,
                                style: AnywhereTypography.cardPrimary(
                                  tokens,
                                ).copyWith(fontSize: 13),
                              ),
                              Text(
                                '${p.user ?? 'root'}@${p.host}:${p.port}${p.jumpHostId != null ? ' ${context.l10n.machinesVia(p.jumpHostId!)}' : ''}',
                                style: AnywhereTypography.terminalMono(
                                  color: tokens.fgMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                if (res.skipped.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  InstrumentCallout(
                    icon: LucideIcons300.triangleAlert,
                    title: context.l10n.importerSkipped(res.skipped.length),
                    body: res.skipped
                        .map((s) => '${s.alias} [${s.stage}]: ${s.reason}')
                        .join('\n'),
                    accentColor: tokens.signalNeedsYou,
                  ),
                ],
                const SizedBox(height: 10),
                FilledButton.icon(
                  key: const ValueKey<String>('ssh-config-import-all-btn'),
                  style: instrumentPrimaryButtonStyle(
                    context,
                    accent: tokens.signalPositive,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed:
                      (_importing ||
                              (res.profiles.isEmpty && res.jumpHosts.isEmpty))
                          ? null
                          : _importParsed,
                  icon: const Icon(LucideIcons300.download, size: 16),
                  label: Text(
                    _importing
                        ? context.l10n.importerImporting
                        : context.l10n.importerImportAll(
                            res.profiles.length,
                            res.jumpHosts.length,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],

        // 2. 3-Source Cascade Discovery
        InstrumentSectionHeader(context.l10n.importerDiscoverySection),
        HerdrGroupCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                context.l10n.importerDiscoveryDescription,
                style: AnywhereTypography.caption(tokens),
              ),
              const SizedBox(height: 10),
              if (machines.isNotEmpty)
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  icon: Icon(
                    LucideIcons300.chevronDown,
                    size: 18,
                    color: tokens.fgMuted,
                  ),
                  initialValue: selectedMachineId,
                  decoration: instrumentInputDecoration(
                    tokens,
                    labelText: context.l10n.importerSeedMachine,
                  ),
                  dropdownColor: tokens.bgSurfaceRaised,
                  items: machines
                      .map(
                        (m) => DropdownMenuItem<String>(
                          value: m.machineId,
                          child: Text(
                            '${m.machineId} (${m.state.name})',
                            style: AnywhereTypography.cardPrimary(
                              tokens,
                            ).copyWith(fontSize: 13.5),
                          ),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (String? v) =>
                      setState(() => _selectedDiscoveryMachineId = v),
                ),
              const SizedBox(height: 10),
              FilledButton.icon(
                key: const ValueKey<String>('cascade-discover-btn'),
                style: instrumentPrimaryButtonStyle(
                  context,
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: _discovering ? null : _runDiscovery,
                icon: const Icon(LucideIcons300.network, size: 16),
                label: Text(
                  _discovering
                      ? context.l10n.importerDiscovering
                      : context.l10n.importerDiscover,
                ),
              ),
            ],
          ),
        ),
        if (_discovered.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          ..._discovered.map(
            (m) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: HerdrGroupCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        InstrumentStatusDot(
                          color: m.online == true
                              ? tokens.signalPositive
                              : tokens.fgMuted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            m.name,
                            style: AnywhereTypography.cardPrimary(tokens),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${m.username ?? 'user'}@${m.host}:${m.port}',
                      style: AnywhereTypography.terminalMono(
                        color: tokens.fgSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: m.sources.map((src) {
                        final label = switch (src) {
                          FfiDiscoverySource.hcMachine => 'hc machine',
                          FfiDiscoverySource.sshConfig => 'ssh config',
                          FfiDiscoverySource.tailscale => 'tailscale',
                        };
                        return InstrumentBadge(
                          label: label,
                          foreground: tokens.fgSecondary,
                          background: tokens.bgSurfaceHover,
                        );
                      }).toList(growable: false),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      key: ValueKey<String>('discover-add-${m.name}'),
                      style: instrumentSecondaryButtonStyle(context),
                      onPressed: () => _addDiscoveredMachine(m),
                      icon: const Icon(LucideIcons300.plus, size: 15),
                      label: Text(context.l10n.importerAddAsProfile),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
