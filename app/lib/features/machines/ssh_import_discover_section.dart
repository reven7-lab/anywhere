import 'dart:convert';

import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import '../settings/instrument_chrome.dart';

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
      setState(() => _error = 'Paste or pick an ~/.ssh/config file first.');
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
        _feedback =
            'Imported ${res.jumpHosts.length} Jump Host(s) and ${res.profiles.length} SSH Profile(s).';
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
        () => _error = 'Connect at least one Machine to run 3-source discovery.',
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
      setState(() => _feedback = 'Added "${m.name}" as an SSH Profile.');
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
            title: 'Operation failed',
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
        const InstrumentSectionKicker(
          '~/.ssh/config Single-Hop Importer',
          padding: EdgeInsets.fromLTRB(0, 4, 0, 8),
        ),
        InstrumentCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Imports direct (0-hop) and single Jump Host (1-hop) entries. Multi-hop chains (>1 jump) are listed as skipped.',
                style: AnywhereTypography.microMeta(tokens),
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
                  labelText: 'Paste ~/.ssh/config',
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
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: tokens.fgPrimary,
                      side: BorderSide(color: tokens.borderHairline),
                    ),
                    onPressed: _pickSshConfigFile,
                    icon: const Icon(LucideIcons300.folderOpen, size: 15),
                    label: const Text('Pick File'),
                  ),
                  FilledButton.icon(
                    key: const ValueKey<String>('ssh-config-parse-btn'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      backgroundColor: tokens.signalDone,
                      foregroundColor: tokens.bgCanvas,
                    ),
                    onPressed: _parsing ? null : _parseConfig,
                    icon: const Icon(LucideIcons300.search, size: 15),
                    label: Text(_parsing ? 'Parsing...' : 'Parse Config'),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (res != null) ...<Widget>[
          const SizedBox(height: 10),
          InstrumentCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Importable: ${res.profiles.length} profiles · ${res.jumpHosts.length} Jump Hosts',
                  style: AnywhereTypography.cardPrimary(tokens),
                ),
                const SizedBox(height: 8),
                for (final jh in res.jumpHosts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: <Widget>[
                        InstrumentBadge(
                          label: 'Jump Host',
                          foreground: tokens.signalDone,
                          background: tokens.signalDone.withValues(alpha: 0.12),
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
                          label: p.jumpHostId != null ? '1-hop' : 'Direct',
                          foreground: tokens.signalPositive,
                          background:
                              tokens.signalPositive.withValues(alpha: 0.12),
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
                                '${p.user ?? 'root'}@${p.host}:${p.port}${p.jumpHostId != null ? ' via ${p.jumpHostId}' : ''}',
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
                    title: 'Skipped entries (${res.skipped.length})',
                    body: res.skipped
                        .map((s) => '${s.alias} [${s.stage}]: ${s.reason}')
                        .join('\n'),
                    accentColor: tokens.signalNeedsYou,
                  ),
                ],
                const SizedBox(height: 10),
                FilledButton.icon(
                  key: const ValueKey<String>('ssh-config-import-all-btn'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor: tokens.signalPositive,
                    foregroundColor: tokens.bgCanvas,
                  ),
                  onPressed:
                      (_importing ||
                              (res.profiles.isEmpty && res.jumpHosts.isEmpty))
                          ? null
                          : _importParsed,
                  icon: const Icon(LucideIcons300.download, size: 16),
                  label: Text(
                    _importing
                        ? 'Importing...'
                        : 'Import ${res.profiles.length} Profile(s) & ${res.jumpHosts.length} Jump Host(s)',
                  ),
                ),
              ],
            ),
          ),
        ],

        // 2. 3-Source Cascade Discovery
        const InstrumentSectionKicker('3-Source Cascade Discovery'),
        InstrumentCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Merges hc machine, remote ~/.ssh/config, and tailscale status --json from a connected Machine.',
                style: AnywhereTypography.microMeta(tokens),
              ),
              const SizedBox(height: 10),
              if (machines.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: selectedMachineId,
                  decoration: instrumentInputDecoration(
                    tokens,
                    labelText: 'Discovery Seed Machine',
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
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  backgroundColor: tokens.signalDone,
                  foregroundColor: tokens.bgCanvas,
                ),
                onPressed: _discovering ? null : _runDiscovery,
                icon: const Icon(LucideIcons300.network, size: 16),
                label: Text(
                  _discovering ? 'Discovering...' : 'Discover Machines',
                ),
              ),
            ],
          ),
        ),
        if (_discovered.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          ..._discovered.map(
            (m) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InstrumentCard(
                padding: const EdgeInsets.all(12),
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
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            m.name,
                            style: AnywhereTypography.cardPrimary(tokens),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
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
                          foreground: tokens.signalDone,
                          background: tokens.signalDone.withValues(alpha: 0.12),
                        );
                      }).toList(growable: false),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      key: ValueKey<String>('discover-add-${m.name}'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        foregroundColor: tokens.fgPrimary,
                        side: BorderSide(color: tokens.borderHairline),
                      ),
                      onPressed: () => _addDiscoveredMachine(m),
                      icon: const Icon(LucideIcons300.plus, size: 15),
                      label: const Text('Add as SSH Profile'),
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
