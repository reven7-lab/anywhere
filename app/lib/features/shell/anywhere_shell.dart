import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/anywhere_router.dart';
import '../../core/snapshot_queries.dart';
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

/// Root responsive matte native shell supporting Compact Portrait (<720dp
/// docked Material 3 bottom nav + full-bleed Terminal) and Expanded Foldable /
/// Tablet (>=720dp toggleable 272dp left sidebar + right Terminal/Overview
/// canvas), plus Floating Capsule Alert Banner and Host Key / Auth modals.
class AnywhereShell extends StatefulWidget {
  const AnywhereShell({
    super.key,
    required this.controller,
  });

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
  String? _overviewSpaceId;
  String? _overviewTabId;
  bool _sidebarVisible = true;
  final Set<String> _expandedSpaceIds = <String>{};
  bool _didAutoExpand = false;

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
      _compactTab = _CompactTab.inbox;
      _expandedSpaceIds.clear();
      _didAutoExpand = false;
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
      _overviewOpen = false;
      _overviewFromTerminal = false;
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
                  final isEmpty = snapshot != null &&
                      snapshot.machines.isEmpty &&
                      snapshot.spaces.isEmpty;
                  if (!_didAutoExpand &&
                      snapshot != null &&
                      snapshot.spaces.isNotEmpty) {
                    _didAutoExpand = true;
                    final initialSpaceId =
                        resolveActivePane(snapshot)?.space.id ??
                            snapshot.spaces.first.id;
                    _expandedSpaceIds.add(initialSpaceId);
                  }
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
    final isLight = tokens.isLight;

