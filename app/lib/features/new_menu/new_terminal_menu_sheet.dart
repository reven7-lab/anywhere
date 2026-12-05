import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/snapshot_queries.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import 'agent_launch_args.dart';
import 'remote_directory_picker_sheet.dart';

/// Modal launcher: the launch directory first, then a single list of what can run
/// there (default shell, installed Agents, Templates), plus custom commands and
/// Space/Worktree actions.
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
  late final RemoteOpScope _opScope = RemoteOpScope(widget.controller);
  final GlobalKey<FormState> _customFormKey = GlobalKey<FormState>();
  late final TextEditingController _commandController;
  late final TextEditingController _cwdController;
  late String _selectedCwd;

  FfiKnownAgentsBundle? _bundle;
  bool _loading = true;
  bool _refreshing = false;
  bool _launching = false;
  bool _pickingProgram = false;
  String? _error;

  String? get _effectiveMachineId {
    if (widget.machineId != null && widget.machineId!.isNotEmpty) {
      return widget.machineId;
    }
    final snap = widget.controller.snapshot;
    final activeSpace = resolveActiveSpace(snap);
    if (activeSpace != null) return activeSpace.machineId;
    if (snap != null && snap.machines.isNotEmpty) {
      return snap.machines.first.machineId;
    }
    return null;
  }

  String? get _effectiveSpaceId {
    if (widget.spaceId != null && widget.spaceId!.isNotEmpty) {
      return widget.spaceId;
    }
    return widget.controller.snapshot?.activeSpaceId;
  }

  String get _initialCwd {
    if (widget.cwd != null && widget.cwd!.isNotEmpty) {
      return widget.cwd!;
    }
    final sp = resolveSpaceById(widget.controller.snapshot, _effectiveSpaceId);
    if (sp != null) return sp.folder;
    return '~';
  }

  @override
  void initState() {
    super.initState();
    _selectedCwd = _initialCwd;
    _commandController = TextEditingController();
    _cwdController = TextEditingController(text: _selectedCwd);
    _loadBundle(forceRefresh: false);
  }

  @override
  void dispose() {
    _opScope.dispose();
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
        _error = context.l10n.newMenuConnectFirst;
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
      final result = await _opScope.run(
        'known-agents',
        (String opId) => widget.controller.client.getKnownAgentsAndTemplates(
          opId: opId,
          machineId: machineId,
          forceRefresh: forceRefresh,
        ),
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

  Future<void> _pickLaunchDirectory() async {
    final machineId = _effectiveMachineId;
    if (machineId == null || _launching) return;
    final picked = await showRemoteDirectoryPickerSheet(
      context: context,
      controller: widget.controller,
      machineId: machineId,
      initialPath: _selectedCwd,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedCwd = picked;
        _cwdController.text = picked;
      });
    }
  }

  Future<void> _launchArgv({
    required List<String> argv,
    String? name,
    String? cwdOverride,
  }) async {
    final machineId = _effectiveMachineId;
    if (machineId == null || _launching) return;
    final targetCwd = (cwdOverride != null && cwdOverride.trim().isNotEmpty)
        ? cwdOverride.trim()
        : _selectedCwd;
    final activeSpace =
        resolveSpaceById(widget.controller.snapshot, _effectiveSpaceId);
    final keepSpace = activeSpace != null &&
        normalizeRemoteDirPath(activeSpace.folder) ==
            normalizeRemoteDirPath(targetCwd);
    setState(() {
      _launching = true;
      _error = null;
    });
    try {
      await widget.controller.client.runNewTerminalOrAgent(
        machineId: machineId,
        cwd: targetCwd,
        argv: argv,
        name: name,
        spaceId: keepSpace ? _effectiveSpaceId : null,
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
        initialFolder: _selectedCwd,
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
    final prefs =
        widget.controller.snapshot?.preferences ?? defaultUserPreferences();

    final installedAgents =
        bundle?.agents.where((a) => a.installed).toList(growable: false) ??
        const <FfiKnownAgent>[];
    final uninstalledAgents =
        bundle?.agents.where((a) => !a.installed).toList(growable: false) ??
        const <FfiKnownAgent>[];
    final templates = bundle?.templates ?? const <FfiTemplateInfo>[];

    return HerdrSheetFrame(
      title: context.l10n.newMenuTitle,
      subtitle: machineId == null
          ? context.l10n.newMenuNoMachine
          : '$machineId · $_selectedCwd',
      leading: _pickingProgram
          ? InstrumentIconButton(
              key: const ValueKey<String>('new-menu-back-btn'),
              icon: LucideIcons300.chevronLeft,
              tooltip: context.l10n.newMenuBack,
              onPressed: _launching
                  ? null
                  : () => setState(() => _pickingProgram = false),
            )
          : null,
      leadingIcon: _pickingProgram ? null : LucideIcons300.plus,
      actions: <Widget>[
        if (bundle != null && (bundle.fromCache || bundle.stale))
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: InstrumentBadge(
              label: bundle.stale
                  ? context.l10n.newMenuStale
                  : context.l10n.newMenuCached,
              foreground: bundle.stale
                  ? tokens.signalNeedsYou
                  : tokens.fgMuted,
              background: tokens.bgSurfaceRaised,
            ),
          ),
        InstrumentIconButton(
          key: const ValueKey<String>('new-menu-refresh-btn'),
          icon: LucideIcons300.refreshCw,
          tooltip: context.l10n.newMenuRefresh,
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
              title: context.l10n.newMenuActionFailed,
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
                  InstrumentSpinner(size: 16, color: tokens.fgSecondary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      context.l10n.newMenuLoading,
                      style: AnywhereTypography.cardSecondary(tokens),
                    ),
                  ),
                ],
              ),
            ),

          // Launch directory: the one field every launch is scoped to.
          if (machineId != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: HerdrGroupCard(
                child: InkWell(
                  key: const ValueKey<String>('new-menu-launch-dir-btn'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: _launching ? null : _pickLaunchDirectory,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        children: <Widget>[
                          ExcludeSemantics(
                            child: Icon(
                              LucideIcons300.folder,
                              size: 16,
                              color: tokens.fgSecondary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _selectedCwd,
                              style: AnywhereTypography.terminalMono(
                                color: tokens.fgPrimary,
                                fontSize: 12.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            context.l10n.newMenuBrowseDirectory,
                            style: AnywhereTypography.caption(tokens).copyWith(
                              color: tokens.fgSecondary,
                            ),
                          ),
                          const SizedBox(width: 2),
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

          // Stage 1: one entry into a launch, and no per-Agent play buttons.
          if (!_pickingProgram && machineId != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FilledButton.icon(
                key: const ValueKey<String>('new-menu-start-btn'),
                style: instrumentPrimaryButtonStyle(
                  context,
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: _launching || _loading
                    ? null
                    : () => setState(() => _pickingProgram = true),
                icon: const Icon(LucideIcons300.rocket, size: 17),
                label: Text(context.l10n.newMenuChooseWhatToStart),
              ),
            ),

          // Stage 2: the list of what can run in that directory.
          if (_pickingProgram && !_loading) ...<Widget>[
            InstrumentSectionHeader(context.l10n.newMenuStartTitle),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: HerdrGroupCard(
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
                          SettingsBadgeIcon(
                            color: tokens.fgSecondary,
                            icon: LucideIcons300.terminal,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  context.l10n.newMenuDefaultShell,
                                  style: AnywhereTypography.cardPrimary(tokens),
                                ),
                                Text(
                                  context.l10n.newMenuDefaultShellSubtitle(
                                    _selectedCwd,
                                  ),
                                  style: AnywhereTypography.caption(tokens),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            InstrumentSectionHeader(
              context.l10n.newMenuInstalledAgents,
              trailing: Text(
                '${installedAgents.length}',
                style: AnywhereTypography.microMeta(tokens),
              ),
              padding: const EdgeInsets.fromLTRB(0, 4, 0, 8),
            ),
            if (installedAgents.isEmpty)
              HerdrGroupCard(
                padding: const EdgeInsets.all(14),
                child: Text(
                  context.l10n.newMenuNoInstalledAgents,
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
                    launchArgs: agentLaunchArgsFor(prefs, agent.key),
                    onTap: _launching
                        ? null
                        : () => _launchArgv(
                            argv: agentLaunchArgv(
                              run: agent.run.isEmpty
                                  ? <String>[agent.key]
                                  : agent.run,
                              extraArgs: agentLaunchArgsFor(prefs, agent.key),
                            ),
                            name: agent.name,
                          ),
                  ),
                ),
              ),

            if (uninstalledAgents.isNotEmpty) ...<Widget>[
              InstrumentSectionHeader(context.l10n.newMenuNotDetected),
              ...uninstalledAgents.map(
                (agent) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _AgentLaunchTile(
                    key: ValueKey<String>('agent-tile-${agent.key}'),
                    agent: agent,
                    launchArgs: null,
                    onTap: null,
                  ),
                ),
              ),
            ],

            InstrumentSectionHeader(
              context.l10n.newMenuTemplates,
              trailing: Text(
                '${templates.length}',
                style: AnywhereTypography.microMeta(tokens),
              ),
            ),
            if (templates.isEmpty)
              HerdrGroupCard(
                padding: const EdgeInsets.all(14),
                child: Text(
                  context.l10n.newMenuNoTemplates,
                  style: AnywhereTypography.cardSecondary(tokens),
                ),
              )
            else
              ...templates.map(
                (tpl) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: HerdrGroupCard(
                    key: ValueKey<String>('template-tile-${tpl.name}'),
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
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: <Widget>[
                              SettingsBadgeIcon(
                                color: tokens.fgSecondary,
                                iconColor: tpl.error != null
                                    ? tokens.signalDanger
                                    : null,
                                icon: LucideIcons300.sparkles,
                              ),
                              const SizedBox(width: 12),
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
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],

          // Custom command: free-form escape hatch, not an Agent shortcut.
          if (!_pickingProgram) ...<Widget>[
            InstrumentSectionHeader(context.l10n.newMenuCustomCommand),
            HerdrGroupCard(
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
                        labelText: context.l10n.newMenuCommand,
                        hintText: context.l10n.newMenuCommandHint,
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
                          return context.l10n.newMenuCommandRequired;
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
                        labelText: context.l10n.newMenuWorkingDirectory,
                        hintText: '/path/to/repo',
                        prefixIcon: ExcludeSemantics(
                          child: Icon(
                            LucideIcons300.folder,
                            size: 16,
                            color: tokens.fgMuted,
                          ),
                        ),
                        suffixIcon: IconButton(
                          tooltip: context.l10n.newMenuChooseDirectoryTitle,
                          icon: Icon(
                            LucideIcons300.folderOpen,
                            size: 16,
                            color: tokens.fgSecondary,
                          ),
                          onPressed: _launching ? null : _pickLaunchDirectory,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const ValueKey<String>('custom-cmd-launch'),
                      style: instrumentSecondaryButtonStyle(
                        context,
                        minimumSize: const Size.fromHeight(48),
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
                      label: Text(context.l10n.newMenuLaunch),
                    ),
                  ],
                ),
              ),
            ),

            // Workspace actions
            InstrumentSectionHeader(context.l10n.newMenuSpaceActions),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _WorkspaceActionChip(
                  key: const ValueKey<String>('action-new-space'),
                  icon: LucideIcons300.folderPlus,
                  label: context.l10n.newMenuNewSpace,
                  onTap: machineId == null ? null : _openNewSpaceDialog,
                ),
                _WorkspaceActionChip(
                  key: const ValueKey<String>('action-new-worktree'),
                  icon: LucideIcons300.gitBranch,
                  label: context.l10n.newMenuNewWorktree,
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
                  label: context.l10n.newMenuOpenWorktree,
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
        ],
      ),
    );
  }
}

class _AgentLaunchTile extends StatelessWidget {
  const _AgentLaunchTile({
    super.key,
    required this.agent,
    required this.launchArgs,
    required this.onTap,
  });

  final FfiKnownAgent agent;
  /// Extra arguments appended to the bundled launch argv, shown so the row previews the real command.
  final String? launchArgs;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final base = agent.run.isEmpty ? <String>[agent.key] : agent.run;
    final cmdPreview = agentLaunchArgv(
      run: base,
      extraArgs: launchArgs ?? '',
    ).join(' ');
    return HerdrGroupCard(
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: <Widget>[
                SettingsBadgeIcon(
                  color: tokens.fgSecondary,
                  icon: LucideIcons300.bot,
                  iconColor:
                      agent.installed ? tokens.fgSecondary : tokens.fgMuted,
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
                                ? context.l10n.newMenuInstalled
                                : context.l10n.newMenuNotInstalled,
                            foreground: agent.installed
                                ? tokens.fgSecondary
                                : tokens.fgMuted,
                            background: tokens.bgSurfaceHover,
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
    return OutlinedButton.icon(
      onPressed: onTap,
      style: instrumentSecondaryButtonStyle(context),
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
      backgroundColor: tokens.bgSurfaceRaised,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(tokens),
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
              style: AnywhereTypography.cardPrimary(tokens).copyWith(
                color: Theme.of(context).colorScheme.onPrimary,
                fontSize: 16,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              context.l10n.newMenuNewSpace,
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
                  labelText: context.l10n.newMenuSpaceName,
                  hintText: context.l10n.newMenuSpaceNameHint,
                ),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty)
                    ? context.l10n.newMenuRequired
                    : null,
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
                  labelText: context.l10n.newMenuRemoteFolder,
                  hintText: '/home/user/repo',
                  suffixIcon: IconButton(
                    tooltip: context.l10n.newMenuChooseDirectoryTitle,
                    icon: Icon(
                      LucideIcons300.folderOpen,
                      size: 16,
                      color: tokens.fgSecondary,
                    ),
                    onPressed: _saving
                        ? null
                        : () async {
                            final picked = await showRemoteDirectoryPickerSheet(
                              context: context,
                              controller: widget.controller,
                              machineId: widget.machineId,
                              initialPath: _folderCtrl.text.trim().isEmpty
                                  ? widget.initialFolder
                                  : _folderCtrl.text.trim(),
                            );
                            if (picked != null && mounted) {
                              setState(() {
                                _folderCtrl.text = picked;
                                if (_nameCtrl.text.trim().isEmpty) {
                                  final parts = picked
                                      .split('/')
                                      .where((p) => p.isNotEmpty)
                                      .toList();
                                  if (parts.isNotEmpty) {
                                    _nameCtrl.text = parts.last;
                                  }
                                }
                              });
                            }
                          },
                  ),
                ),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty)
                    ? context.l10n.newMenuRequired
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('new-space-emoji-field'),
                controller: _emojiCtrl,
                onChanged: (_) => setState(() {}),
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: context.l10n.newMenuEmoji,
                  helperText: context.l10n.newMenuEmojiHelper,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                context.l10n.newMenuIdentityTone,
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
                    label: context.l10n.newMenuSpaceColor(preset.name),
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
          child: Text(context.l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey<String>('new-space-submit'),
          style: instrumentPrimaryButtonStyle(context),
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
          child: Text(context.l10n.newMenuCreateSpace),
        ),
      ],
    );
  }
}
