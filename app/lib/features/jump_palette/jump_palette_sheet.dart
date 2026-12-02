import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/app_routes.dart';
import '../../theme/anywhere_theme.dart';
import '../settings/instrument_chrome.dart';
import '../settings/preferences_ext.dart';

enum _PaletteMode { jump, commands }

/// Unified frosted modal sheet switching seamlessly between Global Jump
/// (Machines, Spaces, Tabs, Panes, and tree-indented Sub-agents) and Command Palette.
class JumpPaletteSheet extends StatefulWidget {
  const JumpPaletteSheet({
    super.key,
    required this.controller,
    this.startInPaletteMode = false,
    this.onOpenTerminalView,
    this.delegates,
  });

  final AnywhereController controller;
  final bool startInPaletteMode;
  final VoidCallback? onOpenTerminalView;
  final AnywhereExtendedDelegates? delegates;

  @override
  State<JumpPaletteSheet> createState() => _JumpPaletteSheetState();
}

class _JumpPaletteSheetState extends State<JumpPaletteSheet> {
  late final TextEditingController _queryController;
  late final FocusNode _searchFocusNode;
  late _PaletteMode _manualMode;

  @override
  void initState() {
    super.initState();
    _manualMode =
        widget.startInPaletteMode ? _PaletteMode.commands : _PaletteMode.jump;
    _queryController = TextEditingController();
    _searchFocusNode = FocusNode()..addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant JumpPaletteSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.startInPaletteMode != widget.startInPaletteMode) {
      _manualMode =
          widget.startInPaletteMode ? _PaletteMode.commands : _PaletteMode.jump;
    }
  }

  @override
  void dispose() {
    _searchFocusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    _queryController.dispose();
    super.dispose();
  }

  bool get _hasCommandPrefix => _queryController.text.trimLeft().startsWith('>');

  _PaletteMode get _effectiveMode =>
      _hasCommandPrefix ? _PaletteMode.commands : _manualMode;

  String get _effectiveQuery {
    final raw = _queryController.text.trim();
    if (raw.startsWith('>')) {
      return raw.substring(1).trim();
    }
    return raw;
  }

  Future<void> _closeSheetIfModal() async {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    }
  }

  Future<void> _runWithDelegateContext(
    Future<void> Function(BuildContext navContext) action,
  ) async {
    final nav = Navigator.of(context);
    final navContext = nav.context;
    if (nav.canPop()) {
      nav.pop();
    }
    if (!navContext.mounted) return;
    await action(navContext);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final gutter = instrumentGutter(context);

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (BuildContext context, _) {
        final snapshot = widget.controller.snapshot;
        final mode = _effectiveMode;
        final query = _effectiveQuery;

        return InstrumentSheetFrame(
          frosted: true,
          title: mode == _PaletteMode.jump ? 'Global Jump' : 'Command Palette',
          subtitle: mode == _PaletteMode.jump
              ? 'Type > for commands'
              : 'app.palette',
          leadingIcon: mode == _PaletteMode.jump
              ? LucideIcons300.search
              : LucideIcons300.command,
          child: Column(
            children: <Widget>[
              Padding(
                padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 10),
                child: Column(
                  children: <Widget>[
                    AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: _searchFocusNode.hasFocus
                            ? <BoxShadow>[
                                BoxShadow(
                                  color: tokens.signalDone.withValues(
                                    alpha: 0.22,
                                  ),
                                  blurRadius: 12,
                                  spreadRadius: 0,
                                ),
                              ]
                            : null,
                      ),
                      child: TextField(
                        key: const ValueKey<String>('jump-search-field'),
                        controller: _queryController,
                        focusNode: _searchFocusNode,
                        autofocus: true,
                        onChanged: (_) => setState(() {}),
                        style: AnywhereTypography.cardPrimary(tokens)
                            .copyWith(fontWeight: FontWeight.w500),
                        decoration: instrumentInputDecoration(
                          tokens,
                          capsule: true,
                          hintText: mode == _PaletteMode.jump
                              ? 'Jump to a terminal, space, sub-agent, or >command...'
                              : 'Search commands (zoom, theme, agent, files)...',
                          prefixIcon: ExcludeSemantics(
                            child: Icon(
                              mode == _PaletteMode.jump
                                  ? LucideIcons300.search
                                  : LucideIcons300.command,
                              size: 16,
                              color: _searchFocusNode.hasFocus
                                  ? tokens.signalDone
                                  : tokens.fgMuted,
                            ),
                          ),
                          suffixIcon: _queryController.text.isNotEmpty
                              ? InstrumentIconButton(
                                  icon: LucideIcons300.x,
                                  tooltip: 'Clear search',
                                  onPressed: () {
                                    _queryController.clear();
                                    setState(() {});
                                  },
                                )
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    InstrumentSegmentedControl<_PaletteMode>(
                      selected: mode,
                      onChanged: (_PaletteMode picked) {
                        setState(() {
                          _manualMode = picked;
                          if (picked == _PaletteMode.jump &&
                              _hasCommandPrefix) {
                            _queryController.text = _effectiveQuery;
                          }
                        });
                      },
                      segments: const <InstrumentSegment<_PaletteMode>>[
                        InstrumentSegment<_PaletteMode>(
                          key: ValueKey<String>('palette-mode-jump'),
                          value: _PaletteMode.jump,
                          icon: LucideIcons300.terminal,
                          label: 'Jump',
                        ),
                        InstrumentSegment<_PaletteMode>(
                          key: ValueKey<String>('palette-mode-commands'),
                          value: _PaletteMode.commands,
                          icon: LucideIcons300.command,
                          label: 'Commands',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: mode == _PaletteMode.jump
                    ? _buildJumpList(context, snapshot, query, tokens, gutter)
                    : _buildCommandList(
                        context,
                        snapshot,
                        query,
                        tokens,
                        gutter,
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildJumpList(
    BuildContext context,
    FfiAppSnapshot? snapshot,
    String query,
    AnywhereTokens tokens,
    double gutter,
  ) {
    if (snapshot == null) {
      return Center(
        child: Text(
          'Space loading...',
          style: AnywhereTypography.cardSecondary(tokens),
        ),
      );
    }

    final inboxByPane = <String, FfiInboxItem>{};
    final inboxByTerminal = <String, FfiInboxItem>{};
    final allInbox = <FfiInboxItem>[
      ...snapshot.inboxPriority.pinned,
      for (final section in snapshot.inboxPriority.sections) ...section.items,
    ];
    for (final item in allInbox) {
      inboxByPane[item.paneId] = item;
      inboxByTerminal[item.qualifiedTerminal] = item;
    }

    final entries = <_JumpEntry>[];

    // Panes & Tabs with tree-indented Sub-agents nested immediately beneath parent pane
    for (final space in snapshot.spaces) {
      for (final tab in space.tabs) {
        for (final pane in tab.panes) {
          final inbox = inboxByPane[pane.id] ??
              (pane.qualifiedTerminal != null
                  ? inboxByTerminal[pane.qualifiedTerminal!]
                  : null);
          final paneName = pane.name ?? inbox?.program.name ?? tab.name;
          final snippet = inbox?.title ?? '${tab.name} · ${space.folder}';
          final status = pane.status ?? inbox?.status ?? tab.status ?? 'idle';

          final paneEntry = _JumpEntry(
            key: ValueKey<String>('jump-pane-${pane.id}'),
            kind: _JumpKind.pane,
            title: paneName,
            subtitle: snippet,
            spaceName: space.name,
            spaceColor: AnywhereTokens.resolveSpaceColor(space.color),
            machineId: space.machineId,
            status: status,
            indentLevel: 0,
            searchText:
                '$paneName $snippet ${space.name} ${tab.name} ${space.machineId} ${pane.terminalAddr ?? ''}',
            onTap: () async {
              await widget.controller.client.setActivePane(paneId: pane.id);
              await _closeSheetIfModal();
              widget.onOpenTerminalView?.call();
            },
          );

          final childEntries = <_JumpEntry>[];
          if (inbox != null) {
            for (final sub in inbox.subAgents) {
              childEntries.add(
                _JumpEntry(
                  key: ValueKey<String>(
                    'jump-subagent-${sub.qualifiedTerminal}',
                  ),
                  kind: _JumpKind.subAgent,
                  title: sub.name,
                  subtitle: '${sub.program.name} · Sub-agent of $paneName',
                  spaceName: space.name,
                  spaceColor: AnywhereTokens.resolveSpaceColor(space.color),
                  machineId: sub.machineId,
                  status: sub.status,
                  indentLevel: 1,
                  searchText:
                      '${sub.name} ${sub.program.name} subagent $paneName ${space.name} ${sub.machineId}',
                  onTap: () async {
                    await widget.controller.client.subAgentPeek(
                      qualifiedTerminal: sub.qualifiedTerminal,
                    );
                    await widget.controller.showTerminal(
                      sub.machineId,
                      sub.terminalAddr,
                      cols: 80,
                      rows: 24,
                    );
                    await _closeSheetIfModal();
                    widget.onOpenTerminalView?.call();
                  },
                ),
              );
            }
          }

          if (query.isEmpty) {
            entries.add(paneEntry);
            entries.addAll(childEntries);
          } else {
            final paneScore = _fuzzyScore(paneEntry.searchText, query);
            final matchedChildren = childEntries
                .where((c) => _fuzzyScore(c.searchText, query) > 0)
                .toList(growable: false);
            if (paneScore > 0) {
              entries.add(paneEntry);
              entries.addAll(
                matchedChildren.isNotEmpty ? matchedChildren : childEntries,
              );
            } else if (matchedChildren.isNotEmpty) {
              entries.addAll(matchedChildren);
            }
          }
        }
      }

      // Space entry
      final spaceEntry = _JumpEntry(
        key: ValueKey<String>('jump-space-${space.id}'),
        kind: _JumpKind.space,
        title: space.name,
        subtitle: space.folder,
        spaceName: space.gitBranch ?? 'Space',
        spaceColor: AnywhereTokens.resolveSpaceColor(space.color),
        spaceEmoji: space.emoji,
        machineId: space.machineId,
        status: null,
        indentLevel: 0,
        searchText:
            '${space.name} ${space.folder} ${space.gitBranch ?? ''} ${space.machineId}',
        onTap: () async {
          final targetTab = space.tabs.isNotEmpty ? space.tabs.first : null;
          final targetPane =
              targetTab != null && targetTab.panes.isNotEmpty
                  ? targetTab.panes.first
                  : null;
          if (targetPane != null) {
            await widget.controller.client.setActivePane(paneId: targetPane.id);
          } else if (targetTab != null) {
            await widget.controller.client.tabSelect(tabId: targetTab.id);
          }
          await _closeSheetIfModal();
          widget.onOpenTerminalView?.call();
        },
      );
      if (query.isEmpty || _fuzzyScore(spaceEntry.searchText, query) > 0) {
        entries.add(spaceEntry);
      }
    }

    // Machine entries
    for (final machine in snapshot.machines) {
      final machineEntry = _JumpEntry(
        key: ValueKey<String>('jump-machine-${machine.machineId}'),
        kind: _JumpKind.machine,
        title: machine.machineId,
        subtitle: machine.state.name,
        spaceName: 'Machine',
        machineId: machine.machineId,
        status: machine.state == FfiMachineConnectionState.connected
            ? 'connected'
            : 'idle',
        indentLevel: 0,
        searchText: '${machine.machineId} ${machine.state.name} machine',
        onTap: () async {
          if (widget.delegates?.openMachines != null) {
            await _runWithDelegateContext(
              (navCtx) => widget.delegates!.openMachines!(navCtx),
            );
          } else {
            await _closeSheetIfModal();
          }
        },
      );
      if (query.isEmpty || _fuzzyScore(machineEntry.searchText, query) > 0) {
        entries.add(machineEntry);
      }
    }

    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No matching terminals, spaces, or sub-agents.',
            style: AnywhereTypography.cardSecondary(tokens),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 24),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (BuildContext context, int index) {
        final entry = entries[index];
        final leftIndent = entry.indentLevel * 24.0;
        final dotColor = entry.status == 'connected'
            ? tokens.signalPositive
            : statusColorFor(entry.status, tokens);

        final isSubAgent = entry.kind == _JumpKind.subAgent;
        final isUrgent = entry.status == 'blocked' || entry.status == 'error';
        final hasGlow = isUrgent || entry.status == 'done';

        return Padding(
          padding: EdgeInsets.only(left: leftIndent),
          child: InstrumentCard(
            key: entry.key,
            radius: 12,
            elevated: false,
            color: isSubAgent
                ? tokens.bgSurfaceRaised.withValues(alpha: 0.72)
                : tokens.bgSurface,
            borderColor: isUrgent
                ? tokens.signalNeedsYou.withValues(alpha: 0.35)
                : tokens.borderHairline,
            child: InkWell(
              onTap: entry.onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 54),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: <Widget>[
                      if (isSubAgent) ...<Widget>[
                        ExcludeSemantics(
                          child: Icon(
                            LucideIcons300.cornerDownRight,
                            size: 14,
                            color: tokens.fgMuted,
                          ),
                        ),
                        const SizedBox(width: 6),
                        InstrumentAccentPill(
                          color: dotColor,
                          width: 2.5,
                          height: 18,
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (entry.kind == _JumpKind.space)
                        Container(
                          width: 30,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: entry.spaceColor ?? tokens.signalDone,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: entry.spaceEmoji != null &&
                                  entry.spaceEmoji!.trim().isNotEmpty
                              ? Text(
                                  entry.spaceEmoji!,
                                  style: const TextStyle(fontSize: 14),
                                )
                              : Text(
                                  entry.title.isNotEmpty
                                      ? entry.title[0].toUpperCase()
                                      : 'S',
                                  style: AnywhereTypography.cardPrimary(tokens)
                                      .copyWith(
                                        fontSize: 13,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onPrimary,
                                      ),
                                ),
                        )
                      else if (entry.kind == _JumpKind.machine)
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: tokens.bgSurfaceRaised,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: tokens.borderHairline),
                          ),
                          child: ExcludeSemantics(
                            child: Icon(
                              LucideIcons300.server,
                              size: 15,
                              color: dotColor,
                            ),
                          ),
                        )
                      else
                        InstrumentStatusDot(color: dotColor, glow: hasGlow),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Flexible(
                                  child: Text(
                                    entry.title,
                                    style: AnywhereTypography.cardPrimary(
                                      tokens,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (isSubAgent) ...<Widget>[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tokens.bgSurface,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: tokens.borderHairline,
                                      ),
                                    ),
                                    child: Text(
                                      'Sub-agent',
                                      maxLines: 1,
                                      softWrap: false,
                                      style: AnywhereTypography.terminalMono(
                                        color: tokens.fgSecondary,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              entry.subtitle,
                              style: AnywhereTypography.microMeta(tokens),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 112),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            InstrumentBadge(
                              label: entry.spaceName,
                              foreground: tokens.fgSecondary,
                              background: tokens.bgSurfaceRaised,
                              borderColor: tokens.borderHairline,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              entry.machineId,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AnywhereTypography.microMeta(tokens)
                                  .copyWith(fontSize: 11),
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
        );
      },
    );
  }

  List<_PaletteCommand> _buildCommands(FfiAppSnapshot? snapshot) {
    final prefs = snapshot?.preferences ?? kDefaultUserPreferences;
    final activeSpace = _activeSpace(snapshot);
    final demoMode = snapshot?.demoMode ?? false;

    Future<void> updateFontSize(double next) async {
      await widget.controller.client.updatePreferences(
        prefs: prefs.withClampedFontSize(next),
      );
      await _closeSheetIfModal();
    }

    Future<void> switchTheme(FfiThemePreset preset) async {
      await widget.controller.client.updatePreferences(
        prefs: prefs.copyWith(themePreset: preset),
      );
      await _closeSheetIfModal();
    }

    return <_PaletteCommand>[
      _PaletteCommand(
        id: 'app.zoom_in',
        title: 'Zoom In Terminal',
        subtitle:
            'app.zoom_in · ${prefs.fontSize.toStringAsFixed(0)} → ${(prefs.fontSize + 1).clamp(9, 20).toStringAsFixed(0)} sp',
        icon: LucideIcons300.zoomIn,
        onRun: () => updateFontSize(prefs.fontSize + 1.0),
      ),
      _PaletteCommand(
        id: 'app.zoom_out',
        title: 'Zoom Out Terminal',
        subtitle:
            'app.zoom_out · ${prefs.fontSize.toStringAsFixed(0)} → ${(prefs.fontSize - 1).clamp(9, 20).toStringAsFixed(0)} sp',
        icon: LucideIcons300.zoomOut,
        onRun: () => updateFontSize(prefs.fontSize - 1.0),
      ),
      _PaletteCommand(
        id: 'app.zoom_reset',
        title: 'Reset Terminal Zoom',
        subtitle: 'app.zoom_reset · Reset to 12 sp',
        icon: LucideIcons300.rotateCcw,
        onRun: () => updateFontSize(FfiUserPreferencesX.defaultFontSize),
      ),
      for (final preset in AnywhereThemePreset.values)
        _PaletteCommand(
          id: 'theme.${preset.name}',
          title: 'Switch Theme: ${preset.displayName}',
          subtitle: preset.subtitle,
          icon: preset == AnywhereThemePreset.paper
              ? LucideIcons300.sun
              : LucideIcons300.moon,
          onRun: () => switchTheme(preset.toFfi()),
        ),
      _PaletteCommand(
        id: 'agent.next',
        title: 'Next Actionable Agent',
        subtitle: 'Jump to next item in Inbox order',
        icon: LucideIcons300.arrowDown,
        onRun: () async {
          await widget.controller.client.agentNext();
          await _closeSheetIfModal();
          widget.onOpenTerminalView?.call();
        },
      ),
      _PaletteCommand(
        id: 'agent.prev',
        title: 'Previous Actionable Agent',
        subtitle: 'Jump to previous item in Inbox order',
        icon: LucideIcons300.arrowUp,
        onRun: () async {
          await widget.controller.client.agentPrev();
          await _closeSheetIfModal();
          widget.onOpenTerminalView?.call();
        },
      ),
      _PaletteCommand(
        id: 'demo.toggle',
        title: demoMode ? 'Disable Demo Mode' : 'Enable Demo Mode',
        subtitle: 'Toggle interactive offline demo spaces',
        icon: LucideIcons300.sparkles,
        onRun: () async {
          if (demoMode) {
            await widget.controller.disableDemoMode();
          } else {
            await widget.controller.enableDemoMode();
          }
          await _closeSheetIfModal();
        },
      ),
      _PaletteCommand(
        id: 'machines.open',
        title: 'Open Machines',
        subtitle: 'SSH profiles, Jump Hosts, credentials & readiness',
        icon: LucideIcons300.server,
        onRun: () async {
          final fn = widget.delegates?.openMachines;
          if (fn != null) {
            await _runWithDelegateContext(fn);
          } else {
            await _closeSheetIfModal();
          }
        },
      ),
      _PaletteCommand(
        id: 'settings.open',
        title: 'Open Settings',
        subtitle: 'Theme, Ghostty colors, alerts, key bar, voice & backup',
        icon: LucideIcons300.settings,
        onRun: () async {
          final fn = widget.delegates?.openSettings;
          if (fn != null) {
            await _runWithDelegateContext(fn);
          } else {
            await _closeSheetIfModal();
          }
        },
      ),
      _PaletteCommand(
        id: 'terminal.new',
        title: 'New Terminal / Agent',
        subtitle: 'Launch installed agent, template, command, or Space',
        icon: LucideIcons300.plus,
        onRun: () async {
          final fn = widget.delegates?.openNewMenu;
          if (fn != null) {
            await _runWithDelegateContext(
              (navCtx) => fn(
                navCtx,
                machineId: activeSpace?.machineId,
                spaceId: activeSpace?.id,
                cwd: activeSpace?.folder,
              ),
            );
          } else {
            await _closeSheetIfModal();
          }
        },
      ),
      _PaletteCommand(
        id: 'files.open',
        title: 'Open Remote Files',
        subtitle: activeSpace?.folder ?? 'Browse active Space directory',
        icon: LucideIcons300.folderTree,
        onRun: () async {
          final fn = widget.delegates?.openFiles;
          if (fn != null && activeSpace != null) {
            await _runWithDelegateContext(
              (navCtx) => fn(
                navCtx,
                machineId: activeSpace.machineId,
                rootPath: activeSpace.folder,
              ),
            );
          } else {
            await _closeSheetIfModal();
          }
        },
      ),
      _PaletteCommand(
        id: 'git.changes',
        title: 'Open Remote Changes & Commit',
        subtitle: activeSpace?.folder ?? 'Inspect git status, diff & commit',
        icon: LucideIcons300.fileDiff,
        onRun: () async {
          final fn = widget.delegates?.openChanges;
          if (fn != null && activeSpace != null) {
            await _runWithDelegateContext(
              (navCtx) => fn(
                navCtx,
                machineId: activeSpace.machineId,
                repoPath: activeSpace.folder,
              ),
            );
          } else {
            await _closeSheetIfModal();
          }
        },
      ),
      _PaletteCommand(
        id: 'git.worktrees',
        title: 'Manage Git Worktrees',
        subtitle: activeSpace?.folder ?? 'New, open, or remove linked worktrees',
        icon: LucideIcons300.gitBranch,
        onRun: () async {
          final fn = widget.delegates?.openWorktreeManager;
          if (fn != null && activeSpace != null) {
            await _runWithDelegateContext(
              (navCtx) => fn(
                navCtx,
                machineId: activeSpace.machineId,
                repoPath: activeSpace.folder,
                spaceId: activeSpace.id,
              ),
            );
          } else {
            await _closeSheetIfModal();
          }
        },
      ),
      _PaletteCommand(
        id: 'tab.reopen',
        title: 'Reopen Recent Tab',
        subtitle: 'Restore the most recently closed Tab',
        icon: LucideIcons300.undo2,
        onRun: () async {
          await widget.controller.client.reopenRecent();
          await _closeSheetIfModal();
          widget.onOpenTerminalView?.call();
        },
      ),
    ];
  }

  FfiSpaceSnapshot? _activeSpace(FfiAppSnapshot? snapshot) {
    if (snapshot == null || snapshot.spaces.isEmpty) return null;
    if (snapshot.activeSpaceId != null) {
      final found = snapshot.spaces
          .where((s) => s.id == snapshot.activeSpaceId)
          .firstOrNull;
      if (found != null) return found;
    }
    return snapshot.spaces.first;
  }

  Widget _buildCommandList(
    BuildContext context,
    FfiAppSnapshot? snapshot,
    String query,
    AnywhereTokens tokens,
    double gutter,
  ) {
    final all = _buildCommands(snapshot);
    final filtered = query.isEmpty
        ? all
        : (all
              .map(
                (c) => (
                  cmd: c,
                  score: _fuzzyScore('${c.id} ${c.title} ${c.subtitle}', query),
                ),
              )
              .where((entry) => entry.score > 0)
              .toList()
            ..sort((a, b) => b.score.compareTo(a.score)))
            .map((e) => e.cmd)
            .toList(growable: false);

    if (filtered.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No matching commands.',
            style: AnywhereTypography.cardSecondary(tokens),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 24),
      itemCount: filtered.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (BuildContext context, int index) {
        final cmd = filtered[index];
        return InstrumentCard(
          key: ValueKey<String>('cmd-${cmd.id}'),
          radius: 12,
          elevated: false,
          color: tokens.bgSurface,
          child: InkWell(
            onTap: cmd.onRun,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 54),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: tokens.bgSurfaceRaised,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: tokens.borderHairline),
                      ),
                      child: ExcludeSemantics(
                        child: Icon(
                          cmd.icon,
                          size: 16,
                          color: tokens.signalDone,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            cmd.title,
                            style: AnywhereTypography.cardPrimary(tokens),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            cmd.subtitle,
                            style: AnywhereTypography.microMeta(tokens),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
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
        );
      },
    );
  }
}

enum _JumpKind { pane, subAgent, space, machine }

class _JumpEntry {
  const _JumpEntry({
    required this.key,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.spaceName,
    this.spaceColor,
    this.spaceEmoji,
    required this.machineId,
    required this.status,
    required this.indentLevel,
    required this.searchText,
    required this.onTap,
  });

  final ValueKey<String> key;
  final _JumpKind kind;
  final String title;
  final String subtitle;
  final String spaceName;
  final Color? spaceColor;
  final String? spaceEmoji;
  final String machineId;
  final String? status;
  final int indentLevel;
  final String searchText;
  final Future<void> Function() onTap;
}

class _PaletteCommand {
  const _PaletteCommand({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onRun,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Future<void> Function() onRun;
}

/// Lightweight case-insensitive substring + ordered subsequence fuzzy scorer.
int _fuzzyScore(String haystack, String needle) {
  final h = haystack.toLowerCase();
  final n = needle.trim().toLowerCase();
  if (n.isEmpty) return 1;
  final directIndex = h.indexOf(n);
  if (directIndex >= 0) {
    return 1000 - directIndex;
  }
  var hi = 0;
  var score = 0;
  var streak = 0;
  for (var ni = 0; ni < n.length; ni++) {
    final target = n.codeUnitAt(ni);
    if (target == 32) continue;
    var found = false;
    while (hi < h.length) {
      if (h.codeUnitAt(hi) == target) {
        streak++;
        score += 10 + streak * 4;
        hi++;
        found = true;
        break;
      }
      streak = 0;
      hi++;
    }
    if (!found) return 0;
  }
  return score;
}