    return Stack(
      children: <Widget>[
        // Subtle zenith atmospheric sheen (pure RadialGradient, zero BackdropFilter).
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.58),
                  radius: 0.95,
                  colors: <Color>[
                    tokens.accentButton.withValues(alpha: isLight ? 0.10 : 0.18),
                    tokens.bgCanvas.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Stack(
            children: <Widget>[
              Positioned(
                top: 6,
                right: 8,
                child: InstrumentIconButton(
                  icon: LucideIcons300.settings,
                  tooltip: 'Settings',
                  iconSize: 20,
                  filled: true,
                  visualSize: 40,
                  onPressed: () => unawaited(_router.openSettings(context)),
                ),
              ),
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 32,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 368),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        // Double-ringed precision obsidian emblem (inner 56x56 key preserved).
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            color: tokens.accentButton.withValues(
                              alpha: isLight ? 0.08 : 0.12,
                            ),
                            border: Border.all(
                              color: tokens.signalDone.withValues(
                                alpha: isLight ? 0.18 : 0.24,
                              ),
                              width: 1,
                            ),
                          ),
                          child: Container(
                            key: const Key('welcome-emblem'),
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              gradient: tokens.primaryButtonGradient(),
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.24),
                                width: 0.9,
                              ),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: tokens.accentButton.withValues(
                                    alpha: isLight ? 0.30 : 0.42,
                                  ),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              LucideIcons300.terminal,
                              size: 26,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        Text(
                          'anywhere',
                          style: AnywhereTypography.screenTitle(tokens)
                              .copyWith(fontSize: 30, letterSpacing: -0.9),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'See which agents need you, read what they did and answer them, over direct SSH.',
                          style: AnywhereTypography.cardSecondary(tokens)
                              .copyWith(fontSize: 14.5, height: 1.48),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            InstrumentBadge(
                              icon: LucideIcons300.shieldCheck,
                              label: 'Direct SSH · CA',
                              foreground: tokens.fgSecondary,
                              background: tokens.bgSurface,
                              borderColor: tokens.borderHairline,
                            ),
                            InstrumentBadge(
                              icon: LucideIcons300.cpu,
                              label: 'libghostty-vt',
                              foreground: tokens.fgSecondary,
                              background: tokens.bgSurface,
                              borderColor: tokens.borderHairline,
                            ),
                            InstrumentBadge(
                              icon: LucideIcons300.inbox,
                              label: 'Agent Inbox',
                              foreground: tokens.fgSecondary,
                              background: tokens.bgSurface,
                              borderColor: tokens.borderHairline,
                            ),
                          ],
                        ),
                        const SizedBox(height: 30),
                        Semantics(
                          button: true,
                          label: 'Connect a machine',
                          child: Container(
                            width: double.infinity,
                            height: 50,
                            decoration: BoxDecoration(
                              gradient: tokens.primaryButtonGradient(),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.20),
                                width: 0.8,
                              ),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: tokens.accentButton.withValues(
                                    alpha: isLight ? 0.24 : 0.34,
                                  ),
                                  blurRadius: 18,
                                  offset: const Offset(0, 7),
                                ),
                              ],
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  unawaited(_router.openMachines(context));
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: <Widget>[
                                      const ExcludeSemantics(
                                        child: Icon(
                                          LucideIcons300.plugZap,
                                          size: 17,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          'Connect a machine',
                                          style: AnywhereTypography.cardPrimary(
                                            tokens,
                                          ).copyWith(color: Colors.white),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Semantics(
                          button: true,
                          label: 'Try the demo',
                          child: Container(
                            width: double.infinity,
                            height: 50,
                            decoration: BoxDecoration(
                              gradient: tokens.surfaceGradient(),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: tokens.borderTopHighlight,
                                width: 1,
                              ),
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                hoverColor: tokens.bgSurfaceHover,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  unawaited(widget.controller.enableDemoMode());
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: <Widget>[
                                      ExcludeSemantics(
                                        child: Icon(
                                          LucideIcons300.sparkles,
                                          size: 16,
                                          color: tokens.signalDone,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          'Try the demo',
                                          style: AnywhereTypography.cardPrimary(
                                            tokens,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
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
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDemoModeBanner(BuildContext context, AnywhereTokens tokens) {
    return Container(
      key: const Key('demo-mode-banner'),
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.only(left: 16, right: 8),
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: Border(
          bottom: BorderSide(color: tokens.borderHairline, width: 1),
        ),
      ),
      child: Row(
        children: <Widget>[
          InstrumentStatusDot(color: tokens.signalPositive, size: 6.5),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Demo mode',
              style: AnywhereTypography.microMeta(tokens).copyWith(
                fontWeight: FontWeight.w600,
                color: tokens.fgSecondary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () async {
                HapticFeedback.selectionClick();
                _closeTerminal();
                await widget.controller.disableDemoMode();
              },
              borderRadius: BorderRadius.circular(999),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.signalDone.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: tokens.signalDone.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      'Exit demo',
                      style: AnywhereTypography.microMeta(tokens).copyWith(
                        fontSize: 12,
                        color: tokens.signalDone,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactLayout(
    BuildContext context,
    AnywhereTokens tokens,
    FfiAppSnapshot? snapshot,
  ) {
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

    final badgeCount = _inboxBadgeCount(snapshot);

    return Column(
      children: <Widget>[
        Expanded(
          child: SafeArea(
            bottom: false,
            child: Column(
              children: <Widget>[
                if (snapshot?.demoMode == true)
                  _buildDemoModeBanner(context, tokens),
                Expanded(
                  child: _overviewOpen
                      ? PaneOverviewView(
                          controller: widget.controller,
                          spaceId: _overviewSpaceId,
                          tabId: _overviewTabId,
                          compactMode: true,
                          onSelectPane: _openTerminal,
                          onClose: () => setState(() => _overviewOpen = false),
                        )
                      : _compactTab == _CompactTab.inbox
                          ? InboxView(
                              controller: widget.controller,
                              onOpenTerminal: _openTerminal,
                            )
                          : SpacesView(
                              controller: widget.controller,
                              onOpenTerminal: _openTerminal,
                              onOpenSpaceOverview: (space, {tabId}) =>
                                  _openSpaceOverview(
                                space,
                                tabId: tabId,
                                fromTerminal: false,
                              ),
                            ),
                ),
              ],
            ),
          ),
        ),
        _DockedBottomNavBar(
          key: const Key('bottom-nav-bar'),
          activeTab: _compactTab,
          inboxBadgeCount: badgeCount,
          onSelectTab: (tab) => setState(() {
            _compactTab = tab;
            _overviewOpen = false;
          }),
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
    final rightTerminalAddr = _openTerminalAddr ?? activePane?.pane.terminalAddr;
    final activeQualified = rightMachineId != null && rightTerminalAddr != null
        ? '$rightMachineId/$rightTerminalAddr'
        : null;

    return Row(
      children: <Widget>[
        if (_sidebarVisible)
          ExpandedSidebar(
            controller: widget.controller,
            expandedSpaceIds: _expandedSpaceIds,
            selectedOverviewSpaceId: _overviewOpen ? _overviewSpaceId : null,
            activeQualified: !_overviewOpen ? activeQualified : null,
            demoBanner: snapshot?.demoMode == true
                ? _buildDemoModeBanner(context, tokens)
                : null,
            onOpenJump: () => unawaited(_router.openJumpAndPalette(context)),
            onOpenNew: () => unawaited(_router.openNewMenu(context)),
            onToggleExpand: (spaceId) {
              setState(() {
                if (!_expandedSpaceIds.add(spaceId)) {
                  _expandedSpaceIds.remove(spaceId);
                }
              });
            },
            onSelectSpace: (space) {
              _openSpaceOverview(space, fromTerminal: false);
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
                            'Select a Space or Agent to inspect',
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

class _DockedBottomNavBar extends StatelessWidget {
  const _DockedBottomNavBar({
    super.key,
    required this.activeTab,
    required this.inboxBadgeCount,
    required this.onSelectTab,
  });

  final _CompactTab activeTab;
  final int inboxBadgeCount;
  final ValueChanged<_CompactTab> onSelectTab;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: Border(top: BorderSide(color: tokens.borderHairline, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 68,
          child: Row(
            children: <Widget>[
              Expanded(
                child: _navDestination(
                  context,
                  key: const Key('nav-tab-inbox'),
                  tokens: tokens,
                  icon: LucideIcons300.inbox,
                  label: 'Inbox',
                  selected: activeTab == _CompactTab.inbox,
                  badgeCount: inboxBadgeCount,
                  onTap: () => onSelectTab(_CompactTab.inbox),
                ),
              ),
              Expanded(
                child: _navDestination(
                  context,
                  key: const Key('nav-tab-spaces'),
                  tokens: tokens,
                  icon: LucideIcons300.layoutGrid,
                  label: 'Spaces',
                  selected: activeTab == _CompactTab.spaces,
                  badgeCount: 0,
                  onTap: () => onSelectTab(_CompactTab.spaces),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navDestination(
    BuildContext context, {
    required Key key,
    required AnywhereTokens tokens,
    required IconData icon,
    required String label,
    required bool selected,
    required int badgeCount,
    required VoidCallback onTap,
  }) {
    final fgColor = selected ? tokens.signalDone : tokens.fgMuted;
    return Semantics(
      button: true,
      selected: selected,
      label: badgeCount > 0 ? '$label, $badgeCount unread' : label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: key,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              AnimatedContainer(
                duration: AnywhereMotion.resolve(context, AnywhereMotion.fluent),
                curve: AnywhereMotion.enterCurve,
                width: 64,
                height: 32,
                decoration: BoxDecoration(
                  color: selected ? tokens.navIndicator : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  border: selected
                      ? Border.all(
                          color: tokens.signalDone.withValues(alpha: 0.28),
                          width: 1,
                        )
                      : null,
                ),
                child: Center(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Icon(icon, size: 20, color: fgColor, semanticLabel: ''),
                      if (badgeCount > 0)
                        Positioned(
                          top: -5,
                          right: -9,
                          child: Container(
                            constraints: const BoxConstraints(
                              minWidth: 16,
                              minHeight: 16,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: BoxDecoration(
                              color: tokens.badgeFill,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              badgeCount > 99 ? '99+' : '$badgeCount',
                              style: AnywhereTypography.microMeta(tokens)
                                  .copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: tokens.badgeForeground,
                                height: 1.0,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: AnywhereTypography.microMeta(tokens).copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: fgColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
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
