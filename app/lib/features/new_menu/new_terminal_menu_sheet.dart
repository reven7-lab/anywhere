import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import '../../theme/instrument_spinner.dart';
import '../settings/instrument_chrome.dart';

/// Modal launcher for installed Agents, Templates, custom commands, new Spaces,
/// and Git Worktree creation/opening flows.
class NewTerminalMenuSheet extends StatefulWidget {
  const NewTerminalMenuSheet({
    super.key,
    required this.controller,
    this.machineId,
    this.spaceId,
    this.cwd,
    this.onOpenTerminalView,
    this.onOpenNewWorktree,
    this.onOpenExistingWorktree,
  });

  final AnywhereController controller;
  final String? machineId;
  final String? spaceId;
  final String? cwd;
  final VoidCallback? onOpenTerminalView;
  final Future<void> Function()? onOpenNewWorktree;
  final Future<void> Function()? onOpenExistingWorktree;

  @override
  State<NewTerminalMenuSheet> createState() => _NewTerminalMenuSheetState();
}

class _NewTerminalMenuSheetState extends State<NewTerminalMenuSheet> {
  final GlobalKey<FormState> _customFormKey = GlobalKey<FormState>();
  late final TextEditingController _commandController;
  late final TextEditingController _cwdController;

  FfiKnownAgentsBundle? _bundle;
  bool _loading = true;
  bool _refreshing = false;
  bool _launching = false;
  String? _error;

  String? get _effectiveMachineId {
    if (widget.machineId != null && widget.machineId!.isNotEmpty) {
      return widget.machineId;
    }
    final snap = widget.controller.snapshot;
    if (snap == null) return null;
    if (snap.activeSpaceId != null) {
      final active =
          snap.spaces.where((s) => s.id == snap.activeSpaceId).firstOrNull;
      if (active != null) return active.machineId;
    }
    if (snap.spaces.isNotEmpty) return snap.spaces.first.machineId;
    if (snap.machines.isNotEmpty) return snap.machines.first.machineId;
    return null;
  }

  String? get _effectiveSpaceId {
    if (widget.spaceId != null && widget.spaceId!.isNotEmpty) {
      return widget.spaceId;
    }
    return widget.controller.snapshot?.activeSpaceId;
  }

  String get _effectiveCwd {
    if (widget.cwd != null && widget.cwd!.isNotEmpty) {
      return widget.cwd!;
    }
    final snap = widget.controller.snapshot;
    if (snap != null && _effectiveSpaceId != null) {
      final sp =
          snap.spaces.where((s) => s.id == _effectiveSpaceId).firstOrNull;
      if (sp != null) return sp.folder;
    }
    return '~';
  }

  @override
  void initState() {
    super.initState();
    _commandController = TextEditingController();
    _cwdController = TextEditingController(text: _effectiveCwd);
    _loadBundle(forceRefresh: false);
  }

  @override
  void dispose() {
    _commandController.dispose();
    _cwdController.dispose();
    super.dispose();
  }

