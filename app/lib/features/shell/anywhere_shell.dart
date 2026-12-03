import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/anywhere_router.dart';
import '../../core/snapshot_queries.dart';
import '../../l10n/l10n.dart';
import '../../terminal/terminal_screen.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import '../inbox/inbox_view.dart';
import '../machines/auth_prompt_dialog.dart';
import '../machines/host_key_prompt_dialog.dart';
import '../overview/pane_overview_view.dart';
import '../spaces/spaces_view.dart';
import 'expanded_sidebar.dart';
import 'floating_alert_banner.dart';

enum _CompactTab { inbox, spaces }

/// Root responsive shell. Compact (<720dp): a typographic `Inbox  Spaces`
/// switcher over two pages, a floating Jump pill, and full-bleed
/// Overview / Terminal. Expanded (>=720dp): toggleable sidebar beside the
/// Terminal or Overview. Also hosts the alert banner and Host Key / Auth modals.
class AnywhereShell extends StatefulWidget {
  const AnywhereShell({super.key, required this.controller});

  final AnywhereController controller;

  @override
  State<AnywhereShell> createState() => _AnywhereShellState();
}

class _AnywhereShellState extends State<AnywhereShell> {
  static const double _expandedBreakpoint = 720.0;

  late AnywhereRouter _router;
  _CompactTab _compactTab = _CompactTab.inbox;
  String? _openMachineId;
  String? _openTerminalAddr;
  bool _overviewOpen = false;
  bool _overviewFromTerminal = false;
  // Back from a terminal picked in a Space overview returns to that overview.
  bool _terminalFromOverview = false;
  String? _overviewSpaceId;
  String? _overviewTabId;
  bool _sidebarVisible = true;
  final PageController _pageController = PageController();

  AnywhereRouter _createRouter() {
    return AnywhereRouter(
      controller: widget.controller,
      onOpenTerminal: _openTerminal,
      onOpenActiveTerminal: _openActiveTerminal,
      onOpenSpaceOverview: (space, {tabId}) =>
          _openSpaceOverview(space, tabId: tabId, fromTerminal: false),
    );
  }

  @override
  void initState() {
    super.initState();
    _router = _createRouter();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _selectTab(_CompactTab tab) {
    HapticFeedback.selectionClick();
    setState(() {
      _compactTab = tab;
      _overviewOpen = false;
    });
    if (!_pageController.hasClients) return;
    final duration = AnywhereMotion.resolve(
      context,
      const Duration(milliseconds: 280),
    );
    if (duration == Duration.zero) {
      _pageController.jumpToPage(tab.index);
    } else {
      unawaited(
        _pageController.animateToPage(
          tab.index,
          duration: duration,
          curve: Curves.easeInOutCubic,
        ),
      );
    }
  }

  @override
  void didUpdateWidget(covariant AnywhereShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _router = _createRouter();
      _openMachineId = null;
      _openTerminalAddr = null;
      _overviewOpen = false;
      _overviewFromTerminal = false;
      _overviewSpaceId = null;
      _overviewTabId = null;
      _terminalFromOverview = false;
      _compactTab = _CompactTab.inbox;
    }
  }

  void _openActiveTerminal() {
    final active = resolveActivePane(widget.controller.snapshot);
    final addr = active?.pane.terminalAddr;
    if (active != null && addr != null) {
      _openTerminal(active.space.machineId, addr, active.pane.id);
    }
  }

  void _openTerminal(String machineId, String terminalAddr, String? paneId) {
    setState(() {
      _terminalFromOverview = _overviewOpen && !_overviewFromTerminal;
      _openMachineId = machineId;
      _openTerminalAddr = terminalAddr;
      _overviewOpen = false;
      _overviewFromTerminal = false;
    });
  }

  void _closeTerminal() {
    setState(() {
      _openMachineId = null;
      _openTerminalAddr = null;
      _overviewOpen = _terminalFromOverview;
      _overviewFromTerminal = false;
      _terminalFromOverview = false;
    });
  }

  void _openSpaceOverview(
    FfiSpaceSnapshot space, {
    String? tabId,
    bool fromTerminal = false,
  }) {
    setState(() {
      _overviewOpen = true;
      _overviewFromTerminal = fromTerminal;
      _overviewSpaceId = space.id;
      _overviewTabId = tabId ?? space.activeTab ?? space.tabs.firstOrNull?.id;
    });
  }

