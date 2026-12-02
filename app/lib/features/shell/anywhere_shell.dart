import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/app_routes.dart';
import '../../terminal/terminal_screen.dart';
import '../../theme/anywhere_theme.dart';
import '../inbox/inbox_view.dart';
import '../overview/pane_overview_view.dart';
import '../spaces/spaces_view.dart';
import 'instrument_widgets.dart';

enum _CompactTab { inbox, spaces }

/// Root responsive matte native shell supporting Compact Portrait (<720dp
/// docked Material 3 bottom nav + full-bleed Terminal) and Expanded Foldable /
/// Tablet (>=720dp toggleable 272dp left sidebar + right Terminal/Overview
/// canvas), plus Floating Capsule Alert Banner and Host Key / Auth modals.
class AnywhereShell extends StatefulWidget {
  const AnywhereShell({
    super.key,
    required this.controller,
    this.delegates = const AnywhereExtendedDelegates(),
  });

  final AnywhereController controller;
  final AnywhereExtendedDelegates delegates;

  @override
  State<AnywhereShell> createState() => AnywhereShellState();
}

class AnywhereShellState extends State<AnywhereShell> {
  static const double _expandedBreakpoint = 720.0;
  static const double _sidebarWidth = 272.0;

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

  @override
  void didUpdateWidget(covariant AnywhereShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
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

  /// Opens the currently active pane's terminal in compact full-bleed mode.
  void openActiveTerminal() {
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
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final tokens = AnywhereTokens.of(context);
        final snapshot = widget.controller.snapshot;
        final isEmpty = snapshot != null &&
            snapshot.machines.isEmpty &&
            snapshot.spaces.isEmpty;
        final latestAlert = widget.controller.pendingAlerts.lastOrNull;
        final hostKeyPrompt = widget.controller.currentHostKeyPrompt;
        final authPrompt = widget.controller.currentAuthPrompt;
        final topSafe = MediaQuery.paddingOf(context).top;

        if (!_didAutoExpand && snapshot != null && snapshot.spaces.isNotEmpty) {
          _didAutoExpand = true;
          final initialSpaceId =
              resolveActivePane(snapshot)?.space.id ?? snapshot.spaces.first.id;
          _expandedSpaceIds.add(initialSpaceId);
        }

        return PopScope(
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
                if (isEmpty)
                  _buildOnboardingWelcome(context, tokens)
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth >= _expandedBreakpoint) {
                        return _buildExpandedLayout(context, tokens, snapshot);
                      }
                      return _buildCompactLayout(context, tokens, snapshot);
                    },
                  ),
                if (latestAlert != null)
                  Positioned(
                    top: topSafe + 8,
                    left: 16,
                    right: 16,
                    child: _FloatingAlertBanner(
                      alert: latestAlert,
                      spaceName: _alertSpaceName(snapshot, latestAlert),
                      onTap: () => unawaited(_jumpToAlert(latestAlert)),
                      onDismiss: () =>
                          widget.controller.dismissAlert(latestAlert),
                    ),
                  ),
                if (hostKeyPrompt != null)
                  _PromptOverlayScrim(
                    child: widget.delegates.buildHostKeyPromptModal
                            ?.call(context, hostKeyPrompt) ??
                        _FallbackHostKeyModal(
                          prompt: hostKeyPrompt,
                          onDecision: (decision) => unawaited(
                            widget.controller.resolveHostKeyPrompt(
                              hostKeyPrompt.requestId,
                              decision,
                            ),
                          ),
                        ),
                  )
                else if (authPrompt != null)
                  _PromptOverlayScrim(
                    child: widget.delegates.buildAuthPromptModal
                            ?.call(context, authPrompt) ??
                        _FallbackAuthModal(
                          prompt: authPrompt,
                          onSubmit: (response) => unawaited(
                            widget.controller.resolveAuthPrompt(
                              authPrompt.requestId,
                              response,
                            ),
                          ),
                        ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildOnboardingWelcome(BuildContext context, AnywhereTokens tokens) {
    final onPrimary = Theme.of(context).colorScheme.onPrimary;

    return SafeArea(
      child: Stack(
        children: <Widget>[
          Positioned(
            top: 6,
            right: 8,
            child: InstrumentIconButton(
              icon: LucideIcons300.settings,
              tooltip: 'Settings',
              iconSize: 21,
              onPressed: () => unawaited(
                widget.delegates.openSettings?.call(context) ??
                    Future<void>.value(),
              ),
            ),
          ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      key: const Key('welcome-emblem'),
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: tokens.bgSurface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: tokens.borderHairline,
                          width: 1,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        LucideIcons300.terminal,
                        size: 26,
                        color: tokens.signalDone,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'anywhere',
                      style: AnywhereTypography.screenTitle(tokens),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'See which agents need you, read what they did and answer them, over direct SSH.',
                      style: AnywhereTypography.cardSecondary(tokens).copyWith(
                        fontSize: 14.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),
                    Semantics(
                      button: true,
                      label: 'Connect a machine',
                      child: SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: Material(
                          color: tokens.signalDone,
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              unawaited(
                                widget.delegates.openMachines?.call(context) ??
                                    Future<void>.value(),
                              );
                            },
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Text(
                                  'Connect a machine',
                                  style: AnywhereTypography.cardPrimary(tokens)
                                      .copyWith(color: onPrimary),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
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
                      child: SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: Material(
                          color: tokens.bgSurface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: tokens.borderHairline,
                              width: 1,
                            ),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            hoverColor: tokens.bgSurfaceHover,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              unawaited(widget.controller.enableDemoMode());
                            },
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Text(
                                  'Try the demo',
                                  style: AnywhereTypography.cardPrimary(tokens),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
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
          Expanded(
            child: Text(
              'Demo mode',
              style: AnywhereTypography.microMeta(tokens).copyWith(
                fontWeight: FontWeight.w500,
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
              borderRadius: BorderRadius.circular(8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      'Exit demo',
                      style: AnywhereTypography.microMeta(tokens).copyWith(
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
        delegates: widget.delegates,
        onSelectPane: _openTerminal,
        onClose: () => setState(() => _overviewOpen = false),
      );
    }

    if (_openMachineId != null && _openTerminalAddr != null) {
      return TerminalScreen(
        controller: widget.controller,
        machineId: _openMachineId!,
        terminalAddr: _openTerminalAddr!,
        delegates: widget.delegates,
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
                          delegates: widget.delegates,
                          onSelectPane: _openTerminal,
                          onClose: () => setState(() => _overviewOpen = false),
                        )
                      : _compactTab == _CompactTab.inbox
                          ? InboxView(
                              controller: widget.controller,
                              delegates: widget.delegates,
                              onOpenTerminal: _openTerminal,
                            )
                          : SpacesView(
                              controller: widget.controller,
                              delegates: widget.delegates,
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
          SizedBox(
            key: const Key('expanded-left-rail'),
            width: _sidebarWidth,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.bgSidebar,
                border: Border(
                  right: BorderSide(color: tokens.borderHairline, width: 1),
                ),
              ),
              child: SafeArea(
                right: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (snapshot?.demoMode == true)
                      _buildDemoModeBanner(context, tokens),
                    // Brand header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: tokens.bgSurfaceRaised,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              LucideIcons300.terminal,
                              size: 14,
                              color: tokens.signalDone,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'anywhere',
                              style: AnywhereTypography.cardPrimary(tokens)
                                  .copyWith(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Recessed search trigger
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                      child: Semantics(
                        button: true,
                        label: 'Jump and search',
                        child: Tooltip(
                          message: 'Jump and search',
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => unawaited(
                                widget.delegates.openJumpAndPalette
                                        ?.call(context) ??
                                    Future<void>.value(),
                              ),
                              borderRadius: BorderRadius.circular(10),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                child: Center(
                                  child: Container(
                                    height: 40,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tokens.bgSurface,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: tokens.borderHairline,
                                      ),
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        Icon(
                                          LucideIcons300.search,
                                          size: 15,
                                          color: tokens.fgMuted,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Jump to a terminal...',
                                            style: AnywhereTypography.microMeta(
                                              tokens,
                                            ).copyWith(fontSize: 13),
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
                        ),
                      ),
                    ),
                    // Upper half: Expandable Spaces tree
                    Expanded(
                      flex: 5,
                      child: _ExpandedSpacesZone(
                        controller: widget.controller,
                        expandedSpaceIds: _expandedSpaceIds,
                        selectedOverviewSpaceId:
                            _overviewOpen ? _overviewSpaceId : null,
                        activeQualified: !_overviewOpen ? activeQualified : null,
                        onOpenNew: () => unawaited(
                          widget.delegates.openNewMenu?.call(context) ??
                              Future<void>.value(),
                        ),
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
                          await widget.controller.client.setActivePane(
                            paneId: pane.id,
                          );
                          if (pane.terminalAddr != null) {
                            _openTerminal(
                              space.machineId,
                              pane.terminalAddr!,
                              pane.id,
                            );
                          }
                        },
                      ),
                    ),
                    Divider(height: 1, color: tokens.borderHairline),
                    // Lower half: Inbox list
                    Expanded(
                      flex: 5,
                      child: _ExpandedInboxZone(
                        controller: widget.controller,
                        activeQualified: !_overviewOpen ? activeQualified : null,
                        onSelectItem: (item) async {
                          if (item.unread) {
                            await widget.controller.client.markSeen(
                              qualifiedTerminal: item.qualifiedTerminal,
                            );
                          }
                          await widget.controller.client.setActivePane(
                            paneId: item.paneId,
                          );
                          _openTerminal(
                            item.machineId,
                            item.terminalAddr,
                            item.paneId,
                          );
                        },
                      ),
                    ),
                    // Flat footer rows: Settings & Add machine
                    Container(
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: tokens.borderHairline,
                            width: 1,
                          ),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          _SidebarFooterRow(
                            icon: LucideIcons300.settings,
                            label: 'Settings',
                            onTap: () => unawaited(
                              widget.delegates.openSettings?.call(context) ??
                                  Future<void>.value(),
                            ),
                          ),
                          _SidebarFooterRow(
                            icon: LucideIcons300.plus,
                            label: 'Add machine',
                            onTap: () => unawaited(
                              widget.delegates.openMachines?.call(context) ??
                                  Future<void>.value(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          child: _overviewOpen
              ? PaneOverviewView(
                  controller: widget.controller,
                  spaceId: _overviewSpaceId,
                  tabId: _overviewTabId,
                  compactMode: false,
                  delegates: widget.delegates,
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
                      delegates: widget.delegates,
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
    final isLight = Theme.of(context).brightness == Brightness.light;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: isLight
            ? Border(top: BorderSide(color: tokens.borderHairline, width: 1))
            : null,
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

class _ExpandedSpacesZone extends StatelessWidget {
  const _ExpandedSpacesZone({
    required this.controller,
    required this.expandedSpaceIds,
    required this.selectedOverviewSpaceId,
    required this.activeQualified,
    required this.onOpenNew,
    required this.onToggleExpand,
    required this.onSelectSpace,
    required this.onSelectPane,
  });

  final AnywhereController controller;
  final Set<String> expandedSpaceIds;
  final String? selectedOverviewSpaceId;
  final String? activeQualified;
  final VoidCallback onOpenNew;
  final ValueChanged<String> onToggleExpand;
  final ValueChanged<FfiSpaceSnapshot> onSelectSpace;
  final Future<void> Function(FfiSpaceSnapshot space, FfiPaneSnapshot pane)
      onSelectPane;

  int _attentionCount(FfiSpaceSnapshot space) {
    var count = 0;
    for (final tab in space.tabs) {
      for (final pane in tab.panes) {
        if (paneNeedsAttention(pane)) count++;
      }
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final spaces = controller.snapshot?.spaces ?? const <FfiSpaceSnapshot>[];
    final byMachine = <String, List<FfiSpaceSnapshot>>{};
    for (final s in spaces) {
      byMachine.putIfAbsent(s.machineId, () => <FfiSpaceSnapshot>[]).add(s);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 4, 2),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Spaces',
                  style: AnywhereTypography.sectionKicker(tokens),
                ),
              ),
              InstrumentIconButton(
                icon: LucideIcons300.plus,
                tooltip: 'New',
                iconSize: 16,
                iconColor: tokens.fgMuted,
                onPressed: onOpenNew,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            children: <Widget>[
              for (final entry in byMachine.entries) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        LucideIcons300.monitor,
                        size: 12,
                        color: tokens.fgMuted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          entry.key,
                          style: AnywhereTypography.microMeta(tokens)
                              .copyWith(fontSize: 12),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                for (final space in entry.value)
                  _buildSpaceBranch(context, tokens, space),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSpaceBranch(
    BuildContext context,
    AnywhereTokens tokens,
    FfiSpaceSnapshot space,
  ) {
    final expanded = expandedSpaceIds.contains(space.id);
    final selected = selectedOverviewSpaceId == space.id;
    final attention = _attentionCount(space);
    final working = space.tabs.any(
      (t) => t.panes.any((p) => p.status == 'working'),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Material(
          color: selected ? tokens.bgSurfaceRaised : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: () => onSelectSpace(space),
            borderRadius: BorderRadius.circular(10),
            hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                child: Row(
                  children: <Widget>[
                    SpaceIdentityTile(
                      name: space.name,
                      color: space.color,
                      emoji: space.emoji,
                      size: 28,
                      radius: 7,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        space.name,
                        style: AnywhereTypography.cardPrimary(tokens)
                            .copyWith(fontSize: 14),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onToggleExpand(space.id),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          expanded
                              ? LucideIcons300.chevronUp
                              : LucideIcons300.chevronDown,
                          size: 14,
                          color: tokens.fgMuted,
                        ),
                      ),
                    ),
                    if (attention > 0) ...<Widget>[
                      const SizedBox(width: 4),
                      AttentionCountPill(count: attention),
                    ] else if (working) ...<Widget>[
                      const SizedBox(width: 4),
                      WorkingArcSpinner(size: 13, color: tokens.signalWorking),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        if (expanded)
          for (final tab in space.tabs) ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 6, 8, 4),
              child: Text(
                tab.name,
                style: AnywhereTypography.microMeta(tokens)
                    .copyWith(fontSize: 11.5),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            for (final pane in tab.panes)
              _buildSidebarPaneRow(tokens, space, pane),
          ],
      ],
    );
  }

  Widget _buildSidebarPaneRow(
    AnywhereTokens tokens,
    FfiSpaceSnapshot space,
    FfiPaneSnapshot pane,
  ) {
    final qualified = pane.qualifiedTerminal ??
        (pane.terminalAddr != null
            ? '${space.machineId}/${pane.terminalAddr}'
            : null);
    final selected = qualified != null && qualified == activeQualified;
    final bucket = StatusGlyph.bucketForStatus(pane.status);
    final shell = isShellPaneName(pane.name);

    return Padding(
      padding: const EdgeInsets.only(left: 14, bottom: 2),
      child: Material(
        color: selected ? tokens.bgSurfaceRaised : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () => unawaited(onSelectPane(space, pane)),
          borderRadius: BorderRadius.circular(10),
          hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.6),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: <Widget>[
                  Icon(
                    shell ? LucideIcons300.squareTerminal : LucideIcons300.bot,
                    size: 14,
                    color:
                        shell ? tokens.fgSecondary : const Color(0xFFE07A47),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      pane.name ?? pane.terminalAddr ?? pane.id,
                      style: AnywhereTypography.cardPrimary(tokens).copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (bucket == FfiInboxBucket.needsYou) ...<Widget>[
                    const SizedBox(width: 6),
                    const NeedsYouPill(compact: true),
                  ] else if (bucket == FfiInboxBucket.working) ...<Widget>[
                    const SizedBox(width: 6),
                    WorkingArcSpinner(size: 13, color: tokens.signalWorking),
                  ] else if (bucket == FfiInboxBucket.done) ...<Widget>[
                    const SizedBox(width: 6),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: tokens.signalDone,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpandedInboxZone extends StatelessWidget {
  const _ExpandedInboxZone({
    required this.controller,
    required this.activeQualified,
    required this.onSelectItem,
  });

  final AnywhereController controller;
  final String? activeQualified;
  final Future<void> Function(FfiInboxItem item) onSelectItem;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final snapshot = controller.snapshot;
    final inbox = snapshot?.inboxPriority;
    final spacesById = <String, FfiSpaceSnapshot>{
      for (final s in snapshot?.spaces ?? const <FfiSpaceSnapshot>[]) s.id: s,
    };
    final items = <FfiInboxItem>[
      ...?inbox?.pinned,
      if (inbox != null)
        for (final sec in inbox.sections) ...sec.items,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Text('Inbox', style: AnywhereTypography.sectionKicker(tokens)),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final space = spacesById[item.spaceId];
              final selected = item.qualifiedTerminal == activeQualified;
              return Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Material(
                  color: selected ? tokens.bgSurfaceRaised : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    onTap: () => unawaited(onSelectItem(item)),
                    borderRadius: BorderRadius.circular(10),
                    hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.6),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 7,
                        ),
                        child: Row(
                          children: <Widget>[
                            SpaceIdentityTile(
                              name: space?.name ?? item.spaceName,
                              color: space?.color ??
                                  const FfiSpaceColor(
                                    preset: FfiSpaceColorPreset.indigo,
                                  ),
                              emoji: space?.emoji,
                              size: 28,
                              radius: 7,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Text(
                                    item.title,
                                    style: AnywhereTypography.cardPrimary(
                                      tokens,
                                    ).copyWith(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    item.spaceName,
                                    style: AnywhereTypography.microMeta(tokens)
                                        .copyWith(fontSize: 11.5),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (item.effectiveBucket ==
                                FfiInboxBucket.needsYou)
                              const NeedsYouPill(compact: true)
                            else if (item.effectiveBucket ==
                                    FfiInboxBucket.done &&
                                item.unread)
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: tokens.signalDone,
                                  shape: BoxShape.circle,
                                ),
                              )
                            else if (item.effectiveBucket ==
                                FfiInboxBucket.working)
                              WorkingArcSpinner(
                                size: 13,
                                color: tokens.signalWorking,
                              )
                            else
                              Text(
                                formatRelativeAge(item.sinceMs),
                                style: AnywhereTypography.microMeta(tokens)
                                    .copyWith(fontSize: 11.5),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SidebarFooterRow extends StatelessWidget {
  const _SidebarFooterRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        hoverColor: tokens.bgSurfaceHover,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: <Widget>[
                Icon(icon, size: 17, color: tokens.fgSecondary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: AnywhereTypography.cardPrimary(tokens).copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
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
    );
  }
}

class _FloatingAlertBanner extends StatefulWidget {
  const _FloatingAlertBanner({
    required this.alert,
    required this.spaceName,
    required this.onTap,
    required this.onDismiss,
  });

  final FfiAlertEvent alert;
  final String spaceName;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  State<_FloatingAlertBanner> createState() => _FloatingAlertBannerState();
}

class _FloatingAlertBannerState extends State<_FloatingAlertBanner> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(() {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isBlocked = widget.alert.kind == FfiAlertKind.blocked;
    final tailColor = isBlocked ? tokens.signalNeedsYou : tokens.signalDone;
    final tailText = isBlocked ? 'needs you' : 'done';
    final duration = AnywhereMotion.resolve(context, AnywhereMotion.banner);

    return AnimatedSlide(
      duration: duration,
      curve: AnywhereMotion.enterCurve,
      offset: _visible || duration == Duration.zero
          ? Offset.zero
          : const Offset(0, -0.35),
      child: AnimatedOpacity(
        duration: duration,
        opacity: _visible || duration == Duration.zero ? 1.0 : 0.0,
        child: Dismissible(
          key: ValueKey<String>(
            'alert-${widget.alert.qualifiedTerminal}-${widget.alert.timestampMs}',
          ),
          onDismissed: (_) => widget.onDismiss(),
          child: GlassPillContainer(
            borderRadius: BorderRadius.circular(999),
            backgroundColor: tokens.bgSurfaceRaised,
            borderColor: tokens.borderTopHighlight,
            elevated: true,
            padding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: const Key('floating-alert-banner'),
                onTap: widget.onTap,
                borderRadius: BorderRadius.circular(999),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        LucideIcons300.bell,
                        size: 18,
                        color: tokens.signalDone,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: <InlineSpan>[
                              TextSpan(
                                text:
                                    '${widget.spaceName} · ${widget.alert.title} ',
                                style: AnywhereTypography.cardPrimary(tokens)
                                    .copyWith(fontSize: 14),
                              ),
                              TextSpan(
                                text: tailText,
                                style: AnywhereTypography.cardPrimary(tokens)
                                    .copyWith(
                                  fontSize: 14,
                                  color: tailColor,
                                ),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      InstrumentIconButton(
                        icon: LucideIcons300.x,
                        tooltip: 'Dismiss alert',
                        onPressed: widget.onDismiss,
                        iconSize: 15,
                        iconColor: tokens.fgMuted,
                      ),
                    ],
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
    return Positioned.fill(
      child: ColoredBox(
        color: tokens.bgCanvas.withValues(alpha: 0.72),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FallbackHostKeyModal extends StatelessWidget {
  const _FallbackHostKeyModal({
    required this.prompt,
    required this.onDecision,
  });

  final FfiHostKeyPrompt prompt;
  final ValueChanged<FfiHostKeyDecision> onDecision;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isDanger = prompt.failureReason == FfiHostKeyFailureReason.keyChanged ||
        prompt.failureReason == FfiHostKeyFailureReason.revoked;
    return Material(
      color: tokens.bgSurface,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDanger ? tokens.signalDanger : tokens.borderHairline,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  LucideIcons300.shieldAlert,
                  size: 20,
                  color: isDanger ? tokens.signalDanger : tokens.signalNeedsYou,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Verify Host Key',
                    style: AnywhereTypography.cardPrimary(tokens),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '${prompt.host}:${prompt.port} (${prompt.keyType})',
              style: AnywhereTypography.cardSecondary(tokens),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: tokens.bgSurfaceRaised,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tokens.borderHairline),
              ),
              child: Text(
                prompt.fingerprintSha256,
                style: AnywhereTypography.terminalMono(
                  color: tokens.fgPrimary,
                  fontSize: 11.5,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: <Widget>[
                SizedBox(
                  height: 48,
                  child: TextButton(
                    onPressed: () => onDecision(FfiHostKeyDecision.reject),
                    child: const Text('Reject'),
                  ),
                ),
                SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: () => onDecision(FfiHostKeyDecision.acceptOnce),
                    child: const Text('Accept Once'),
                  ),
                ),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: () =>
                        onDecision(FfiHostKeyDecision.acceptAndTrust),
                    child: const Text('Accept & Trust'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FallbackAuthModal extends StatefulWidget {
  const _FallbackAuthModal({
    required this.prompt,
    required this.onSubmit,
  });

  final FfiAuthPrompt prompt;
  final ValueChanged<FfiAuthResponse> onSubmit;

  @override
  State<_FallbackAuthModal> createState() => _FallbackAuthModalState();
}

class _FallbackAuthModalState extends State<_FallbackAuthModal> {
  late final List<TextEditingController> _controllers =
      List<TextEditingController>.generate(
    widget.prompt.fields.isEmpty ? 1 : widget.prompt.fields.length,
    (_) => TextEditingController(),
  );

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final fields = widget.prompt.fields.isEmpty
        ? const <FfiAuthPromptField>[
            FfiAuthPromptField(prompt: 'Response', echo: false),
          ]
        : widget.prompt.fields;

    return Material(
      color: tokens.bgSurface,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: tokens.borderHairline),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(LucideIcons300.keyRound, size: 18, color: tokens.signalDone),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.prompt.title.isNotEmpty
                        ? widget.prompt.title
                        : 'Authentication Required',
                    style: AnywhereTypography.cardPrimary(tokens),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${widget.prompt.username}@${widget.prompt.host}',
              style: AnywhereTypography.microMeta(tokens),
            ),
            if (widget.prompt.instructions.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                widget.prompt.instructions,
                style: AnywhereTypography.cardSecondary(tokens),
              ),
            ],
            const SizedBox(height: 12),
            for (var i = 0; i < fields.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 10),
              TextField(
                controller: _controllers[i],
                obscureText: !fields[i].echo,
                decoration: InputDecoration(
                  labelText: fields[i].prompt,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                SizedBox(
                  height: 48,
                  child: TextButton(
                    onPressed: () => widget.onSubmit(
                      const FfiAuthResponse(
                        cancelled: true,
                        answers: <String>[],
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: () => widget.onSubmit(
                      FfiAuthResponse(
                        cancelled: false,
                        answers: _controllers.map((c) => c.text).toList(),
                      ),
                    ),
                    child: const Text('Authenticate'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