  Future<void> _loadBundle({required bool forceRefresh}) async {
    final machineId = _effectiveMachineId;
    if (machineId == null) {
      setState(() {
        _loading = false;
        _refreshing = false;
        _error = 'Connect a Machine first to discover Agents and Templates.';
      });
      return;
    }
    setState(() {
      if (forceRefresh) {
        _refreshing = true;
      } else {
        _loading = true;
      }
      _error = null;
    });
    try {
      final result = await widget.controller.client.getKnownAgentsAndTemplates(
        machineId: machineId,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _bundle = result;
        _loading = false;
        _refreshing = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _loading = false;
        _refreshing = false;
      });
    }
  }

  Future<void> _closeIfModal() async {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    }
  }

  Future<void> _launchArgv({
    required List<String> argv,
    String? name,
    String? cwdOverride,
  }) async {
    final machineId = _effectiveMachineId;
    if (machineId == null || _launching) return;
    setState(() {
      _launching = true;
      _error = null;
    });
    try {
      await widget.controller.client.runNewTerminalOrAgent(
        machineId: machineId,
        cwd: (cwdOverride != null && cwdOverride.trim().isNotEmpty)
            ? cwdOverride.trim()
            : _effectiveCwd,
        argv: argv,
        name: name,
        spaceId: _effectiveSpaceId,
      );
      if (!mounted) return;
      setState(() => _launching = false);
      await _closeIfModal();
      widget.onOpenTerminalView?.call();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _launching = false;
        _error = '$err';
      });
    }
  }

  Future<void> _openNewSpaceDialog() async {
    final machineId = _effectiveMachineId;
    if (machineId == null) return;
    final created = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => _NewSpaceDialog(
        controller: widget.controller,
        machineId: machineId,
        initialFolder: _effectiveCwd,
      ),
    );
    if (created == true && mounted) {
      await _closeIfModal();
      widget.onOpenTerminalView?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final gutter = instrumentGutter(context);
    final machineId = _effectiveMachineId;
    final bundle = _bundle;

    final installedAgents =
        bundle?.agents.where((a) => a.installed).toList(growable: false) ??
        const <FfiKnownAgent>[];
    final uninstalledAgents =
        bundle?.agents.where((a) => !a.installed).toList(growable: false) ??
        const <FfiKnownAgent>[];
    final templates = bundle?.templates ?? const <FfiTemplateInfo>[];

    return InstrumentSheetFrame(
      title: 'New Terminal / Agent',
      subtitle: machineId == null ? 'No connected Machine' : '$machineId · $_effectiveCwd',
      leadingIcon: LucideIcons300.plus,
      actions: <Widget>[
        if (bundle != null && (bundle.fromCache || bundle.stale))
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: InstrumentBadge(
              label: bundle.stale ? 'Stale' : 'Cached',
              foreground: bundle.stale
                  ? tokens.signalNeedsYou
                  : tokens.fgMuted,
              background: tokens.bgSurfaceRaised,
            ),
          ),
        InstrumentIconButton(
          key: const ValueKey<String>('new-menu-refresh-btn'),
          icon: LucideIcons300.refreshCw,
          tooltip: 'Refresh installed agents and templates',
          onPressed: _refreshing
              ? null
              : () => _loadBundle(forceRefresh: true),
        ),
      ],
      child: ListView(
        padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 28),
        children: <Widget>[
          if (_error != null) ...<Widget>[
            InstrumentCallout(
              icon: LucideIcons300.triangleAlert,
              title: 'Action failed',
              body: _error,
              accentColor: tokens.signalDanger,
            ),
            const SizedBox(height: 12),
          ],
          if (_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Row(
                children: <Widget>[
                  InstrumentSpinner(
                    size: 16,
                    color: tokens.signalDone,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Loading cached agents and templates...',
                    style: AnywhereTypography.cardSecondary(tokens),
                  ),
                ],
              ),
            ),

          // 0. Default Shell (Terminal)
          if (machineId != null) ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InstrumentCard(
                padding: EdgeInsets.zero,
                child: InkWell(
                  key: const ValueKey<String>('new-menu-default-shell'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: _launching
                      ? null
                      : () => _launchArgv(
                            argv: const <String>[],
                            name: 'Terminal',
                          ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: tokens.bgSurfaceRaised,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: tokens.borderHairline),
                            ),
                            child: Center(
                              child: ExcludeSemantics(
                                child: Icon(
                                  LucideIcons300.terminal,
                                  size: 16,
                                  color: tokens.fgPrimary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Default Shell (Terminal)',
                                  style: AnywhereTypography.cardPrimary(tokens),
                                ),
                                Text(
                                  'Open default login shell in $_effectiveCwd',
                                  style: AnywhereTypography.microMeta(tokens),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          ExcludeSemantics(
                            child: Icon(
                              LucideIcons300.chevronRight,
                              size: 16,
                              color: tokens.fgMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],

          // 1. Installed Agents
          if (!_loading) ...<Widget>[
            InstrumentSectionKicker(
              'Installed Agents',
              trailing: Text(
                '${installedAgents.length}',
                style: AnywhereTypography.microMeta(tokens),
              ),
              padding: const EdgeInsets.fromLTRB(0, 4, 0, 8),
            ),
            if (installedAgents.isEmpty)
              InstrumentCard(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'No installed agent CLIs reported on this Machine.',
                  style: AnywhereTypography.cardSecondary(tokens),
                ),
              )
            else
              ...installedAgents.map(
                (agent) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _AgentLaunchTile(
                    key: ValueKey<String>('agent-tile-${agent.key}'),
                    agent: agent,
                    onTap: _launching
                        ? null
                        : () => _launchArgv(
                              argv: agent.run.isEmpty
                                  ? <String>[agent.key]
                                  : agent.run,
                              name: agent.name,
                            ),
                  ),
                ),
              ),

            if (uninstalledAgents.isNotEmpty) ...<Widget>[
              const InstrumentSectionKicker('Not Detected on Machine'),
              ...uninstalledAgents.map(
                (agent) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _AgentLaunchTile(
                    key: ValueKey<String>('agent-tile-${agent.key}'),
                    agent: agent,
                    onTap: null,
                  ),
                ),
              ),
            ],

            // 2. Templates
            InstrumentSectionKicker(
              'Templates',
              trailing: Text(
                '${templates.length}',
                style: AnywhereTypography.microMeta(tokens),
              ),
            ),
            if (templates.isEmpty)
              InstrumentCard(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'No agent Templates configured on this Machine.',
                  style: AnywhereTypography.cardSecondary(tokens),
                ),
              )
            else
              ...templates.map(
                (tpl) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    key: ValueKey<String>('template-tile-${tpl.name}'),
                    color: tokens.bgSurfaceRaised,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: tokens.borderHairline),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: (_launching || tpl.error != null)
                          ? null
                          : () {
                              final argv = splitCommandArgv(tpl.command);
                              if (argv.isNotEmpty) {
                                _launchArgv(argv: argv, name: tpl.name);
                              }
                            },
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 54),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: <Widget>[
                              ExcludeSemantics(
                                child: Icon(
                                  LucideIcons300.sparkles,
                                  size: 16,
                                  color: tokens.signalDone,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Text(
                                      tpl.name,
                                      style: AnywhereTypography.cardPrimary(
                                        tokens,
                                      ),
                                    ),
                                    if (tpl.description.isNotEmpty) ...<Widget>[
                                      const SizedBox(height: 2),
                                      Text(
                                        tpl.description,
                                        style: AnywhereTypography.cardSecondary(
                                          tokens,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 3),
                                    Text(
                                      tpl.command,
                                      style: AnywhereTypography.terminalMono(
                                        color: tokens.fgMuted,
                                        fontSize: 11.5,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (tpl.error != null) ...<Widget>[
                                      const SizedBox(height: 4),
                                      Text(
                                        tpl.error!,
                                        style: AnywhereTypography.microMeta(
                                          tokens,
                                        ).copyWith(color: tokens.signalDanger),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              ExcludeSemantics(
                                child: Icon(
                                  LucideIcons300.play,
                                  size: 16,
                                  color: tokens.fgMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],

          // 3. Custom Command
          const InstrumentSectionKicker('Custom Command'),
          InstrumentCard(
            padding: const EdgeInsets.all(12),
            child: Form(
              key: _customFormKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  TextFormField(
                    key: const ValueKey<String>('custom-cmd-field'),
                    controller: _commandController,
                    style: AnywhereTypography.terminalMono(
                      color: tokens.fgPrimary,
                      fontSize: 13,
                    ),
                    decoration: instrumentInputDecoration(
                      tokens,
                      labelText: 'Command',
                      hintText: 'e.g. zsh, claude, or cargo test',
                      prefixIcon: ExcludeSemantics(
                        child: Icon(
                          LucideIcons300.terminal,
                          size: 16,
                          color: tokens.fgMuted,
                        ),
                      ),
                    ),
                    validator: (String? value) {
                      if (value == null || splitCommandArgv(value).isEmpty) {
                        return 'Enter a command to launch';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    key: const ValueKey<String>('custom-cwd-field'),
                    controller: _cwdController,
                    style: AnywhereTypography.terminalMono(
                      color: tokens.fgPrimary,
                      fontSize: 12.5,
                    ),
                    decoration: instrumentInputDecoration(
                      tokens,
                      labelText: 'Working Directory (optional)',
                      hintText: '/path/to/repo',
                      prefixIcon: ExcludeSemantics(
                        child: Icon(
                          LucideIcons300.folder,
                          size: 16,
                          color: tokens.fgMuted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const ValueKey<String>('custom-cmd-launch'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      backgroundColor: tokens.signalDone,
                      foregroundColor: tokens.bgCanvas,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: _launching
                        ? null
                        : () {
                            if (_customFormKey.currentState?.validate() !=
                                true) {
                              return;
                            }
                            final argv = splitCommandArgv(
                              _commandController.text,
                            );
                            _launchArgv(
                              argv: argv,
                              name: argv.first,
                              cwdOverride: _cwdController.text,
                            );
                          },
                    icon: const Icon(LucideIcons300.play, size: 16),
                    label: const Text('Launch Terminal'),
                  ),
                ],
              ),
            ),
          ),

          // 4. Workspace Actions
          const InstrumentSectionKicker('Space & Worktree Actions'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              _WorkspaceActionChip(
                key: const ValueKey<String>('action-new-space'),
                icon: LucideIcons300.folderPlus,
                label: 'New Space',
                onTap: machineId == null ? null : _openNewSpaceDialog,
              ),
              _WorkspaceActionChip(
                key: const ValueKey<String>('action-new-worktree'),
                icon: LucideIcons300.gitBranch,
                label: 'New Worktree',
                onTap: widget.onOpenNewWorktree == null
                    ? null
                    : () async {
                        await _closeIfModal();
                        await widget.onOpenNewWorktree!();
                      },
              ),
              _WorkspaceActionChip(
                key: const ValueKey<String>('action-open-worktree'),
                icon: LucideIcons300.folderGit2,
                label: 'Open Worktree',
                onTap: widget.onOpenExistingWorktree == null
                    ? null
                    : () async {
                        await _closeIfModal();
                        await widget.onOpenExistingWorktree!();
                      },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AgentLaunchTile extends StatelessWidget {
  const _AgentLaunchTile({
    super.key,
    required this.agent,
    required this.onTap,
  });

  final FfiKnownAgent agent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final cmdPreview =
        agent.run.isEmpty ? agent.key : agent.run.join(' ');
    return Material(
      color: tokens.bgSurfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: tokens.borderHairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: <Widget>[
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: tokens.bgSurface,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: ExcludeSemantics(
                    child: Icon(
                      LucideIcons300.bot,
                      size: 17,
                      color: agent.installed
                          ? tokens.signalDone
                          : tokens.fgMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              agent.name,
                              style: AnywhereTypography.cardPrimary(tokens)
                                  .copyWith(
                                    color: agent.installed
                                        ? tokens.fgPrimary
                                        : tokens.fgMuted,
                                  ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          InstrumentBadge(
                            label: agent.installed
                                ? 'Installed'
                                : 'Not Installed',
                            foreground: agent.installed
                                ? tokens.signalPositive
                                : tokens.fgMuted,
                            background: agent.installed
                                ? tokens.signalPositive.withValues(alpha: 0.12)
                                : tokens.bgSurface,
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        cmdPreview,
                        style: AnywhereTypography.terminalMono(
                          color: tokens.fgMuted,
                          fontSize: 11.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (agent.installed)
                  ExcludeSemantics(
                    child: Icon(
                      LucideIcons300.play,
                      size: 16,
                      color: tokens.fgSecondary,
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

class _WorkspaceActionChip extends StatelessWidget {
  const _WorkspaceActionChip({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: tokens.fgPrimary,
        backgroundColor: tokens.bgSurfaceRaised,
        side: BorderSide(color: tokens.borderHairline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      icon: Icon(icon, size: 16),
      label: Text(label),
    );
  }
}

class _NewSpaceDialog extends StatefulWidget {
  const _NewSpaceDialog({
    required this.controller,
    required this.machineId,
    required this.initialFolder,
  });

  final AnywhereController controller;
  final String machineId;
  final String initialFolder;

  @override
  State<_NewSpaceDialog> createState() => _NewSpaceDialogState();
}

class _NewSpaceDialogState extends State<_NewSpaceDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _folderCtrl;
  late final TextEditingController _emojiCtrl;
  FfiSpaceColorPreset _colorPreset = FfiSpaceColorPreset.indigo;
  bool _saving = false;

  static const List<FfiSpaceColorPreset> _presets = <FfiSpaceColorPreset>[
    FfiSpaceColorPreset.teal,
    FfiSpaceColorPreset.amber,
    FfiSpaceColorPreset.indigo,
    FfiSpaceColorPreset.slate,
    FfiSpaceColorPreset.moss,
    FfiSpaceColorPreset.rose,
  ];

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController();
    _folderCtrl = TextEditingController(text: widget.initialFolder);
    _emojiCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _folderCtrl.dispose();
    _emojiCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final selectedColor = AnywhereTokens.resolveSpaceColor(
      FfiSpaceColor(preset: _colorPreset),
    );
    final leadingEmoji = _emojiCtrl.text.trim();
    final previewGlyph = leadingEmoji.isNotEmpty
        ? leadingEmoji
        : (_nameCtrl.text.trim().isNotEmpty
              ? _nameCtrl.text.trim()[0].toUpperCase()
              : 'S');

    return AlertDialog(
      backgroundColor: tokens.bgSurface,
      title: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selectedColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              previewGlyph,
              style: AnywhereTypography.cardPrimary(
                tokens,
              ).copyWith(color: tokens.bgCanvas, fontSize: 16),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'New Space',
              style: AnywhereTypography.cardPrimary(tokens),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextFormField(
                key: const ValueKey<String>('new-space-name-field'),
                controller: _nameCtrl,
                onChanged: (_) => setState(() {}),
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Space Name',
                  hintText: 'e.g. billing-api',
                ),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('new-space-folder-field'),
                controller: _folderCtrl,
                style: AnywhereTypography.terminalMono(
                  color: tokens.fgPrimary,
                  fontSize: 12.5,
                ),
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Remote Folder',
                  hintText: '/home/user/repo',
                ),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('new-space-emoji-field'),
                controller: _emojiCtrl,
                onChanged: (_) => setState(() {}),
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Leading Emoji (optional)',
                  helperText: 'Optional user-chosen Space avatar badge',
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'IDENTITY TONE',
                style: AnywhereTypography.sectionKicker(tokens),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _presets.map((preset) {
                  final swatch = AnywhereTokens.resolveSpaceColor(
                    FfiSpaceColor(preset: preset),
                  );
                  final selected = preset == _colorPreset;
                  return Semantics(
                    button: true,
                    selected: selected,
                    label: 'Space color ${preset.name}',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() => _colorPreset = preset),
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Center(
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: swatch,
                              borderRadius: BorderRadius.circular(8),
                              border: selected
                                  ? Border.all(
                                      color: tokens.fgPrimary,
                                      width: 2.5,
                                    )
                                  : null,
                            ),
                            child: selected
                                ? Icon(
                                    LucideIcons300.check,
                                    size: 16,
                                    color: tokens.bgCanvas,
                                  )
                                : null,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(growable: false),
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
          key: const ValueKey<String>('new-space-submit'),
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
                  final emoji = _emojiCtrl.text.trim();
                  await widget.controller.client.spaceCreate(
                    machineId: widget.machineId,
                    name: _nameCtrl.text.trim(),
                    folder: _folderCtrl.text.trim(),
                    argv: const <String>[],
                    color: FfiSpaceColor(preset: _colorPreset),
                    emoji: emoji.isEmpty ? null : emoji,
                  );
                  if (context.mounted) {
                    Navigator.of(context).pop(true);
                  }
                },
          child: const Text('Create Space'),
        ),
      ],
    );
  }
}