  void _openActiveOverviewFromTerminal() {
    final snapshot = widget.controller.snapshot;
    final ctx = (_openMachineId != null && _openTerminalAddr != null)
        ? resolvePaneByTerminal(snapshot, _openMachineId!, _openTerminalAddr!)
        : resolveActivePane(snapshot);
    setState(() {
      _overviewOpen = true;
      _overviewFromTerminal = true;
      _overviewSpaceId = ctx?.space.id;
      _overviewTabId = ctx?.tab.id;
    });
  }

  Future<void> _jumpToAlert(FfiAlertEvent alert) async {
    HapticFeedback.selectionClick();
    widget.controller.dismissAlert(alert);
    final resolved = resolvePaneByTerminal(
      widget.controller.snapshot,
      alert.machineId,
      alert.terminalAddr,
    );
    if (resolved != null) {
      await widget.controller.client.setActivePane(paneId: resolved.pane.id);
    } else {
      await widget.controller.showTerminal(
        alert.machineId,
        alert.terminalAddr,
        cols: 120,
        rows: 36,
      );
    }
    if (!mounted) return;
    _openTerminal(alert.machineId, alert.terminalAddr, resolved?.pane.id);
  }

  int _inboxBadgeCount(FfiAppSnapshot? snapshot) {
    if (snapshot == null) return 0;
    final inbox = snapshot.inboxPriority;
    final unreadDone = inbox.sections
        .expand((s) => s.items)
        .where((i) => i.unread && i.effectiveBucket != FfiInboxBucket.needsYou)
        .length;
    final unreadPinned = inbox.pinned
        .where((i) => i.unread && i.effectiveBucket != FfiInboxBucket.needsYou)
        .length;
    return inbox.needsYouCount + unreadDone + unreadPinned;
  }

