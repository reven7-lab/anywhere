import 'dart:async';
import 'dart:ui';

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

/// Root responsive Precision Obsidian Instrument shell supporting Compact
/// Portrait (<720dp Twin-Pill + full-bleed Terminal) and Expanded Foldable /
/// Tablet (>=720dp persistent 304dp dual-zone rail + right Terminal canvas),
/// plus Floating Glass Alert Banner and Host Key / Auth modal overlays.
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
  static const double _railWidth = 304.0;

  _CompactTab _compactTab = _CompactTab.inbox;
  String? _openMachineId;
  String? _openTerminalAddr;
  bool _overviewOpen = false;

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
    });
  }

  void _closeTerminal() {
    setState(() {
      _openMachineId = null;
      _openTerminalAddr = null;
      _overviewOpen = false;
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
                // Floating Glass Alert Banner (zero CLS overlay, 8dp below top safe area).
                if (latestAlert != null)
                  Positioned(
                    top: topSafe + 8,
                    left: 16,
                    right: 16,
                    child: _FloatingAlertBanner(
                      alert: latestAlert,
                      onTap: () => unawaited(_jumpToAlert(latestAlert)),
                      onDismiss: () => widget.controller.dismissAlert(latestAlert),
                    ),
                  ),
                // Host Key / Auth modal overlays.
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
    final isLight = FluentElevation.isLight(context);
    final onPrimary = Theme.of(context).colorScheme.onPrimary;
    const capabilities = <String>[
      'Direct & 1-Hop SSH',
      'OpenSSH CA',
      'libghostty-vt',
    ];

    return Stack(
      children: <Widget>[
        const Positioned.fill(child: MicaAmbientBackdrop(showMicroGrid: true)),
        SafeArea(
          child: Stack(
            children: <Widget>[
              Positioned(
                top: 8,
                right: 8,
                child: InstrumentIconButton(
                  icon: LucideIcons300.settings,
                  tooltip: 'Settings',
                  onPressed: () => unawaited(
                    widget.delegates.openSettings?.call(context) ??
                        Future<void>.value(),
                  ),
                  filled: true,
                ),
              ),
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 32,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        // Sculpted 64x64dp layered glass emblem with emerald live beacon.
                        Stack(
                          clipBehavior: Clip.none,
                          children: <Widget>[
                            DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                boxShadow: <BoxShadow>[
                                  BoxShadow(
                                    color: tokens.signalDone.withValues(
                                      alpha: isLight ? 0.16 : 0.24,
                                    ),
                                    blurRadius: 26,
                                    offset: const Offset(0, 8),
                                  ),
                                  ...FluentElevation.card(
                                    tokens,
                                    isLight: isLight,
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(18),
                                child: Container(
                                  width: 64,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: <Color>[
                                        tokens.bgSurfaceRaised,
                                        tokens.bgSurface,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: tokens.borderTopHighlight
                                          .withValues(
                                        alpha: isLight ? 0.9 : 0.45,
                                      ),
                                      width: 1,
                                    ),
                                  ),
                                  child: Stack(
                                    children: <Widget>[
                                      Positioned(
                                        top: 0,
                                        left: 6,
                                        right: 6,
                                        height: 1,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: <Color>[
                                                Colors.transparent,
                                                tokens.borderTopHighlight,
                                                Colors.transparent,
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      Center(
                                        child: Icon(
                                          LucideIcons300.terminal,
                                          size: 29,
                                          color: tokens.signalDone,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              top: -2,
                              right: -2,
                              child: ExcludeSemantics(
                                child: Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: tokens.signalPositive,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: tokens.bgCanvas,
                                      width: 2,
                                    ),
                                    boxShadow: <BoxShadow>[
                                      BoxShadow(
                                        color: tokens.signalPositive.withValues(
                                          alpha: 0.55,
                                        ),
                                        blurRadius: 8,
                                        spreadRadius: 1,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        Text(
                          'anywhere',
                          style: AnywhereTypography.screenTitle(tokens)
                              .copyWith(fontSize: 28, letterSpacing: -0.75),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Monitor live terminals and AI coding agents across your development machines over direct SSH.',
                          style: AnywhereTypography.cardSecondary(tokens),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 18),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            for (final badge in capabilities)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.bgSurface.withValues(
                                    alpha: isLight ? 0.85 : 0.78,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: tokens.borderHairline,
                                  ),
                                ),
                                child: Text(
                                  badge,
                                  style: AnywhereTypography.terminalMono(
                                    color: tokens.fgMuted,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 28),
                        // Primary calibrated cobalt CTA with depth sheen & specular rim.
                        Semantics(
                          button: true,
                          label: 'Connect a machine',
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: <Color>[
                                  Color.lerp(
                                    tokens.signalDone,
                                    Colors.white,
                                    isLight ? 0.08 : 0.12,
                                  )!,
                                  tokens.signalDone,
                                  Color.lerp(
                                    tokens.signalDone,
                                    Colors.black,
                                    0.12,
                                  )!,
                                ],
                              ),
                              border: Border.all(
                                color: Colors.white.withValues(
                                  alpha: isLight ? 0.28 : 0.22,
                                ),
                                width: 1,
                              ),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: tokens.signalDone.withValues(
                                    alpha: isLight ? 0.26 : 0.32,
                                  ),
                                  blurRadius: 18,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Material(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  unawaited(
                                    widget.delegates.openMachines?.call(
                                          context,
                                        ) ??
                                        Future<void>.value(),
                                  );
                                },
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minWidth: double.infinity,
                                    minHeight: 52,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 18,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: <Widget>[
                                        Icon(
                                          LucideIcons300.server,
                                          size: 18,
                                          color: onPrimary,
                                        ),
                                        const SizedBox(width: 9),
                                        Flexible(
                                          child: Text(
                                            'Connect a machine',
                                            style:
                                                AnywhereTypography.cardPrimary(
                                              tokens,
                                            ).copyWith(color: onPrimary),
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
                        const SizedBox(height: 12),
                        // Frosted secondary CTA with subtle specular top highlight.
                        Semantics(
                          button: true,
                          label: 'Try the demo',
                          child: FluentSurfaceCard(
                            borderRadius: BorderRadius.circular(14),
                            borderColor: tokens.borderHairline,
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                hoverColor: tokens.bgSurfaceHover,
                                splashColor: tokens.bgSurfaceHover,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  unawaited(
                                    widget.controller.enableDemoMode(),
                                  );
                                },
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minWidth: double.infinity,
                                    minHeight: 52,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 18,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: <Widget>[
                                        Icon(
                                          LucideIcons300.sparkles,
                                          size: 18,
                                          color: tokens.signalDone,
                                        ),
                                        const SizedBox(width: 9),
                                        Flexible(
                                          child: Text(
                                            'Try the demo',
                                            style:
                                                AnywhereTypography.cardPrimary(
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

  Widget _buildDemoModeBanner(
    BuildContext context,
    AnywhereTokens tokens, {
    bool compact = false,
  }) {
    final isLight = FluentElevation.isLight(context);
    return RepaintBoundary(
      child: ClipRect(
        key: const Key('demo-mode-banner'),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12),
            decoration: BoxDecoration(
              color: tokens.bgSurface.withValues(alpha: isLight ? 0.90 : 0.86),
              border: Border(
                bottom: BorderSide(color: tokens.borderHairline, width: 1),
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final showCaption = !compact && constraints.maxWidth >= 390;
                return Row(
                  children: <Widget>[
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.signalDone.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: tokens.signalDone.withValues(alpha: 0.34),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              LucideIcons300.sparkles,
                              size: 12,
                              color: tokens.signalDone,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                'Demo Mode',
                                style: AnywhereTypography.microMeta(tokens)
                                    .copyWith(
                                  fontSize: 11,
                                  color: tokens.signalDone,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (showCaption) ...<Widget>[
                      const SizedBox(width: 8),
                      Container(
                        width: 1,
                        height: 14,
                        color: tokens.borderHairline,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Sample spaces',
                          style: AnywhereTypography.microMeta(tokens).copyWith(
                            fontSize: 11.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ] else
                      const Spacer(),
                    const SizedBox(width: 6),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () async {
                          HapticFeedback.selectionClick();
                          _closeTerminal();
                          await widget.controller.disableDemoMode();
                        },
                        borderRadius: BorderRadius.circular(999),
                        hoverColor: tokens.bgSurfaceHover,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Center(
                            widthFactor: 1,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.bgSurfaceRaised.withValues(
                                  alpha: 0.85,
                                ),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: tokens.borderHairline,
                                ),
                              ),
                              child: Text(
                                'Exit demo',
                                style: AnywhereTypography.microMeta(tokens)
                                    .copyWith(
                                  fontSize: 11,
                                  color: tokens.fgPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompactLayout(
    BuildContext context,
    AnywhereTokens tokens,
    FfiAppSnapshot? snapshot,
  ) {
    if (_overviewOpen) {
      return PaneOverviewView(
        controller: widget.controller,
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
        onOpenOverview: () => setState(() => _overviewOpen = true),
        onSwitchTerminal: _openTerminal,
      );
    }

    final bottomSafe = MediaQuery.paddingOf(context).bottom;
    final badgeCount = _inboxBadgeCount(snapshot);

    return Stack(
      children: <Widget>[
        const Positioned.fill(child: MicaAmbientBackdrop()),
        SafeArea(
          bottom: false,
          child: Column(
            children: <Widget>[
              if (snapshot?.demoMode == true)
                _buildDemoModeBanner(context, tokens),
              Expanded(
                child: _compactTab == _CompactTab.inbox
                    ? InboxView(
                        controller: widget.controller,
                        delegates: widget.delegates,
                        onOpenTerminal: _openTerminal,
                      )
                    : SpacesView(
                        controller: widget.controller,
                        delegates: widget.delegates,
                        onOpenTerminal: _openTerminal,
                      ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: bottomSafe + 12,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _TwinPillNavBar(
                key: const Key('twin-pill-nav'),
                activeTab: _compactTab,
                inboxBadgeCount: badgeCount,
                onSelectTab: (tab) => setState(() => _compactTab = tab),
              ),
            ),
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
    final rightTerminalAddr = _openTerminalAddr ?? activePane?.pane.terminalAddr;
    final isLight = FluentElevation.isLight(context);

    return Row(
      children: <Widget>[
        SizedBox(
          key: const Key('expanded-left-rail'),
          width: _railWidth,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.bgSurface,
              border: Border(
                right: BorderSide(color: tokens.borderHairline, width: 1),
              ),
            ),
            child: Stack(
              children: <Widget>[
                const Positioned.fill(child: MicaAmbientBackdrop()),
                SafeArea(
                  right: false,
                  child: Column(
                    children: <Widget>[
                      if (snapshot?.demoMode == true)
                        _buildDemoModeBanner(context, tokens, compact: true),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Semantics(
                                button: true,
                                label: 'Jump and search',
                                child: InkWell(
                                  onTap: () => unawaited(
                                    widget.delegates.openJumpAndPalette
                                            ?.call(context) ??
                                        Future<void>.value(),
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minHeight: 48,
                                    ),
                                    child: Center(
                                      child: Container(
                                        height: 36,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        decoration: BoxDecoration(
                                          color: tokens.bgCanvas.withValues(
                                            alpha: isLight ? 0.72 : 0.56,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                            color: tokens.borderHairline,
                                          ),
                                        ),
                                        child: Row(
                                          children: <Widget>[
                                            Icon(
                                              LucideIcons300.search,
                                              size: 14,
                                              color: tokens.fgMuted,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                'Jump or search…',
                                                style:
                                                    AnywhereTypography.microMeta(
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
                            ),
                            InstrumentIconButton(
                              icon: LucideIcons300.plus,
                              tooltip: 'New space or agent',
                              onPressed: () => unawaited(
                                widget.delegates.openNewMenu?.call(context) ??
                                    Future<void>.value(),
                              ),
                              filled: true,
                              visualSize: 34,
                            ),
                          ],
                        ),
                      ),
                      // Upper half: Spaces tree.
                      Expanded(
                        flex: 5,
                        child: _ExpandedSpacesZone(
                          controller: widget.controller,
                          activeSpaceId: activePane?.space.id,
                          onSelectSpace: (space) async {
                            final tab = space.tabs
                                    .where((t) => t.id == space.activeTab)
                                    .firstOrNull ??
                                space.tabs.firstOrNull;
                            final pane = tab?.panes
                                    .where((p) => p.id == tab.focusedPane)
                                    .firstOrNull ??
                                tab?.panes.firstOrNull;
                            if (pane != null && pane.terminalAddr != null) {
                              await widget.controller.client.setActivePane(
                                paneId: pane.id,
                              );
                              _openTerminal(
                                space.machineId,
                                pane.terminalAddr!,
                                pane.id,
                              );
                            }
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Divider(height: 1, color: tokens.borderHairline),
                      ),
                      // Lower half: Inbox list.
                      Expanded(
                        flex: 5,
                        child: _ExpandedInboxZone(
                          controller: widget.controller,
                          activeQualified: rightMachineId != null &&
                                  rightTerminalAddr != null
                              ? '$rightMachineId/$rightTerminalAddr'
                              : null,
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
                      // Pinned Fluent footer dock: Settings & Add machine.
                      Container(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        decoration: BoxDecoration(
                          color: tokens.bgSurface.withValues(
                            alpha: isLight ? 0.92 : 0.85,
                          ),
                          border: Border(
                            top: BorderSide(
                              color: tokens.borderHairline,
                              width: 1,
                            ),
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: _RailFooterButton(
                                icon: LucideIcons300.settings,
                                label: 'Settings',
                                onTap: () => unawaited(
                                  widget.delegates.openSettings?.call(
                                        context,
                                      ) ??
                                      Future<void>.value(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _RailFooterButton(
                                icon: LucideIcons300.server,
                                label: 'Add machine',
                                onTap: () => unawaited(
                                  widget.delegates.openMachines?.call(
                                        context,
                                      ) ??
                                      Future<void>.value(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: _overviewOpen
              ? PaneOverviewView(
                  controller: widget.controller,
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
                      onOpenOverview: () =>
                          setState(() => _overviewOpen = true),
                      onSwitchTerminal: _openTerminal,
                    )
                  : Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            LucideIcons300.terminal,
                            size: 32,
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

class _TwinPillNavBar extends StatelessWidget {
  const _TwinPillNavBar({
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
    return GlassPillContainer(
      borderRadius: BorderRadius.circular(999),
      blurSigma: 24,
      elevated: true,
      padding: const EdgeInsets.all(5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _pillItem(
            context,
            key: const Key('nav-pill-inbox'),
            icon: LucideIcons300.inbox,
            label: 'Inbox',
            selected: activeTab == _CompactTab.inbox,
            badgeCount: inboxBadgeCount,
            onTap: () => onSelectTab(_CompactTab.inbox),
          ),
          const SizedBox(width: 4),
          _pillItem(
            context,
            key: const Key('nav-pill-spaces'),
            icon: LucideIcons300.layers2,
            label: 'Spaces',
            selected: activeTab == _CompactTab.spaces,
            badgeCount: 0,
            onTap: () => onSelectTab(_CompactTab.spaces),
          ),
        ],
      ),
    );
  }

  Widget _pillItem(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required String label,
    required bool selected,
    required int badgeCount,
    required VoidCallback onTap,
  }) {
    final tokens = AnywhereTokens.of(context);
    final isLight = FluentElevation.isLight(context);
    final activeFill = isLight ? tokens.bgSurface : tokens.bgSurfaceRaised;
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
          borderRadius: BorderRadius.circular(999),
          hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.5),
          child: AnimatedContainer(
            duration: AnywhereMotion.resolve(context, AnywhereMotion.fluent),
            curve: AnywhereMotion.enterCurve,
            constraints: const BoxConstraints(minHeight: 48, minWidth: 118),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              color: selected ? activeFill : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected
                    ? (isLight
                        ? tokens.borderHairline
                        : tokens.borderTopHighlight)
                    : Colors.transparent,
              ),
              boxShadow: selected
                  ? <BoxShadow>[
                      BoxShadow(
                        color: (isLight ? tokens.fgPrimary : tokens.bgCanvas)
                            .withValues(alpha: isLight ? 0.08 : 0.32),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(
                  icon,
                  size: 17,
                  color: selected ? tokens.signalDone : tokens.fgMuted,
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: AnywhereTypography.cardPrimary(tokens).copyWith(
                    fontSize: 13.5,
                    color: selected ? tokens.fgPrimary : tokens.fgMuted,
                  ),
                ),
                if (badgeCount > 0) ...<Widget>[
                  const SizedBox(width: 7),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.signalDanger,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badgeCount > 99 ? '99+' : '$badgeCount',
                      style: AnywhereTypography.microMeta(tokens).copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AnywhereTokens.graphite.fgPrimary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpandedSpacesZone extends StatelessWidget {
  const _ExpandedSpacesZone({
    required this.controller,
    required this.activeSpaceId,
    required this.onSelectSpace,
  });

  final AnywhereController controller;
  final String? activeSpaceId;
  final Future<void> Function(FfiSpaceSnapshot space) onSelectSpace;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final spaces = controller.snapshot?.spaces ?? const <FfiSpaceSnapshot>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
          child: Row(
            children: <Widget>[
              Text('SPACES', style: AnywhereTypography.sectionKicker(tokens)),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: tokens.bgSurfaceRaised,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: tokens.borderHairline),
                ),
                child: Text(
                  '${spaces.length}',
                  style: AnywhereTypography.microMeta(tokens)
                      .copyWith(fontSize: 10.5),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            itemCount: spaces.length,
            itemBuilder: (context, index) {
              final space = spaces[index];
              final selected = space.id == activeSpaceId;
              final isWorktree = space.worktreeParentId != null;
              final needsAttention = space.tabs.any(
                (t) => t.status == 'blocked' || t.status == 'error',
              );
              final accentColor =
                  needsAttention ? tokens.signalNeedsYou : tokens.signalDone;
              return Padding(
                padding: EdgeInsets.only(left: isWorktree ? 16 : 0, bottom: 3),
                child: AnimatedContainer(
                  duration: AnywhereMotion.resolve(
                    context,
                    AnywhereMotion.fluent,
                  ),
                  curve: AnywhereMotion.enterCurve,
                  decoration: BoxDecoration(
                    color: selected
                        ? tokens.bgSurfaceRaised
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: selected
                          ? tokens.borderHairline
                          : Colors.transparent,
                    ),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    child: InkWell(
                      onTap: () => unawaited(onSelectSpace(space)),
                      borderRadius: BorderRadius.circular(11),
                      hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.6),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
                          child: Row(
                            children: <Widget>[
                              SizedBox(
                                width: 6,
                                child: selected
                                    ? Center(
                                        child: FluentAccentPill(
                                          key: const Key('rail-active-accent'),
                                          color: accentColor,
                                          height: 18,
                                        ),
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 4),
                              SpaceIdentityTile(
                                name: space.name,
                                color: space.color,
                                emoji: space.emoji,
                                size: 28,
                                radius: 8,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: <Widget>[
                                    Text(
                                      space.name,
                                      style: AnywhereTypography.cardPrimary(
                                        tokens,
                                      ).copyWith(fontSize: 13.5),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (space.gitBranch != null)
                                      Text(
                                        space.gitBranch!,
                                        style: AnywhereTypography.microMeta(
                                          tokens,
                                        ).copyWith(fontSize: 11),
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
              );
            },
          ),
        ),
      ],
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
    final inbox = controller.snapshot?.inboxPriority;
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
          child: Row(
            children: <Widget>[
              Text('INBOX', style: AnywhereTypography.sectionKicker(tokens)),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: tokens.bgSurfaceRaised,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: tokens.borderHairline),
                ),
                child: Text(
                  '${items.length}',
                  style: AnywhereTypography.microMeta(tokens)
                      .copyWith(fontSize: 10.5),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final selected = item.qualifiedTerminal == activeQualified;
              final needsYou = item.effectiveBucket == FfiInboxBucket.needsYou;
              final accentColor =
                  needsYou ? tokens.signalNeedsYou : tokens.signalDone;
              return Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: AnimatedContainer(
                  duration: AnywhereMotion.resolve(
                    context,
                    AnywhereMotion.fluent,
                  ),
                  curve: AnywhereMotion.enterCurve,
                  decoration: BoxDecoration(
                    color: selected
                        ? tokens.bgSurfaceRaised
                        : (needsYou
                            ? tokens.signalNeedsYouBg.withValues(alpha: 0.35)
                            : Colors.transparent),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: selected
                          ? (needsYou
                              ? tokens.signalNeedsYou.withValues(alpha: 0.4)
                              : tokens.borderHairline)
                          : (needsYou
                              ? tokens.signalNeedsYou.withValues(alpha: 0.2)
                              : Colors.transparent),
                    ),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    child: InkWell(
                      onTap: () => unawaited(onSelectItem(item)),
                      borderRadius: BorderRadius.circular(11),
                      hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.6),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
                          child: Row(
                            children: <Widget>[
                              SizedBox(
                                width: 6,
                                child: (selected || needsYou)
                                    ? Center(
                                        child: FluentAccentPill(
                                          color: accentColor,
                                          height: selected ? 18 : 14,
                                        ),
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 4),
                              StatusGlyph(
                                bucket: item.effectiveBucket,
                                unread: item.unread,
                                size: 13,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: <Widget>[
                                    Text(
                                      item.title,
                                      style: AnywhereTypography.cardPrimary(
                                        tokens,
                                      ).copyWith(fontSize: 13),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      '${item.spaceName} · ${formatRelativeAge(item.sinceMs)}',
                                      style: AnywhereTypography.microMeta(
                                        tokens,
                                      ).copyWith(fontSize: 11),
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
              );
            },
          ),
        ),
      ],
    );
  }
}

class _RailFooterButton extends StatelessWidget {
  const _RailFooterButton({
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
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgSurfaceRaised,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderHairline),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(10),
          hoverColor: tokens.bgSurfaceHover,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(icon, size: 15, color: tokens.fgSecondary),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      style: AnywhereTypography.microMeta(tokens).copyWith(
                        color: tokens.fgPrimary,
                        fontWeight: FontWeight.w600,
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
    );
  }
}

class _FloatingAlertBanner extends StatefulWidget {
  const _FloatingAlertBanner({
    required this.alert,
    required this.onTap,
    required this.onDismiss,
  });

  final FfiAlertEvent alert;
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
    final tint = isBlocked ? tokens.signalNeedsYou : tokens.signalDone;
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
            borderColor: tint.withValues(alpha: 0.65),
            padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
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
                        isBlocked
                            ? LucideIcons300.circleAlert
                            : LucideIcons300.circleCheck,
                        size: 18,
                        color: tint,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              widget.alert.title,
                              style: AnywhereTypography.cardPrimary(tokens)
                                  .copyWith(fontSize: 13.5),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              widget.alert.body ??
                                  '${widget.alert.machineId} · ${widget.alert.terminalAddr}',
                              style: AnywhereTypography.microMeta(tokens),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      InstrumentIconButton(
                        icon: LucideIcons300.x,
                        tooltip: 'Dismiss alert',
                        onPressed: widget.onDismiss,
                        visualSize: 32,
                        iconSize: 15,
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
