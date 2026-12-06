import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../core/anywhere_client.dart';
import '../core/anywhere_router.dart';
import '../core/snapshot_queries.dart';
import '../features/shell/key_bar_and_compose.dart';
import '../theme/anywhere_theme.dart';
import '../ui/anywhere_ui.dart';
import 'terminal_canvas.dart';
import 'terminal_session_controller.dart';
import '../l10n/l10n.dart';

/// Seamless full-bleed single-Pane Terminal view with centered matte header,
/// Observer vs Fit Phone mode, horizontal pan & pinch zoom, in-terminal search,
/// Copy Mode selection handles, clickable link hit-testing, and direct IME.
class TerminalScreen extends StatefulWidget {
  const TerminalScreen({
    super.key,
    required this.controller,
    required this.machineId,
    required this.terminalAddr,
    this.compactMode = true,
    this.onBack,
    this.onOpenOverview,
    this.onSwitchTerminal,
    this.onToggleSidebar,
    this.sidebarVisible = true,
  });

  final AnywhereController controller;
  final String machineId;
  final String terminalAddr;
  final bool compactMode;
  final VoidCallback? onBack;
  final VoidCallback? onOpenOverview;
  final void Function(String machineId, String terminalAddr, String? paneId)?
      onSwitchTerminal;
  final VoidCallback? onToggleSidebar;
  final bool sidebarVisible;

  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  static const double _canvasInsetHorizontal = 8.0;
  static const double _canvasInsetTop = 6.0;

