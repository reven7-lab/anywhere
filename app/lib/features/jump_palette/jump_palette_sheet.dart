import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/app_routes.dart';
import '../../theme/anywhere_theme.dart';
import '../../theme/instrument_spinner.dart';
import '../settings/instrument_chrome.dart';
import '../settings/preferences_ext.dart';

enum _PaletteMode { jump, commands }

/// Matte modal sheet switching seamlessly between Global Jump (terminals,
/// tree-indented sub-agent helpers, spaces, machines) and Command Palette (`>`).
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
  late _PaletteMode _manualMode;

  @override
  void initState() {
    super.initState();
    _manualMode =
        widget.startInPaletteMode ? _PaletteMode.commands : _PaletteMode.jump;
    _queryController = TextEditingController();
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

  void _toggleMode() {
    setState(() {
      if (_effectiveMode == _PaletteMode.commands) {
        _manualMode = _PaletteMode.jump;
        if (_hasCommandPrefix) {
          _queryController.text = _effectiveQuery;
        }
      } else {
        _manualMode = _PaletteMode.commands;
      }
    });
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
    final isLight = Theme.of(context).brightness == Brightness.light;
    final gutter = instrumentGutter(context);

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (BuildContext context, _) {
        final snapshot = widget.controller.snapshot;
        final mode = _effectiveMode;
        final query = _effectiveQuery;
        final isCommands = mode == _PaletteMode.commands;

        return InstrumentSheetFrame(
          maxHeightFactor: 0.9,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 8),
                child: TextField(
                  key: const ValueKey<String>('jump-search-field'),
                  controller: _queryController,
                  autofocus: true,
                  cursorColor: tokens.signalDone,
                  onChanged: (_) => setState(() {}),
                  style: AnywhereTypography.cardPrimary(tokens).copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                  ),
                  decoration: InputDecoration(
                    hintText: isCommands
                        ? 'Search commands...'
                        : 'Jump to a terminal...',
                    hintStyle: AnywhereTypography.microMeta(tokens).copyWith(
                      fontSize: 15,
                      color: tokens.fgMuted,
                    ),
                    filled: true,
                    fillColor:
                        isLight ? tokens.bgSurfaceRaised : tokens.bgSurface,
                    prefixIcon: ExcludeSemantics(
                      child: Icon(
                        isCommands
                            ? LucideIcons300.command
                            : LucideIcons300.search,
                        size: 17,
                        color: tokens.fgMuted,
                      ),
                    ),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (_queryController.text.isNotEmpty)
                          InstrumentIconButton(
                            icon: LucideIcons300.x,
                            tooltip: 'Clear search',
                            iconSize: 16,
                            onPressed: () {
                              _queryController.clear();
                              setState(() {});
                            },
                          ),
                        _ModeToggleButton(
                          key: const ValueKey<String>('palette-mode-toggle'),
                          isCommands: isCommands,
                          onTap: _toggleMode,
                        ),
                      ],
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: tokens.borderHairline,
                        width: 1,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: tokens.borderHairline,
                        width: 1,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: tokens.borderTopHighlight,
                        width: 1,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 6),
                child: Text(
                  isCommands ? 'Commands' : 'Matches',
                  style: AnywhereTypography.sectionKicker(tokens).copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Expanded(
                child: isCommands
                    ? _buildCommandList(
                        context,
                        snapshot,
                        query,
                        tokens,
                        gutter,
                      )
                    : _buildJumpList(context, snapshot, query, tokens, gutter),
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

    // Panes with tree-indented sub-agent helpers directly underneath
    for (final space in snapshot.spaces) {
      final spaceColor = AnywhereTokens.resolveSpaceColor(space.color);
      for (final tab in space.tabs) {
        for (final pane in tab.panes) {
          final inbox = inboxByPane[pane.id] ??
              (pane.qualifiedTerminal != null
                  ? inboxByTerminal[pane.qualifiedTerminal!]
                  : null);
          final paneName = pane.name ?? inbox?.program.name ?? tab.name;
          final displayTitle = (inbox != null && inbox.title.trim().isNotEmpty)
              ? inbox.title.trim()
              : paneName;
          final metaSubtitle = <String>[
            if (space.gitBranch != null && space.gitBranch!.trim().isNotEmpty)
              space.gitBranch!.trim()
            else
              tab.name,
            space.machineId,
          ].join(' · ');
          final status = pane.status ?? inbox?.status ?? tab.status ?? 'idle';
          final age = _formatRelativeAge(inbox?.sinceMs);

          final paneEntry = _JumpEntry(
            key: ValueKey<String>('jump-pane-${pane.id}'),
            kind: _JumpKind.pane,
            title: displayTitle,
            subtitle: metaSubtitle,
            spaceName: space.name,
            spaceColor: spaceColor,
            spaceEmoji: space.emoji,
            machineId: space.machineId,
            status: status,
            unread: inbox?.unread ?? false,
            relativeAge: age,
            indentLevel: 0,
            searchText:
                '$paneName $displayTitle ${space.name} ${tab.name} ${space.gitBranch ?? ''} ${space.machineId} ${pane.terminalAddr ?? ''}',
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
                  subtitle: sub.program.name,
                  spaceName: space.name,
                  spaceColor: spaceColor,
                  machineId: sub.machineId,
                  status: sub.status,
                  unread: sub.status == 'done',
                  agentTint: sub.program.tint,
                  relativeAge: age,
                  indentLevel: 1,
                  searchText:
                      '${sub.name} ${sub.program.name} subagent helper $paneName $displayTitle ${space.name} ${sub.machineId}',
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

          List<_JumpEntry> attachedChildren;
          if (query.isEmpty) {
            entries.add(paneEntry);
            attachedChildren = childEntries;
          } else {
            final paneScore = _fuzzyScore(paneEntry.searchText, query);
            final matchedChildren = childEntries
                .where((c) => _fuzzyScore(c.searchText, query) > 0)
                .toList(growable: false);
            if (paneScore > 0) {
              entries.add(paneEntry);
              attachedChildren =
                  matchedChildren.isNotEmpty ? matchedChildren : childEntries;
            } else if (matchedChildren.isNotEmpty) {
              attachedChildren = matchedChildren;
            } else {
              attachedChildren = const <_JumpEntry>[];
            }
          }

          for (var i = 0; i < attachedChildren.length; i++) {
            entries.add(
              attachedChildren[i].withTreePosition(
                isLastSibling: i == attachedChildren.length - 1,
              ),
            );
          }
        }
      }

      // Space entry
      final spaceEntry = _JumpEntry(
        key: ValueKey<String>('jump-space-${space.id}'),
        kind: _JumpKind.space,
        title: space.name,
        subtitle: <String>[
          if (space.gitBranch != null && space.gitBranch!.isNotEmpty)
            space.gitBranch!,
          space.machineId,
        ].join(' · '),
        spaceName: space.name,
        spaceColor: spaceColor,
        spaceEmoji: space.emoji,
        machineId: space.machineId,
        status: null,
        indentLevel: 0,
        searchText:
            '${space.name} ${space.folder} ${space.gitBranch ?? ''} ${space.machineId}',
        onTap: () async {
          final targetTab = space.tabs.isNotEmpty ? space.tabs.first : null;
          final targetPane = targetTab != null && targetTab.panes.isNotEmpty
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
            'No matching terminals, spaces, or helpers.',
            style: AnywhereTypography.cardSecondary(tokens),
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: entries.length,
      itemBuilder: (BuildContext context, int index) {
        final entry = entries[index];
        if (entry.kind == _JumpKind.subAgent) {
          return _buildSubAgentRow(context, entry, tokens, gutter);
        }
        return _buildParentRow(context, entry, tokens, gutter);
      },
    );
  }

  Widget _buildParentRow(
    BuildContext context,
    _JumpEntry entry,
    AnywhereTokens tokens,
    double gutter,
  ) {
    final isPane = entry.kind == _JumpKind.pane;
    final isMachine = entry.kind == _JumpKind.machine;

    return InkWell(
      key: entry.key,
      onTap: entry.onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 8),
          child: Row(
            children: <Widget>[
              if (isMachine)
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: tokens.bgSurface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: Center(
                    child: ExcludeSemantics(
                      child: Icon(
                        LucideIcons300.server,
                        size: 16,
                        color: entry.status == 'connected'
                            ? tokens.signalPositive
                            : tokens.fgMuted,
                      ),
                    ),
                  ),
                )
              else
                _SpaceLetterTile(
                  name: entry.spaceName,
                  color: entry.spaceColor ?? tokens.signalDone,
                  emoji: entry.spaceEmoji,
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (isPane)
                      Text.rich(
                        TextSpan(
                          children: <InlineSpan>[
                            TextSpan(
                              text: entry.spaceName,
                              style: AnywhereTypography.cardPrimary(tokens)
                                  .copyWith(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const TextSpan(text: '  '),
                            TextSpan(
                              text: entry.title,
                              style: AnywhereTypography.cardPrimary(tokens)
                                  .copyWith(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    else
                      Text(
                        entry.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AnywhereTypography.cardPrimary(tokens).copyWith(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    const SizedBox(height: 2),
                    Text(
                      entry.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AnywhereTypography.microMeta(tokens),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _buildTrailingStatus(entry, tokens),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSubAgentRow(
    BuildContext context,
    _JumpEntry entry,
    AnywhereTokens tokens,
    double gutter,
  ) {
    final agentColor = entry.agentTint
        ? const Color(0xFFE07A47)
        : tokens.signalDone;

    return Padding(
      padding: EdgeInsets.only(left: gutter + 16),
      child: InkWell(
        key: entry.key,
        onTap: entry.onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                width: 22,
                child: CustomPaint(
                  painter: _TreeBranchPainter(
                    color: tokens.borderHairline,
                    isLastSibling: entry.isLastSibling,
                  ),
                ),
              ),
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(2, 6, gutter, 6),
                    child: Row(
                      children: <Widget>[
                        ExcludeSemantics(
                          child: Icon(
                            LucideIcons300.bot,
                            size: 14,
                            color: agentColor,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                entry.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AnywhereTypography.cardPrimary(tokens)
                                    .copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                entry.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AnywhereTypography.microMeta(tokens)
                                    .copyWith(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        _buildTrailingStatus(entry, tokens),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTrailingStatus(_JumpEntry entry, AnywhereTokens tokens) {
    final status = entry.status;
    final age = entry.relativeAge;
    final isBlocked = status == 'blocked' || status == 'error';
    final isWorking = status == 'working';
    final isDone = status == 'done' || entry.unread;
    final isConnected = status == 'connected';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (isBlocked)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: tokens.signalNeedsYouBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'Needs you',
              style: TextStyle(
                fontFamily: AnywhereTypography.uiFontFamily,
                fontFamilyFallback: AnywhereTypography.uiFontFallback,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: tokens.signalNeedsYou,
              ),
            ),
          )
        else if (isWorking)
          InstrumentSpinner(size: 14, color: tokens.signalWorking)
        else if (isDone)
          InstrumentStatusDot(color: tokens.signalDone, size: 7)
        else if (isConnected)
          InstrumentStatusDot(color: tokens.signalPositive, size: 7)
        else if (entry.kind == _JumpKind.space)
          Text(
            'Space',
            style: AnywhereTypography.microMeta(tokens).copyWith(fontSize: 12),
          ),
        if (age != null && age.isNotEmpty) ...<Widget>[
          const SizedBox(width: 8),
          Text(
            age,
            style: AnywhereTypography.microMeta(tokens).copyWith(
              fontSize: 12.5,
              color: tokens.fgMuted,
            ),
          ),
        ],
      ],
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
            '${prefs.fontSize.toStringAsFixed(0)} → ${(prefs.fontSize + 1).clamp(9, 20).toStringAsFixed(0)} sp',
        shortcutHint: 'Ctrl +',
        icon: LucideIcons300.zoomIn,
        onRun: () => updateFontSize(prefs.fontSize + 1.0),
      ),
      _PaletteCommand(
        id: 'app.zoom_out',
        title: 'Zoom Out Terminal',
        subtitle:
            '${prefs.fontSize.toStringAsFixed(0)} → ${(prefs.fontSize - 1).clamp(9, 20).toStringAsFixed(0)} sp',
        shortcutHint: 'Ctrl -',
        icon: LucideIcons300.zoomOut,
        onRun: () => updateFontSize(prefs.fontSize - 1.0),
      ),
      _PaletteCommand(
        id: 'app.zoom_reset',
        title: 'Reset Terminal Zoom',
        subtitle: 'Reset font size to 12 sp',
        shortcutHint: 'Ctrl 0',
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
        subtitle: 'Appearance, Ghostty themes, font, key bar & dictation',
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

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: filtered.length,
      itemBuilder: (BuildContext context, int index) {
        final cmd = filtered[index];
        return InkWell(
          key: ValueKey<String>('cmd-${cmd.id}'),
          onTap: cmd.onRun,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 8),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: tokens.bgSurface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: tokens.borderHairline),
                    ),
                    child: Center(
                      child: ExcludeSemantics(
                        child: Icon(
                          cmd.icon,
                          size: 16,
                          color: tokens.signalDone,
                        ),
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
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AnywhereTypography.cardPrimary(tokens)
                              .copyWith(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          cmd.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AnywhereTypography.microMeta(tokens),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (cmd.shortcutHint != null)
                    Text(
                      cmd.shortcutHint!,
                      style: AnywhereTypography.terminalMono(
                        color: tokens.fgMuted,
                        fontSize: 11.5,
                      ),
                    )
                  else
                    ExcludeSemantics(
                      child: Icon(
                        LucideIcons300.chevronRight,
                        size: 15,
                        color: tokens.fgMuted,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ModeToggleButton extends StatelessWidget {
  const _ModeToggleButton({
    super.key,
    required this.isCommands,
    required this.onTap,
  });

  final bool isCommands;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Semantics(
      button: true,
      label: isCommands ? 'Switch to Jump' : 'Switch to Commands',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: isCommands
                    ? tokens.signalDone.withValues(alpha: 0.16)
                    : tokens.bgSurfaceRaised,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isCommands ? tokens.signalDone : tokens.borderHairline,
                ),
              ),
              child: Text(
                '>',
                style: AnywhereTypography.terminalMono(
                  color: isCommands ? tokens.signalDone : tokens.fgMuted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SpaceLetterTile extends StatelessWidget {
  const _SpaceLetterTile({
    required this.name,
    required this.color,
    this.emoji,
  });

  final String name;
  final Color color;
  final String? emoji;

  @override
  Widget build(BuildContext context) {
    final hasEmoji = emoji != null && emoji!.trim().isNotEmpty;
    final letter = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'S';
    return ExcludeSemantics(
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          hasEmoji ? emoji!.trim() : letter,
          style: TextStyle(
            fontFamily: AnywhereTypography.uiFontFamily,
            fontFamilyFallback: AnywhereTypography.uiFontFallback,
            fontSize: hasEmoji ? 15 : 15,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _TreeBranchPainter extends CustomPainter {
  const _TreeBranchPainter({
    required this.color,
    required this.isLastSibling,
  });

  final Color color;
  final bool isLastSibling;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    const x = 0.5;
    final midY = size.height / 2;
    canvas.drawLine(
      const Offset(x, 0),
      Offset(x, isLastSibling ? midY : size.height),
      paint,
    );
    canvas.drawLine(Offset(x, midY), Offset(size.width - 4, midY), paint);
  }

  @override
  bool shouldRepaint(covariant _TreeBranchPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.isLastSibling != isLastSibling;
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
    this.unread = false,
    this.agentTint = false,
    this.relativeAge,
    required this.indentLevel,
    this.isLastSibling = true,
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
  final bool unread;
  final bool agentTint;
  final String? relativeAge;
  final int indentLevel;
  final bool isLastSibling;
  final String searchText;
  final Future<void> Function() onTap;

  _JumpEntry withTreePosition({required bool isLastSibling}) {
    return _JumpEntry(
      key: key,
      kind: kind,
      title: title,
      subtitle: subtitle,
      spaceName: spaceName,
      spaceColor: spaceColor,
      spaceEmoji: spaceEmoji,
      machineId: machineId,
      status: status,
      unread: unread,
      agentTint: agentTint,
      relativeAge: relativeAge,
      indentLevel: indentLevel,
      isLastSibling: isLastSibling,
      searchText: searchText,
      onTap: onTap,
    );
  }
}

class _PaletteCommand {
  const _PaletteCommand({
    required this.id,
    required this.title,
    required this.subtitle,
    this.shortcutHint,
    required this.icon,
    required this.onRun,
  });

  final String id;
  final String title;
  final String subtitle;
  final String? shortcutHint;
  final IconData icon;
  final Future<void> Function() onRun;
}

String? _formatRelativeAge(BigInt? sinceMs) {
  if (sinceMs == null) return null;
  final ms = sinceMs.toInt();
  if (ms <= 0) return null;
  final diffSec =
      ((DateTime.now().millisecondsSinceEpoch - ms) / 1000).floor();
  if (diffSec < 60) return 'now';
  final mins = diffSec ~/ 60;
  if (mins < 60) return '${mins}m';
  final hours = mins ~/ 60;
  if (hours < 24) return '${hours}h';
  final days = hours ~/ 24;
  return '${days}d';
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