  String _alertSpaceName(FfiAppSnapshot? snapshot, FfiAlertEvent alert) {
    final space = resolveSpaceById(snapshot, alert.spaceId);
    if (space != null) return space.name;
    final ctx = resolvePaneByTerminal(
      snapshot,
      alert.machineId,
      alert.terminalAddr,
    );
    return ctx?.space.name ?? alert.machineId;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final topSafe = MediaQuery.paddingOf(context).top;

    return AnywhereRouterScope(
      router: _router,
      child: PopScope(
        canPop: !_overviewOpen && _openTerminalAddr == null,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_overviewOpen) {
            setState(() => _overviewOpen = false);
          } else if (_openTerminalAddr != null) {
            _closeTerminal();
          }
        },
        child: Scaffold(
          backgroundColor: tokens.bgCanvas,
          body: Stack(
            children: <Widget>[
              ValueListenableBuilder<FfiAppSnapshot?>(
                valueListenable: widget.controller.snapshotListenable,
                builder: (context, snapshot, _) {
                  final isEmpty =
                      snapshot != null &&
                      snapshot.machines.isEmpty &&
                      snapshot.spaces.isEmpty;
                  if (isEmpty) {
                    return _buildOnboardingWelcome(context, tokens);
                  }
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth >= _expandedBreakpoint) {
                        return _buildExpandedLayout(context, tokens, snapshot);
                      }
                      return _buildCompactLayout(context, tokens, snapshot);
                    },
                  );
                },
              ),
              Positioned(
                top: topSafe + 8,
                left: 16,
                right: 16,
                child: ValueListenableBuilder<List<FfiAlertEvent>>(
                  valueListenable: widget.controller.alertsListenable,
                  builder: (context, alerts, _) {
                    final latestAlert = alerts.lastOrNull;
                    if (latestAlert == null) {
                      return const IgnorePointer(child: SizedBox.shrink());
                    }
                    return FloatingAlertBanner(
                      alert: latestAlert,
                      spaceName: _alertSpaceName(
                        widget.controller.snapshot,
                        latestAlert,
                      ),
                      onTap: () => unawaited(_jumpToAlert(latestAlert)),
                      onDismiss: () =>
                          widget.controller.dismissAlert(latestAlert),
                    );
                  },
                ),
              ),
              Positioned.fill(
                child: ListenableBuilder(
                  listenable: Listenable.merge(<Listenable>[
                    widget.controller.hostKeyPromptListenable,
                    widget.controller.authPromptListenable,
                  ]),
                  builder: (context, _) {
                    final hostKeyPrompt =
                        widget.controller.hostKeyPromptListenable.value;
                    if (hostKeyPrompt != null) {
                      return _PromptOverlayScrim(
                        child: HostKeyPromptDialog(
                          controller: widget.controller,
                          prompt: hostKeyPrompt,
                          popOnResolve: false,
                        ),
                      );
                    }
                    final authPrompt =
                        widget.controller.authPromptListenable.value;
                    if (authPrompt != null) {
                      return _PromptOverlayScrim(
                        child: AuthPromptDialog(
                          controller: widget.controller,
                          prompt: authPrompt,
                          popOnResolve: false,
                        ),
                      );
                    }
                    return const IgnorePointer(child: SizedBox.shrink());
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOnboardingWelcome(BuildContext context, AnywhereTokens tokens) {
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Container(
                              key: const Key('welcome-emblem'),
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: tokens.accentButton,
                                borderRadius: BorderRadius.circular(7),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                LucideIcons300.terminal,
                                size: 16,
                                color: tokens.onAccent,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'anywhere',
                              style: AnywhereTypography.terminalMono(
                                color: tokens.fgPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Spacer(),
                            InstrumentIconButton(
                              icon: LucideIcons300.settings,
                              tooltip: context.l10n.commonSettings,
                              iconColor: tokens.fgSecondary,
                              onPressed: () =>
                                  unawaited(_router.openSettings(context)),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Text(
                          context.l10n.shellWelcomeHeadline,
                          style: AnywhereTypography.screenTitle(tokens)
                              .copyWith(
                                fontSize: 36,
                                height: 1.12,
                                letterSpacing: -1.0,
                              ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          context.l10n.shellWelcomeBody,
                          style: AnywhereTypography.cardSecondary(tokens)
                              .copyWith(fontSize: 15, height: 1.5),
                        ),
                        const SizedBox(height: 40),
                        FilledButton.icon(
                          style: instrumentPrimaryButtonStyle(
                            context,
                            minimumSize: const Size.fromHeight(52),
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            unawaited(_router.openMachines(context));
                          },
                          icon: const Icon(LucideIcons300.plugZap, size: 18),
                          label: Text(context.l10n.shellConnectMachine),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            unawaited(widget.controller.enableDemoMode());
                          },
                          child: Text(context.l10n.shellTryDemo),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget? _buildDemoChip(FfiAppSnapshot? snapshot) {
    if (snapshot?.demoMode != true) return null;
    return DemoModeChip(
      onExit: () {
        _closeTerminal();
        setState(() => _overviewOpen = false);
        unawaited(widget.controller.disableDemoMode());
      },
    );
  }

  Widget _buildCompactLayout(
    BuildContext context,
    AnywhereTokens tokens,
    FfiAppSnapshot? snapshot,
  ) {
    final top = _buildCompactTopLayer();
    // The home pages stay mounted underneath so their page and scroll
    // positions survive a trip into a Space or Terminal.
    return Stack(
      children: <Widget>[
        Offstage(
          offstage: top != null,
          child: TickerMode(
            enabled: top == null,
            child: _buildCompactHome(context, tokens, snapshot),
          ),
        ),
        ?top,
      ],
    );
  }

  Widget? _buildCompactTopLayer() {
    if (_overviewOpen && _overviewFromTerminal) {
      return PaneOverviewView(
        controller: widget.controller,
        spaceId: _overviewSpaceId,
        tabId: _overviewTabId,
        compactMode: true,
        onSelectPane: _openTerminal,
        onClose: () => setState(() => _overviewOpen = false),
      );
    }

    if (_openMachineId != null && _openTerminalAddr != null) {
      return TerminalScreen(
        controller: widget.controller,
        machineId: _openMachineId!,
        terminalAddr: _openTerminalAddr!,
        compactMode: true,
        onBack: _closeTerminal,
        onOpenOverview: _openActiveOverviewFromTerminal,
        onSwitchTerminal: _openTerminal,
      );
    }

    if (_overviewOpen) {
      return SafeArea(
        bottom: false,
        child: PaneOverviewView(
          controller: widget.controller,
          spaceId: _overviewSpaceId,
          tabId: _overviewTabId,
          compactMode: true,
          onSelectPane: _openTerminal,
          onClose: () => setState(() => _overviewOpen = false),
        ),
      );
    }
    return null;
  }

  Widget _buildCompactHome(
    BuildContext context,
    AnywhereTokens tokens,
    FfiAppSnapshot? snapshot,
  ) {

    final sortMode = snapshot?.inbox.sortMode ?? FfiInboxSortMode.priority;
    final bottomSafe = MediaQuery.paddingOf(context).bottom;

    return Stack(
      children: <Widget>[
        SafeArea(
          bottom: false,
          child: Column(
            children: <Widget>[
              _CompactHeader(
                key: const Key('compact-header'),
                activeTab: _compactTab,
                inboxCount: _inboxBadgeCount(snapshot),
                demoChip: _buildDemoChip(snapshot),
                onSelectTab: _selectTab,
                actions: <Widget>[
                  if (_compactTab == _CompactTab.inbox)
                    InstrumentIconButton(
                      key: const Key('inbox-sort-toggle'),
                      icon: LucideIcons300.arrowUpDown,
                      tooltip: context.l10n.shellSortInbox,
                      iconSize: 19,
                      iconColor: tokens.fgSecondary,
                      active: sortMode == FfiInboxSortMode.groupedBySpace,
                      onPressed: () => unawaited(
                        widget.controller.client.setInboxSort(
                          mode: sortMode == FfiInboxSortMode.priority
                              ? FfiInboxSortMode.groupedBySpace
                              : FfiInboxSortMode.priority,
                        ),
                      ),
                    )
                  else
                    InstrumentIconButton(
                      icon: LucideIcons300.plus,
                      tooltip: context.l10n.commonNew,
                      iconSize: 20,
                      iconColor: tokens.fgSecondary,
                      onPressed: () => unawaited(_router.openNewMenu(context)),
                    ),
                  InstrumentIconButton(
                    icon: LucideIcons300.settings,
                    tooltip: context.l10n.commonSettings,
                    iconSize: 19,
                    iconColor: tokens.fgSecondary,
                    onPressed: () => unawaited(_router.openSettings(context)),
                  ),
                ],
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  // Rows already own horizontal swipes (pin / interrupt), so
                  // pages change only from the header.
                  physics: const NeverScrollableScrollPhysics(),
                  onPageChanged: (index) =>
                      setState(() => _compactTab = _CompactTab.values[index]),
                  children: <Widget>[
                    InboxView(
                      controller: widget.controller,
                      onOpenTerminal: _openTerminal,
                    ),
                    SpacesView(
                      controller: widget.controller,
                      onOpenTerminal: _openTerminal,
                      onOpenSpaceOverview: (space, {tabId}) =>
                          _openSpaceOverview(
                            space,
                            tabId: tabId,
                            fromTerminal: false,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: bottomSafe + 12,
          child: _JumpPill(
            onTap: () => unawaited(_router.openJumpAndPalette(context)),
          ),
        ),
      ],
    );
  }

  Widget _buildExpandedLayout(
    BuildContext context,
    AnywhereTokens tokens,
    FfiAppSnapshot? snapshot,
  ) {
    final activePane = resolveActivePane(snapshot);
    final rightMachineId = _openMachineId ?? activePane?.space.machineId;
    final rightTerminalAddr =
        _openTerminalAddr ?? activePane?.pane.terminalAddr;
    final activeQualified = rightMachineId != null && rightTerminalAddr != null
        ? '$rightMachineId/$rightTerminalAddr'
        : null;

    return Row(
      children: <Widget>[
        if (_sidebarVisible)
          ExpandedSidebar(
            controller: widget.controller,
            selectedOverviewSpaceId: _overviewOpen ? _overviewSpaceId : null,
            activeQualified: !_overviewOpen ? activeQualified : null,
            demoChip: _buildDemoChip(snapshot),
            onOpenJump: () => unawaited(_router.openJumpAndPalette(context)),
            onOpenNew: () => unawaited(_router.openNewMenu(context)),
            onSelectSpace: (space) {
              _openSpaceOverview(space, fromTerminal: false);
            },
            onSelectTab: (space, tab) {
              _openSpaceOverview(space, tabId: tab.id, fromTerminal: false);
            },
            onSelectPane: (space, pane) async {
              await widget.controller.client.setActivePane(paneId: pane.id);
              if (pane.terminalAddr != null) {
                _openTerminal(space.machineId, pane.terminalAddr!, pane.id);
              }
            },
            onSelectInboxItem: (item) async {
              if (item.unread) {
                await widget.controller.client.markSeen(
                  qualifiedTerminal: item.qualifiedTerminal,
                );
              }
              await widget.controller.client.setActivePane(paneId: item.paneId);
              _openTerminal(item.machineId, item.terminalAddr, item.paneId);
            },
            onOpenSettings: () => unawaited(_router.openSettings(context)),
            onOpenMachines: () => unawaited(_router.openMachines(context)),
          ),
        Expanded(
          child: _overviewOpen
              ? PaneOverviewView(
                  controller: widget.controller,
                  spaceId: _overviewSpaceId,
                  tabId: _overviewTabId,
                  compactMode: false,
                  onToggleSidebar: () =>
                      setState(() => _sidebarVisible = !_sidebarVisible),
                  onSelectPane: _openTerminal,
                  onClose: () => setState(() => _overviewOpen = false),
                )
              : (rightMachineId != null && rightTerminalAddr != null)
              ? TerminalScreen(
                  controller: widget.controller,
                  machineId: rightMachineId,
                  terminalAddr: rightTerminalAddr,
                  compactMode: false,
                  sidebarVisible: _sidebarVisible,
                  onToggleSidebar: () =>
                      setState(() => _sidebarVisible = !_sidebarVisible),
                  onOpenOverview: _openActiveOverviewFromTerminal,
                  onSwitchTerminal: _openTerminal,
                )
              : Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        LucideIcons300.terminal,
                        size: 30,
                        color: tokens.fgMuted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        context.l10n.shellSelectToInspect,
                        style: AnywhereTypography.cardSecondary(tokens),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// Large typographic page switcher: the two destinations are the title.
class _CompactHeader extends StatelessWidget {
  const _CompactHeader({
    super.key,
    required this.activeTab,
    required this.inboxCount,
    required this.onSelectTab,
    required this.actions,
    this.demoChip,
  });

  final _CompactTab activeTab;
  final int inboxCount;
  final ValueChanged<_CompactTab> onSelectTab;
  final List<Widget> actions;
  final Widget? demoChip;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 8, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                // Both destinations must stay visible, so the pair shrinks
                // rather than scrolls on narrow screens or large text.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: <Widget>[
                      _SwitcherWord(
                        key: const Key('nav-tab-inbox'),
                        label: context.l10n.navInbox,
                        selected: activeTab == _CompactTab.inbox,
                        count: inboxCount,
                        onTap: () => onSelectTab(_CompactTab.inbox),
                      ),
                      const SizedBox(width: 18),
                      _SwitcherWord(
                        key: const Key('nav-tab-spaces'),
                        label: context.l10n.navSpaces,
                        selected: activeTab == _CompactTab.spaces,
                        count: 0,
                        onTap: () => onSelectTab(_CompactTab.spaces),
                      ),
                    ],
                  ),
                ),
              ),
              ...actions,
            ],
          ),
          if (demoChip != null)
            Transform.translate(
              offset: const Offset(-12, -10),
              child: Row(children: <Widget>[demoChip!]),
            ),
          Divider(height: 1, endIndent: 12, color: tokens.borderHairline),
        ],
      ),
    );
  }
}

class _SwitcherWord extends StatelessWidget {
  const _SwitcherWord({
    super.key,
    required this.label,
    required this.selected,
    required this.count,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: count > 0 ? context.l10n.shellUnread(label, count) : label,
      excludeSemantics: false,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: ExcludeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                AnimatedDefaultTextStyle(
                  duration: AnywhereMotion.resolve(
                    context,
                    const Duration(milliseconds: 280),
                  ),
                  curve: Curves.easeInOutCubic,
                  style: AnywhereTypography.screenTitle(tokens).copyWith(
                    color: selected ? tokens.fgPrimary : tokens.fgMuted,
                  ),
                  child: Text(label),
                ),
                if (count > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 6, bottom: 14),
                    child: AttentionCountPill(count: count),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating search pill docked at thumb height; opens Jump & Command palette.
class _JumpPill extends StatelessWidget {
  const _JumpPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Semantics(
      button: true,
      label: context.l10n.shellJumpAndSearch,
      child: Tooltip(
        message: context.l10n.shellJumpAndSearch,
        child: HerdrMattePill(
          key: const Key('jump-pill'),
          backgroundColor: tokens.bgSurfaceRaised,
          borderColor: tokens.borderTopHighlight,
          elevated: true,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                onTap();
              },
              child: SizedBox(
                height: 52,
                child: ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          LucideIcons300.search,
                          size: 18,
                          color: tokens.fgSecondary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            context.l10n.shellJumpHint,
                            style: AnywhereTypography.cardPrimary(tokens)
                                .copyWith(color: tokens.fgMuted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: tokens.borderTopHighlight,
                            ),
                          ),
                          child: Text(
                            '>',
                            style: AnywhereTypography.microMeta(tokens)
                                .copyWith(color: tokens.fgSecondary),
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
      ),
    );
  }
}

class _PromptOverlayScrim extends StatelessWidget {
  const _PromptOverlayScrim({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return ColoredBox(
      color: tokens.bgCanvas.withValues(alpha: 0.72),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: child,
          ),
        ),
      ),
    );
  }
}