  final GlobalKey _canvasKey = GlobalKey();
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  late TerminalSessionController _session;
  bool _suppressedTapAfterFling = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session = TerminalSessionController(
      controller: widget.controller,
      machineId: widget.machineId,
      terminalAddr: widget.terminalAddr,
      vsync: this,
    );
    unawaited(_session.attach());
  }

  @override
  void didUpdateWidget(covariant TerminalScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _session.dispose();
      _searchCtrl.clear();
      _session = TerminalSessionController(
        controller: widget.controller,
        machineId: widget.machineId,
        terminalAddr: widget.terminalAddr,
        vsync: this,
      );
      unawaited(_session.attach());
    } else if (oldWidget.machineId != widget.machineId ||
        oldWidget.terminalAddr != widget.terminalAddr) {
      _searchCtrl.clear();
      unawaited(_session.switchTarget(widget.machineId, widget.terminalAddr));
    }
  }

  @override
  void didChangeMetrics() {
    if (mounted) _session.updateKeyboardInset(View.of(context).viewInsets.bottom);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  TerminalCanvasRenderBox? get _renderBox =>
      _canvasKey.currentContext?.findRenderObject() as TerminalCanvasRenderBox?;

  Future<void> _handleTapUp(TapUpDetails details) async {
    if (_suppressedTapAfterFling) {
      _suppressedTapAfterFling = false;
      return;
    }
    final box = _renderBox;
    if (box == null) return;
    final cell = box.cellAtOffset(details.localPosition);
    final hit = await _session.hitTestLink(col: cell.col, row: cell.row);
    if (!mounted) return;
    if (hit != null) {
      await _handleLinkHit(hit);
    } else if (!_session.copyMode && !_session.searchOpen && box.isInputRow(cell.row)) {
      await _session.showDirectKeyboard();
    }
  }

  Future<void> _handleLinkHit(FfiLinkHit hit) async {
    final paneCtx = resolvePaneByTerminal(
      widget.controller.snapshot,
      widget.machineId,
      widget.terminalAddr,
    );
    switch (hit.kind) {
      case FfiLinkHitKind.filePath:
        final path = hit.filePath ?? hit.rawText;
        final router = AnywhereRouter.maybeOf(context);
        if (router != null) {
          await router.openFiles(
            context,
            machineId: widget.machineId,
            rootPath: paneCtx?.space.folder ?? '/',
            highlightFilePath: path,
            highlightLine: hit.line,
            highlightEndLine: hit.endLine,
          );
        }
      case FfiLinkHitKind.terminalAddress:
        final target = await _session.openTerminalAddressLink(hit);
        widget.onSwitchTerminal?.call(
          target.machineId,
          target.terminalAddr,
          target.paneId,
        );
      case FfiLinkHitKind.url:
      case FfiLinkHitKind.osc8Hyperlink:
        await _showLinkConfirmationSheet(hit.uri ?? hit.rawText);
    }
  }

  void _showCopiedSnackBar() {
    if (!mounted || Scaffold.maybeOf(context) == null) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(context.l10n.terminalCopied),
          duration: const Duration(milliseconds: 1600),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  static bool _isScrolledUp(FfiTerminalFrame? frame) {
    final d = frame?.delta;
    if (d == null || d.isAltScreen) return false;
    final maxOffset = math.max(0, d.totalLines.toInt() - d.rows);
    return maxOffset > 0 && d.scrollOffset.toInt() < maxOffset;
  }

  static bool _isConnectingState(FfiMachineConnectionState state) {
    return state == FfiMachineConnectionState.connectingJump ||
        state == FfiMachineConnectionState.connectingTarget ||
        state == FfiMachineConnectionState.authenticating ||
        state == FfiMachineConnectionState.handshaking;
  }

  String _machineStateLabel(FfiMachineConnectionState state) {
    final l10n = context.l10n;
    return switch (state) {
      FfiMachineConnectionState.connected => l10n.machinesStateConnected,
      FfiMachineConnectionState.degraded => l10n.machinesStateDegraded,
      FfiMachineConnectionState.authPaused => l10n.machinesStateAuthPaused,
      FfiMachineConnectionState.suspended => l10n.machinesStateSuspended,
      FfiMachineConnectionState.connectingJump =>
        l10n.machinesStateConnectingJump,
      FfiMachineConnectionState.connectingTarget =>
        l10n.machinesStateConnecting,
      FfiMachineConnectionState.verifyingHostKey =>
        l10n.machinesStateVerifyingHostKey,
      FfiMachineConnectionState.authenticating =>
        l10n.machinesStateAuthenticating,
      FfiMachineConnectionState.handshaking => l10n.machinesStateHandshaking,
      FfiMachineConnectionState.disconnected => l10n.machinesStateOffline,
    };
  }

  Future<void> _showLinkConfirmationSheet(String url) async {
    final tokens = AnywhereTokens.of(context);
    await showHerdrSheet<void>(
      context: context,
      builder: (sheetCtx) {
        return HerdrSheetFrame(
          title: context.l10n.terminalLinkDetected,
          leadingIcon: LucideIcons300.externalLink,
          showCloseButton: false,
          showHeaderDivider: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tokens.bgSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: Text(
                    url,
                    style: AnywhereTypography.terminalMono(
                      color: tokens.fgPrimary,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          style: instrumentPrimaryButtonStyle(sheetCtx),
                          onPressed: () async {
                            HapticFeedback.selectionClick();
                            await widget.controller.platform.mediaAndClipboard
                                .writeClipboardText(url);
                            if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                            _showCopiedSnackBar();
                          },
                          icon: const Icon(LucideIcons300.copy, size: 16),
                          label: Text(context.l10n.terminalCopyUrl),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        style: instrumentSecondaryButtonStyle(
                          sheetCtx,
                          borderColor: tokens.borderHairline,
                        ),
                        onPressed: () => Navigator.of(sheetCtx).pop(),
                        child: Text(context.l10n.commonClose),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _enterCopyModeAt(Offset localPosition) async {
    HapticFeedback.mediumImpact();
    final box = _renderBox;
    final cell = box?.cellAtOffset(localPosition) ?? (col: 0, row: 0);
    await _session.enterCopyMode(
      col: cell.col,
      row: cell.row,
      gridCols: box?.gridCols ?? 80,
    );
  }

  Future<void> _switchSiblingPane(List<FfiPaneSnapshot> panes, int delta) async {
    if (panes.length <= 1) return;
    HapticFeedback.selectionClick();
    final next = await _session.switchSiblingPane(panes, delta);
    if (next != null) {
      widget.onSwitchTerminal?.call(
        next.machineId,
        next.terminalAddr,
        next.paneId,
      );
    }
  }

  Future<void> _handleOverflowAction(
    String action,
    ResolvedPaneContext? paneCtx,
  ) async {
    final folder = paneCtx?.space.folder ?? '/';
    switch (action) {
      case 'attach_mode':
        await _session.toggleAttachMode();
      case 'reset_layout':
        await _session.resetLayout();
      case 'search':
        _session.openSearch();
        _searchFocus.requestFocus();
      case 'copy_mode':
        await _enterCopyModeAt(Offset.zero);
      case 'files':
        await AnywhereRouter.maybeOf(context)?.openFiles(
          context,
          machineId: widget.machineId,
          rootPath: folder,
        );
      case 'changes':
        await AnywhereRouter.maybeOf(context)?.openChanges(
          context,
          machineId: widget.machineId,
          repoPath: folder,
        );
      case 'worktrees':
        await AnywhereRouter.maybeOf(context)?.openWorktreeManager(
          context,
          machineId: widget.machineId,
          repoPath: folder,
          spaceId: paneCtx?.space.id,
        );
      case 'palette':
        await AnywhereRouter.maybeOf(context)?.openJumpAndPalette(
          context,
          startInPaletteMode: true,
        );
      case 'paste_image':
        await _session.pastePickedImage();
      case 'reconnect':
        await widget.controller.connectMachineWithVault(widget.machineId);
      case 'scroll_bottom':
        await _session.scrollToBottom();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.controller.snapshotListenable,
        _session,
      ]),
      builder: (context, _) => _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final snapshot = widget.controller.snapshot;
    final paneCtx = resolvePaneByTerminal(
      snapshot,
      widget.machineId,
      widget.terminalAddr,
    );
    final panes = paneCtx?.tab.panes ?? const <FfiPaneSnapshot>[];
    final activePaneIndex = panes.indexWhere(
      (p) => p.terminalAddr == widget.terminalAddr,
    );
    final inboxItem =
        paneCtx != null ? inboxItemsByPane(snapshot)[paneCtx.pane.id] : null;
    final agentLabel = paneCtx != null
        ? paneDisplayLabel(paneCtx.pane, inboxItem)
        : widget.terminalAddr;
    final taskTitle = inboxItem?.title.trim() ?? '';
    final title = taskTitle.isNotEmpty ? taskTitle : agentLabel;
    final machineName = machineDisplayName(snapshot, widget.machineId);
    final subtitle = paneCtx == null
        ? machineName
        : title != agentLabel
            ? '$agentLabel · ${paneCtx.space.name}'
            : '${paneCtx.space.name} · $machineName';
    final machineStatus = snapshot?.machines
        .where((m) => m.machineId == widget.machineId)
        .firstOrNull;
    final showConnectionBanner =
        machineStatus != null &&
        machineStatus.state != FfiMachineConnectionState.connected;
    final needsYou = inboxItem?.effectiveBucket == FfiInboxBucket.needsYou;

    final prefs = snapshot?.preferences;
    final preset = AnywhereThemePresetMapping.of(context);
    final terminalPalette = GhosttyTerminalPalette.resolve(
      schemeIdOrConfig: prefs?.ghosttyScheme,
      tokens: tokens,
      preset: preset,
    );
    final isLightCanvas = terminalPalette.background.computeLuminance() > 0.5;
    final headerFg = isLightCanvas
        ? AnywhereTokens.paper.fgPrimary
        : AnywhereTokens.graphite.fgPrimary;
    final headerMuted = isLightCanvas
        ? AnywhereTokens.paper.fgMuted
        : AnywhereTokens.graphite.fgMuted;

    return Material(
      color: terminalPalette.background,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            _buildHeader(
              context,
              tokens: tokens,
              headerFg: headerFg,
              headerMuted: headerMuted,
              isLightCanvas: isLightCanvas,
              title: title,
              subtitle: subtitle,
              panes: panes,
              activePaneIndex: activePaneIndex,
              paneCtx: paneCtx,
            ),
            if (showConnectionBanner)
              _buildConnectionBanner(context, tokens, machineStatus),
            Expanded(
              child: Stack(
                key: const Key('terminal-viewport-frame'),
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      _canvasInsetHorizontal,
                      _canvasInsetTop,
                      _canvasInsetHorizontal,
                      0,
                    ),
                    child: Listener(
                      behavior: HitTestBehavior.translucent,
                      onPointerDown: (_) {
                        _suppressedTapAfterFling = _session.cancelFling();
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: _handleTapUp,
                        onLongPressStart: (details) =>
                            _enterCopyModeAt(details.localPosition),
                        onScaleStart: (details) =>
                            _session.beginGesture(details.localFocalPoint),
                        onScaleUpdate: (details) => _session.updateGesture(
                          localFocalPoint: details.localFocalPoint,
                          pointerCount: details.pointerCount,
                          scale: details.scale,
                          contentWidth: _renderBox?.contentWidth ?? 0.0,
                        ),
                        onScaleEnd: (details) => _session.endGesture(
                          velocityY: details.velocity.pixelsPerSecond.dy,
                          disableAnimations:
                              MediaQuery.disableAnimationsOf(context),
                        ),
                        child: TerminalCanvasView(
                          controller: widget.controller,
                          machineId: widget.machineId,
                          terminalAddr: widget.terminalAddr,
                          viewportOffsetListenable:
                              _session.viewportOffsetListenable,
                          zoomScale: _session.zoomScale,
                          renderBoxKey: _canvasKey,
                          onMetricsChanged: _session.updateCellMetrics,
                          onViewportSizeChanged: _session.updateViewportSize,
                        ),
                      ),
                    ),
                  ),
                    // Invisible Android PlatformView host when native input backend is active.
                    Positioned(
                      left: 0,
                      top: 0,
                      child: NativeTerminalInputHost(
                        enabled: widget.controller.platform
                                .terminalInputDelegate.backend ==
                            TerminalInputBackend.androidPlatformView,
                      ),
                    ),
                    if (_session.searchOpen)
                      Positioned(
                        top: 8,
                        left: 12,
                        right: 12,
                        child: _buildSearchBar(context, tokens),
                      ),
                    Positioned(
                      top: _session.searchOpen ? 60 : 8,
                      right: 12,
                      child: AnimatedSwitcher(
                        duration: Motion.of(context).short,
                        reverseDuration: Motion.of(context).exitOf(
                          Motion.of(context).short,
                        ),
                        switchInCurve: Motion.enter,
                        switchOutCurve: Motion.exit,
                        child: _session.isLayoutModified && !_session.copyMode
                            ? _buildResetLayoutChip(context, tokens)
                            : const SizedBox.shrink(),
                      ),
                    ),
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: ValueListenableBuilder<FfiTerminalFrame?>(
                        valueListenable: widget.controller.frameListenableFor(
                          widget.machineId,
                          widget.terminalAddr,
                        ),
                        builder: (context, frame, _) {
                          final visible =
                              !_session.copyMode && _isScrolledUp(frame);
                          return AnimatedSwitcher(
                            duration: Motion.of(context).short,
                            reverseDuration: Motion.of(context).exitOf(
                              Motion.of(context).short,
                            ),
                            switchInCurve: Motion.enter,
                            switchOutCurve: Motion.exit,
                            child: visible
                                ? _buildScrollToBottomChip(context, tokens)
                                : const SizedBox.shrink(),
                          );
                        },
                      ),
                    ),
                    if (_session.copyMode)
                      ..._buildCopyModeOverlays(context, tokens),
                  ],
                ),
              ),
              // In the layout, not over the canvas: the Terminal ends above it and is refitted,
              // so the last rows (where an Agent's input sits) stay visible.
              Reveal(
                child: _session.composeOpen
                    ? FloatingComposeCard(
                        key: const ValueKey<String>('terminal-compose-card'),
                        controller: widget.controller,
                        machineId: widget.machineId,
                        terminalAddr: widget.terminalAddr,
                        onClose: _session.closeCompose,
                      )
                    : (needsYou
                          ? AnswerStrip(
                              key: const ValueKey<String>(
                                'terminal-answer-strip',
                              ),
                              controller: widget.controller,
                              machineId: widget.machineId,
                              terminalAddr: widget.terminalAddr,
                              onReply: () =>
                                  unawaited(_session.toggleCompose()),
                            )
                          : null),
              ),
              TactileKeyBar(
                controller: widget.controller,
                machineId: widget.machineId,
                terminalAddr: widget.terminalAddr,
                directKeyboardActive: _session.directKeyboardActive,
                composeOpen: _session.composeOpen,
                onToggleDirectKeyboard: () =>
                    unawaited(_session.toggleDirectKeyboard()),
                onToggleCompose: () => unawaited(_session.toggleCompose()),
              ),
              const KeyboardInsetSpacer(),
            ],
          ),
        ),
      );
  }

  Widget _buildHeader(
    BuildContext context, {
    required AnywhereTokens tokens,
    required Color headerFg,
    required Color headerMuted,
    required bool isLightCanvas,
    required String title,
    required String subtitle,
    required List<FfiPaneSnapshot> panes,
    required int activePaneIndex,
    required ResolvedPaneContext? paneCtx,
  }) {
    final isFitPhone = _session.attachMode == FfiAttachMode.fitPhone;

    return Container(
      key: const Key('terminal-header'),
      height: 56,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: (isLightCanvas ? Colors.black : Colors.white)
                .withValues(alpha: isLightCanvas ? 0.07 : 0.06),
            width: 1,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: <Widget>[
            if (widget.compactMode)
              InstrumentIconButton(
                icon: LucideIcons300.arrowLeft,
                tooltip: context.l10n.commonBack,
                onPressed: widget.onBack,
                iconSize: 21,
                iconColor: headerFg,
              )
            else if (widget.onToggleSidebar != null)
              InstrumentIconButton(
                icon: LucideIcons300.panelLeft,
                tooltip: context.l10n.terminalToggleSidebar,
                onPressed: widget.onToggleSidebar,
                iconSize: 20,
                iconColor: headerFg,
              )
            else
              const SizedBox(width: 48),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragEnd: (details) {
                  final v = details.primaryVelocity ?? 0;
                  if (v < -120) {
                    unawaited(_switchSiblingPane(panes, 1));
                  } else if (v > 120) {
                    unawaited(_switchSiblingPane(panes, -1));
                  }
                },
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: AnywhereTypography.cardPrimary(tokens).copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: headerFg,
                        height: 1.15,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            subtitle,
                            style: AnywhereTypography.microMeta(tokens)
                                .copyWith(
                                  fontSize: 11.5,
                                  color: headerMuted,
                                  height: 1.15,
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (panes.length > 1) ...<Widget>[
                          const SizedBox(width: 8),
                          Row(
                            key: const Key('terminal-pane-dots'),
                            mainAxisSize: MainAxisSize.min,
                            children: List<Widget>.generate(panes.length, (
                              i,
                            ) {
                              final active = i == activePaneIndex;
                              return Container(
                                margin: const EdgeInsets.only(right: 3),
                                width: active ? 10 : 4,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: active
                                      ? headerFg
                                      : headerMuted.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              );
                            }),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Semantics(
              button: true,
              label: context.l10n.terminalPaneOverview,
              child: Tooltip(
                message: context.l10n.terminalPaneOverview,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: const Key('terminal-pane-map-button'),
                    onTap: widget.onOpenOverview != null
                        ? () {
                            HapticFeedback.selectionClick();
                            widget.onOpenOverview?.call();
                          }
                        : null,
                    borderRadius: BorderRadius.circular(10),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      child: Center(
                        child: PaneMapIcon(
                          tab: paneCtx?.tab,
                          width: 22,
                          height: 18,
                          filledFocused: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: context.l10n.terminalActions,
              color: tokens.bgSurfaceRaised,
              surfaceTintColor: Colors.transparent,
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: tokens.borderHairline),
              ),
              onSelected: (value) =>
                  unawaited(_handleOverflowAction(value, paneCtx)),
              itemBuilder: (context) => <PopupMenuEntry<String>>[
                _menuItem(
                  tokens,
                  'attach_mode',
                  isFitPhone ? LucideIcons300.monitor : LucideIcons300.smartphone,
                  isFitPhone
                      ? context.l10n.terminalSwitchObserve
                      : context.l10n.terminalSwitchFitPhone,
                ),
                _menuItem(
                  tokens,
                  'search',
                  LucideIcons300.search,
                  context.l10n.terminalSearch,
                ),
                _menuItem(
                  tokens,
                  'copy_mode',
                  LucideIcons300.copy,
                  context.l10n.terminalCopyMode,
                ),
                _menuItem(
                  tokens,
                  'reset_layout',
                  LucideIcons300.rotateCcw,
                  context.l10n.terminalResetLayout,
                ),
                _menuItem(
                  tokens,
                  'scroll_bottom',
                  LucideIcons300.arrowDownToLine,
                  context.l10n.terminalScrollToBottom,
                ),
                const PopupMenuDivider(height: 8),
                _menuItem(
                  tokens,
                  'files',
                  LucideIcons300.folder,
                  context.l10n.terminalFiles,
                ),
                _menuItem(
                  tokens,
                  'changes',
                  LucideIcons300.fileDiff,
                  context.l10n.terminalChanges,
                ),
                _menuItem(
                  tokens,
                  'worktrees',
                  LucideIcons300.gitBranch,
                  context.l10n.terminalWorktrees,
                ),
                _menuItem(
                  tokens,
                  'palette',
                  LucideIcons300.command,
                  context.l10n.terminalCommandPalette,
                ),
                const PopupMenuDivider(height: 8),
                _menuItem(
                  tokens,
                  'paste_image',
                  LucideIcons300.image,
                  context.l10n.terminalPasteImage,
                ),
                _menuItem(
                  tokens,
                  'reconnect',
                  LucideIcons300.refreshCw,
                  context.l10n.terminalReconnect,
                ),
              ],
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: 48,
                  minHeight: 48,
                ),
                child: Center(
                  child: Icon(
                    LucideIcons300.ellipsisVertical,
                    size: 20,
                    color: headerFg,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<String> _menuItem(
    AnywhereTokens tokens,
    String value,
    IconData icon,
    String label,
  ) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: <Widget>[
          Icon(icon, size: 16, color: tokens.fgSecondary),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              label,
              style: AnywhereTypography.cardSecondary(tokens).copyWith(
                color: tokens.fgPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConnectionBanner(
    BuildContext context,
    AnywhereTokens tokens,
    FfiMachineStatus status,
  ) {
    final state = status.state;
    final stateColor = tokens.colorForMachineState(state);
    final connecting = _isConnectingState(state);
    final hint = status.hintLabel?.trim();
    final label = (hint != null && hint.isNotEmpty)
        ? hint
        : _machineStateLabel(state);

    return Container(
      key: const Key('terminal-connection-banner'),
      constraints: const BoxConstraints(minHeight: 40),
      padding: EdgeInsets.fromLTRB(16, connecting ? 8 : 0, connecting ? 16 : 6, connecting ? 8 : 0),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border(
          bottom: BorderSide(color: tokens.borderHairline),
        ),
      ),
      child: Row(
        children: <Widget>[
          if (connecting)
            InstrumentSpinner(size: 12, color: stateColor)
          else
            InstrumentStatusDot(color: stateColor, size: 7),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: AnywhereTypography.microMeta(tokens).copyWith(
                color: connecting ? tokens.fgSecondary : stateColor,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (!connecting)
            TextButton(
              key: const Key('terminal-banner-reconnect'),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: tokens.fgPrimary,
                textStyle: AnywhereTypography.microMeta(tokens).copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: () {
                HapticFeedback.selectionClick();
                unawaited(
                  widget.controller
                      .connectMachineWithVault(widget.machineId)
                      .catchError((Object err) {
                    if (!context.mounted || Scaffold.maybeOf(context) == null) {
                      return;
                    }
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      SnackBar(content: Text('$err')),
                    );
                  }),
                );
              },
              child: Text(context.l10n.terminalReconnect),
            ),
        ],
      ),
    );
  }

  Widget _buildScrollToBottomChip(
    BuildContext context,
    AnywhereTokens tokens,
  ) {
    final tooltip = context.l10n.terminalScrollToBottom;
    return Semantics(
      key: const ValueKey<String>('terminal-scroll-bottom-semantics'),
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const Key('terminal-scroll-bottom-chip'),
            onTap: () {
              HapticFeedback.selectionClick();
              unawaited(_session.scrollToBottom());
            },
            splashColor: Colors.transparent,
            highlightColor: tokens.bgSurfaceHover,
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              width: 48,
              height: 48,
              child: Center(
                child: HerdrMattePill(
                  backgroundColor: tokens.bgSurfaceRaised,
                  borderColor: tokens.borderTopHighlight,
                  elevated: true,
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Center(
                      child: Icon(
                        LucideIcons300.arrowDownToLine,
                        size: 17,
                        color: tokens.fgPrimary,
                      ),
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

  Widget _buildResetLayoutChip(BuildContext context, AnywhereTokens tokens) {
    final l10n = context.l10n;
    final label = _session.isZoomed
        ? l10n.terminalResetLayoutWithZoom((_session.zoomScale * 100).round())
        : l10n.terminalResetLayout;
    final maxWidth = math.max(120.0, MediaQuery.sizeOf(context).width - 24);
    return Semantics(
      button: true,
      label: l10n.terminalResetLayout,
      child: Tooltip(
        message: l10n.terminalResetLayout,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const Key('terminal-reset-layout-chip'),
            onTap: () {
              HapticFeedback.selectionClick();
              unawaited(_session.resetLayout());
            },
            splashColor: Colors.transparent,
            highlightColor: tokens.bgSurfaceHover,
            borderRadius: BorderRadius.circular(999),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: 48,
                minHeight: 48,
                maxWidth: maxWidth,
              ),
              child: Center(
                widthFactor: 1,
                child: HerdrMattePill(
                  elevated: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        LucideIcons300.rotateCcw,
                        size: 14,
                        color: tokens.fgSecondary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          label,
                          style: AnywhereTypography.microMeta(tokens).copyWith(
                            color: tokens.fgPrimary,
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
    );
  }

  Widget _buildSearchBar(BuildContext context, AnywhereTokens tokens) {
    final searchState = _session.searchState;
    final total = searchState?.totalMatches ?? 0;
    final current = searchState?.selectedIndex != null
        ? searchState!.selectedIndex! + 1
        : 0;
    return HerdrMattePill(
      borderRadius: BorderRadius.circular(14),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Row(
        children: <Widget>[
          Icon(LucideIcons300.search, size: 16, color: tokens.fgMuted),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              focusNode: _searchFocus,
              style: AnywhereTypography.cardSecondary(tokens).copyWith(
                color: tokens.fgPrimary,
              ),
              decoration: InputDecoration(
                hintText: context.l10n.terminalSearchHint,
                hintStyle: AnywhereTypography.cardSecondary(tokens).copyWith(
                  color: tokens.fgMuted,
                ),
                border: InputBorder.none,
                isDense: true,
              ),
              onChanged: (value) => unawaited(_session.runSearch(value)),
              onSubmitted: (_) => unawaited(_session.stepSearch(forward: true)),
            ),
          ),
          Text(
            '$current/$total',
            style: AnywhereTypography.microMeta(tokens),
          ),
          InstrumentIconButton(
            icon: LucideIcons300.chevronUp,
            tooltip: context.l10n.terminalPreviousMatch,
            onPressed: total > 0
                ? () => unawaited(_session.stepSearch(forward: false))
                : null,
            visualSize: 32,
          ),
          InstrumentIconButton(
            icon: LucideIcons300.chevronDown,
            tooltip: context.l10n.terminalNextMatch,
            onPressed: total > 0
                ? () => unawaited(_session.stepSearch(forward: true))
                : null,
            visualSize: 32,
          ),
          InstrumentIconButton(
            icon: LucideIcons300.x,
            tooltip: context.l10n.terminalCloseSearch,
            onPressed: () {
              _searchCtrl.clear();
              unawaited(_session.closeSearch());
            },
            visualSize: 32,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildCopyModeOverlays(
    BuildContext context,
    AnywhereTokens tokens,
  ) {
    final viewportSize = _session.viewportSize;
    final cellWidth = _session.cellWidth;
    final cellHeight = _session.cellHeight;
    final panOffsetX = _session.panOffsetX;
    final rowShift = _renderBox?.rowShift ?? 0.0;

    final startLeft = _canvasInsetHorizontal +
        (_session.selStartCol * cellWidth - panOffsetX)
            .clamp(0.0, math.max(0.0, viewportSize.width - 24))
            .toDouble();
    final startTop = _canvasInsetTop +
        (_session.selStartRow * cellHeight - rowShift)
            .clamp(0.0, math.max(0.0, viewportSize.height - 24))
            .toDouble();
    final endLeft = _canvasInsetHorizontal +
        (_session.selEndCol * cellWidth - panOffsetX)
            .clamp(0.0, math.max(0.0, viewportSize.width - 24))
            .toDouble();
    final endTop = _canvasInsetTop +
        ((_session.selEndRow + 1) * cellHeight - rowShift)
            .clamp(0.0, math.max(0.0, viewportSize.height - 24))
            .toDouble();

    return <Widget>[
      Positioned(
        left: startLeft,
        top: startTop,
        child: _SelectionHandle(
          color: tokens.signalDone,
          tooltip: context.l10n.terminalSelectionStart,
          onDragDelta: (delta) {
            final next = _renderBox?.cellAtOffset(
              Offset(
                startLeft - _canvasInsetHorizontal + delta.dx,
                startTop - _canvasInsetTop + delta.dy,
              ),
            );
            if (next != null) {
              unawaited(
                _session.updateSelectionStart(col: next.col, row: next.row),
              );
            }
          },
        ),
      ),
      Positioned(
        left: endLeft,
        top: endTop,
        child: _SelectionHandle(
          color: tokens.signalDone,
          tooltip: context.l10n.terminalSelectionEnd,
          onDragDelta: (delta) {
            final next = _renderBox?.cellAtOffset(
              Offset(
                endLeft - _canvasInsetHorizontal + delta.dx,
                endTop - _canvasInsetTop + delta.dy,
              ),
            );
            if (next != null) {
              unawaited(
                _session.updateSelectionEnd(col: next.col, row: next.row),
              );
            }
          },
        ),
      ),
      Positioned(
        top: _session.searchOpen ? 64 : 10,
        left: 12,
        right: 12,
        child: Center(
          child: HerdrMattePill(
            borderRadius: BorderRadius.circular(14),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _copyToolbarButton(
                    tokens,
                    icon: LucideIcons300.copy,
                    label: context.l10n.commonCopy,
                    primary: true,
                    onTap: () => unawaited(
                      _session.copySelectedText().then((_) {
                        _showCopiedSnackBar();
                      }),
                    ),
                  ),
                  _copyToolbarButton(
                    tokens,
                    icon: LucideIcons300.alignLeft,
                    label: context.l10n.terminalSelectLine,
                    onTap: () => unawaited(_session.selectLine()),
                  ),
                  _copyToolbarButton(
                    tokens,
                    icon: LucideIcons300.maximize2,
                    label: context.l10n.terminalSelectAll,
                    onTap: () => unawaited(_session.selectAll()),
                  ),
                  _copyToolbarButton(
                    tokens,
                    icon: LucideIcons300.arrowLeftRight,
                    label: context.l10n.terminalExpandSelection,
                    onTap: () =>
                        unawaited(_session.expandSelectionToEndOfLine()),
                  ),
                  _copyToolbarButton(
                    tokens,
                    icon: LucideIcons300.x,
                    label: context.l10n.terminalClearSelection,
                    onTap: () => unawaited(_session.clearCopyMode()),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }

  Widget _copyToolbarButton(
    AnywhereTokens tokens, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool primary = false,
  }) {
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 14,
                color: primary ? tokens.signalDone : tokens.fgSecondary,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: AnywhereTypography.microMeta(tokens).copyWith(
                  color: primary ? tokens.signalDone : tokens.fgPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectionHandle extends StatelessWidget {
  const _SelectionHandle({
    required this.color,
    required this.tooltip,
    required this.onDragDelta,
  });

  final Color color;
  final String tooltip;
  final ValueChanged<Offset> onDragDelta;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: tooltip,
      child: GestureDetector(
        onPanUpdate: (details) => onDragDelta(details.delta),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Align(
            alignment: Alignment.topLeft,
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: AnywhereTokens.of(context).bgCanvas,
                  width: 2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
