import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/snapshot_queries.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import '../../l10n/l10n.dart';
import 'compose_command_suggestions.dart';

/// Unified matte pill Key Bar sitting seamlessly on the terminal background,
/// with swipeable pages, sticky Ctrl/Alt modifiers, and circular Direct
/// Keyboard + Compose buttons.
class TactileKeyBar extends StatefulWidget {
  const TactileKeyBar({
    super.key,
    required this.controller,
    required this.machineId,
    required this.terminalAddr,
    required this.directKeyboardActive,
    required this.composeOpen,
    required this.onToggleDirectKeyboard,
    required this.onToggleCompose,
  });

  final AnywhereController controller;
  final String machineId;
  final String terminalAddr;
  final bool directKeyboardActive;
  final bool composeOpen;
  final VoidCallback onToggleDirectKeyboard;
  final VoidCallback onToggleCompose;

  @override
  State<TactileKeyBar> createState() => _TactileKeyBarState();
}

class _TactileKeyBarState extends State<TactileKeyBar> {
  final PageController _pageCtrl = PageController();
  int _pageIndex = 0;
  bool _ctrlArmed = false;
  bool _altArmed = false;

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  String _applyStickyMods(String key) {
    if (key.contains('+')) return key;
    final mods = <String>[
      if (_ctrlArmed) 'ctrl',
      if (_altArmed) 'alt',
    ];
    if (mods.isEmpty) return key;
    return '${mods.join('+')}+$key';
  }

  Future<void> _sendKeys(List<String> keys) async {
    HapticFeedback.lightImpact();
    final mapped = keys.map(_applyStickyMods).toList(growable: false);
    if (_ctrlArmed || _altArmed) {
      setState(() {
        _ctrlArmed = false;
        _altArmed = false;
      });
    }
    await widget.controller.client.sendTerminalKeys(
      machineId: widget.machineId,
      terminalAddr: widget.terminalAddr,
      keys: mapped,
    );
  }

  void _goToPage(int index) {
    final clamped = index.clamp(0, 1);
    setState(() => _pageIndex = clamped);
    if (_pageCtrl.hasClients) {
      final duration = Motion.of(context).short;
      if (duration == Duration.zero) {
        _pageCtrl.jumpToPage(clamped);
      } else {
        unawaited(
          _pageCtrl.animateToPage(
            clamped,
            duration: duration,
            curve: Motion.change,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);

    return Container(
      key: const Key('keybar-strip'),
      height: 52,
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border(top: BorderSide(color: tokens.borderHairline)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final showDpadShortcut = constraints.maxWidth >= 300;
                return SizedBox(
                  key: const Key('keybar-pill'),
                  height: 52,
                  child: Stack(
                    children: <Widget>[
                      PageView(
                        key: const Key('keybar-pageview'),
                        controller: _pageCtrl,
                        onPageChanged: (index) =>
                            setState(() => _pageIndex = index),
                        children: <Widget>[
                          _buildPageOne(
                            tokens,
                            showDpadShortcut: showDpadShortcut,
                          ),
                          _buildPageTwo(tokens),
                        ],
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 4,
                        child: Semantics(
                          button: true,
                          label: context.l10n.keybarSwitchPage,
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              _goToPage(_pageIndex == 0 ? 1 : 0);
                            },
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List<Widget>.generate(2, (i) {
                                final active = i == _pageIndex;
                                return AnimatedContainer(
                                  duration: Motion.of(context).micro,
                                  width: active ? 12 : 4,
                                  height: 3,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? tokens.fgPrimary
                                        : tokens.borderTopHighlight,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          Container(width: 1, height: 24, color: tokens.borderHairline),
          InstrumentIconButton(
            key: const Key('keybar-keyboard-btn'),
            icon: LucideIcons300.keyboard,
            tooltip: context.l10n.keybarDirectKeyboard,
            onPressed: widget.onToggleDirectKeyboard,
            active: widget.directKeyboardActive,
            circular: false,
            visualSize: 40,
            iconSize: 20,
          ),
          InstrumentIconButton(
            key: const Key('keybar-compose-btn'),
            icon: LucideIcons300.pencil,
            tooltip: widget.composeOpen
                ? context.l10n.composeClose
                : context.l10n.composeOpen,
            onPressed: widget.onToggleCompose,
            active: widget.composeOpen,
            circular: false,
            visualSize: 40,
            iconSize: 20,
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _buildPageOne(
    AnywhereTokens tokens, {
    required bool showDpadShortcut,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: <Widget>[
          _PillKeyItem(
            label: 'esc',
            tooltip: context.l10n.keybarEscape,
            onTap: () => unawaited(_sendKeys(const <String>['escape'])),
          ),
          _PillKeyItem(
            label: 'ctrl',
            tooltip: context.l10n.keybarControl,
            active: _ctrlArmed,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _ctrlArmed = !_ctrlArmed);
            },
          ),
          _PillKeyItem(
            label: 'alt',
            tooltip: context.l10n.keybarAlt,
            active: _altArmed,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _altArmed = !_altArmed);
            },
          ),
          _PillKeyItem(
            label: 'tab',
            tooltip: context.l10n.keybarTab,
            onTap: () => unawaited(_sendKeys(const <String>['tab'])),
          ),
          _PillKeyItem(
            label: '⇧tab',
            tooltip: context.l10n.keybarShiftTab,
            onTap: () => unawaited(_sendKeys(const <String>['shift+tab'])),
          ),
          if (showDpadShortcut)
            _PillKeyItem(
              label: 'arrows',
              tooltip: context.l10n.keybarArrows,
              icon: LucideIcons300.move,
              onTap: () => _goToPage(1),
            ),
          _PillKeyItem(
            label: '^C',
            tooltip: 'Ctrl+C',
            onTap: () => unawaited(_sendKeys(const <String>['ctrl+c'])),
          ),
        ],
      ),
    );
  }

  Widget _buildPageTwo(AnywhereTokens tokens) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: <Widget>[
          _PillKeyItem(
            label: '←',
            tooltip: context.l10n.keybarLeft,
            icon: LucideIcons300.arrowLeft,
            onTap: () => unawaited(_sendKeys(const <String>['left'])),
          ),
          _PillKeyItem(
            label: '↓',
            tooltip: context.l10n.keybarDown,
            icon: LucideIcons300.arrowDown,
            onTap: () => unawaited(_sendKeys(const <String>['down'])),
          ),
          _PillKeyItem(
            label: '↑',
            tooltip: context.l10n.keybarUp,
            icon: LucideIcons300.arrowUp,
            onTap: () => unawaited(_sendKeys(const <String>['up'])),
          ),
          _PillKeyItem(
            label: '→',
            tooltip: context.l10n.keybarRight,
            icon: LucideIcons300.arrowRight,
            onTap: () => unawaited(_sendKeys(const <String>['right'])),
          ),
          _PillKeyItem(
            label: '↵',
            tooltip: context.l10n.keybarReturn,
            icon: LucideIcons300.cornerDownLeft,
            accent: true,
            onTap: () => unawaited(_sendKeys(const <String>['enter'])),
          ),
        ],
      ),
    );
  }
}

class _PillKeyItem extends StatelessWidget {
  const _PillKeyItem({
    required this.label,
    required this.tooltip,
    required this.onTap,
    this.icon,
    this.active = false,
    this.accent = false,
  });

  final String label;
  final String tooltip;
  final VoidCallback onTap;
  final IconData? icon;
  final bool active;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final fg = (active || accent) ? tokens.fgPrimary : tokens.fgSecondary;

    return Expanded(
      child: Semantics(
        button: true,
        selected: active,
        label: tooltip,
        child: Tooltip(
          message: tooltip,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 52,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      decoration: active
                          ? BoxDecoration(
                              color: tokens.navIndicator,
                              borderRadius: BorderRadius.circular(8),
                            )
                          : null,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: icon != null
                            ? Icon(icon, size: 15, color: fg, semanticLabel: '')
                            : Text(
                                label,
                                style: AnywhereTypography.terminalMono(
                                  color: fg,
                                  fontSize: 13,
                                  fontWeight: (active || accent)
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  height: 1.0,
                                ),
                                maxLines: 1,
                                softWrap: false,
                              ),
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
}

/// Amber strip above the Key Bar while the agent waits on the user: one tap
/// answers a numbered menu (`1`-`3`), declines it (`esc`), or opens Compose.
class AnswerStrip extends StatelessWidget {
  const AnswerStrip({
    super.key,
    required this.controller,
    required this.machineId,
    required this.terminalAddr,
    required this.onReply,
  });

  final AnywhereController controller;
  final String machineId;
  final String terminalAddr;
  final VoidCallback onReply;

  Future<void> _sendText(BuildContext context, String text) async {
    HapticFeedback.lightImpact();
    try {
      await controller.client.sendTerminalText(
        machineId: machineId,
        terminalAddr: terminalAddr,
        text: text,
        force: true,
      );
    } catch (err) {
      if (context.mounted) showHerdrSnackBar(context, '$err', isError: true);
    }
  }

  Future<void> _sendEscape(BuildContext context) async {
    HapticFeedback.lightImpact();
    try {
      await controller.client.sendTerminalKeys(
        machineId: machineId,
        terminalAddr: terminalAddr,
        keys: const <String>['escape'],
      );
    } catch (err) {
      if (context.mounted) showHerdrSnackBar(context, '$err', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final amber = tokens.signalNeedsYou;

    Widget key(String label, String tooltip, VoidCallback onTap) {
      return Semantics(
        button: true,
        label: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: ExcludeSemantics(
            child: SizedBox(
              width: 40,
              height: 48,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: AnywhereTypography.terminalMono(
                      color: amber,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 1.0,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      key: const Key('answer-strip'),
      height: 52,
      padding: const EdgeInsets.only(left: 16, right: 8),
      decoration: BoxDecoration(
        color: tokens.signalNeedsYouBg,
        border: Border(top: BorderSide(color: amber.withValues(alpha: 0.4))),
      ),
      child: Material(
        color: Colors.transparent,
        child: Row(
          children: <Widget>[
            InstrumentStatusDot(color: amber, size: 7),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.l10n.statusNeedsYou.toUpperCase(),
                style: AnywhereTypography.sectionKicker(
                  tokens,
                ).copyWith(color: amber),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            key(
              '1',
              context.l10n.keybarAnswer(1),
              () => unawaited(_sendText(context, '1')),
            ),
            key(
              '2',
              context.l10n.keybarAnswer(2),
              () => unawaited(_sendText(context, '2')),
            ),
            key(
              '3',
              context.l10n.keybarAnswer(3),
              () => unawaited(_sendText(context, '3')),
            ),
            key(
              'esc',
              context.l10n.keybarDeclineEscape,
              () => unawaited(_sendEscape(context)),
            ),
            const SizedBox(width: 6),
            Semantics(
              button: true,
              label: context.l10n.composeReply,
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onReply();
                },
                borderRadius: BorderRadius.circular(10),
                child: ExcludeSemantics(
                  child: SizedBox(
                    height: 48,
                    child: Center(
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: tokens.badgeFill,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            context.l10n.composeReply,
                            maxLines: 1,
                            softWrap: false,
                            style: AnywhereTypography.cardPrimary(tokens)
                                .copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.badgeForeground,
                                ),
                          ),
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
    );
  }
}

/// Headless controller owning Compose draft loading/saving, idempotent
/// attachment uploads, voice dictation state, command suggestions, and
/// monotonic target-generation isolation across Terminal switches.
class ComposeSessionController extends ChangeNotifier {
  ComposeSessionController({
    required this.controller,
    required this._machineId,
    required this._terminalAddr,
    ComposeCommandCatalog? commandCatalog,
    this.onRequestFocus,
  }) : _catalog = commandCatalog ?? ComposeCommandCatalog.shared {
    textController.addListener(_refreshActiveSuggestions);
    _speechSub = controller.platform.speechDictation.events.listen(
      _onSpeechEvent,
    );
    unawaited(loadDraft());
    _initCommands();
  }

  final AnywhereController controller;
  final VoidCallback? onRequestFocus;
  final TextEditingController textController = TextEditingController();

  String _machineId;
  String _terminalAddr;
  ComposeCommandCatalog _catalog;
  int _targetGeneration = 0;
  bool _disposed = false;

  final List<PickedFile> _attachments = <PickedFile>[];
  final Map<PickedFile, String> _uploadedPaths =
      Map<PickedFile, String>.identity();

  Timer? _draftDebounce;
  bool _draftSaved = false;
  bool _sending = false;
  bool _loadingDraft = true;

  StreamSubscription<SpeechDictationEvent>? _speechSub;
  SpeechDictationState _speechState = SpeechDictationState.idle;
  String _partialTranscript = '';
  String? _speechError;
  String? _sendError;

  List<ComposeCommandSuggestion> _commands = const <ComposeCommandSuggestion>[];
  List<ComposeCommandSuggestion> _filteredCommands =
      const <ComposeCommandSuggestion>[];
  CommandTrigger? _activeTrigger;
  bool _syncingCommands = false;

  String get machineId => _machineId;
  String get terminalAddr => _terminalAddr;
  List<PickedFile> get attachments =>
      List<PickedFile>.unmodifiable(_attachments);
  bool get draftSaved => _draftSaved;
  bool get sending => _sending;
  bool get loadingDraft => _loadingDraft;
  SpeechDictationState get speechState => _speechState;
  String get partialTranscript => _partialTranscript;
  String? get speechError => _speechError;
  String? get sendError => _sendError;
  List<ComposeCommandSuggestion> get filteredCommands => _filteredCommands;
  CommandTrigger? get activeTrigger => _activeTrigger;
  bool get syncingCommands => _syncingCommands;

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  ({String? spaceFolder, String agentKey}) _resolveTerminalContext() {
    final snapshot = controller.snapshot;
    final paneCtx = resolvePaneByTerminal(snapshot, _machineId, _terminalAddr);
    final inbox =
        paneCtx != null ? inboxItemsByPane(snapshot)[paneCtx.pane.id] : null;
    final agentKey = normalizeAgentKey(inbox?.program.key, paneCtx?.pane.name);
    return (spaceFolder: paneCtx?.space.folder, agentKey: agentKey);
  }

  /// Retargets this compose session to `(machineId, terminalAddr)`, cancelling
  /// pending draft debounces and clearing target-scoped attachments and errors.
  void switchTarget(
    String machineId,
    String terminalAddr, {
    ComposeCommandCatalog? commandCatalog,
  }) {
    final nextCatalog = commandCatalog ?? ComposeCommandCatalog.shared;
    final targetChanged =
        _machineId != machineId || _terminalAddr != terminalAddr;
    final catalogChanged = !identical(_catalog, nextCatalog);
    if (!targetChanged && !catalogChanged) return;

    _catalog = nextCatalog;
    if (targetChanged) {
      _targetGeneration++;
      _draftDebounce?.cancel();
      _draftDebounce = null;
      _machineId = machineId;
      _terminalAddr = terminalAddr;
      _attachments.clear();
      _uploadedPaths.clear();
      _sendError = null;
      _draftSaved = false;
      _sending = false;
      textController.clear();
    }
    unawaited(loadDraft());
    _initCommands();
    _notify();
  }

  void _initCommands() {
    final ctx = _resolveTerminalContext();
    _commands = _catalog.peek(
      machineId: _machineId,
      spaceFolder: ctx.spaceFolder,
      agentKey: ctx.agentKey,
    );
    _recomputeFiltered();
    unawaited(syncCommands(forceRefresh: false));
  }

  Future<void> syncCommands({required bool forceRefresh}) async {
    final ctx = _resolveTerminalContext();
    final generation = _targetGeneration;
    final targetMachine = _machineId;
    _syncingCommands = true;
    _notify();
    try {
      final synced = await _catalog.sync(
        client: controller.client,
        machineId: targetMachine,
        spaceFolder: ctx.spaceFolder,
        agentKey: ctx.agentKey,
        forceRefresh: forceRefresh,
      );
      if (_disposed || generation != _targetGeneration) return;
      _commands = synced;
      _syncingCommands = false;
      _recomputeFiltered();
      _notify();
    } catch (_) {
      if (!_disposed && generation == _targetGeneration) {
        _syncingCommands = false;
        _notify();
      }
    }
  }

  void _recomputeFiltered() {
    final sel = textController.selection;
    final cursor = sel.isValid && sel.isCollapsed
        ? sel.baseOffset
        : textController.text.length;
    final trigger = detectCommandTrigger(textController.text, cursor);
    _activeTrigger = trigger;
    _filteredCommands = trigger == null
        ? const <ComposeCommandSuggestion>[]
        : filterCommandSuggestions(_commands, trigger);
  }

  void _refreshActiveSuggestions() {
    final prevTrigger = _activeTrigger;
    final prevCount = _filteredCommands.length;
    final prevFirst =
        _filteredCommands.isEmpty ? null : _filteredCommands.first.insertText;
    _recomputeFiltered();
    final nextFirst =
        _filteredCommands.isEmpty ? null : _filteredCommands.first.insertText;
    if (prevTrigger?.prefix != _activeTrigger?.prefix ||
        prevTrigger?.query != _activeTrigger?.query ||
        prevCount != _filteredCommands.length ||
        prevFirst != nextFirst) {
      _notify();
    }
  }

  void selectSuggestion(ComposeCommandSuggestion item) {
    final trigger = _activeTrigger;
    if (trigger == null) return;
    final updated = applyCommandSuggestion(textController.value, trigger, item);
    textController.value = updated;
    onTextChanged(updated.text);
    onRequestFocus?.call();
  }

  Future<void> loadDraft() async {
    final generation = _targetGeneration;
    final targetMachine = _machineId;
    final targetAddr = _terminalAddr;
    _loadingDraft = true;
    final saved = await controller.client.getComposeDraft(
      machineId: targetMachine,
      terminalAddr: targetAddr,
    );
    if (_disposed || generation != _targetGeneration) return;
    _loadingDraft = false;
    if (saved != null && saved.isNotEmpty) {
      textController.value = TextEditingValue(
        text: saved,
        selection: TextSelection.collapsed(offset: saved.length),
        composing: TextRange.empty,
      );
      _draftSaved = true;
    } else {
      textController.clear();
      _draftSaved = false;
    }
    _notify();
  }

  void onTextChanged(String value) {
    if (_loadingDraft) return;
    if (_draftSaved || _sendError != null) {
      _draftSaved = false;
      _sendError = null;
      _notify();
    }
    _draftDebounce?.cancel();
    final generation = _targetGeneration;
    final targetMachine = _machineId;
    final targetAddr = _terminalAddr;
    _draftDebounce = Timer(const Duration(milliseconds: 350), () async {
      await controller.client.saveComposeDraft(
        machineId: targetMachine,
        terminalAddr: targetAddr,
        text: value,
      );
      if (!_disposed && generation == _targetGeneration) {
        _draftSaved = value.isNotEmpty;
        _notify();
      }
    });
  }

  void _onSpeechEvent(SpeechDictationEvent event) {
    if (_disposed) return;
    _speechState = event.state;
    _partialTranscript = event.partialText;
    _speechError = event.errorMessage;
    _notify();
    if (event.finalText.trim().isNotEmpty) {
      appendText(event.finalText.trim());
    }
  }

  void appendText(String snippet) {
    final current = textController.text;
    final spacer =
        current.isEmpty || current.endsWith(' ') || current.endsWith('\n')
            ? ''
            : ' ';
    final updated = '$current$spacer$snippet';
    textController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: updated.length),
      composing: TextRange.empty,
    );
    onTextChanged(updated);
    onRequestFocus?.call();
  }

  Future<void> pasteClipboard() async {
    final generation = _targetGeneration;
    final clip = await controller.platform.mediaAndClipboard
        .readClipboardText();
    if (_disposed || generation != _targetGeneration) return;
    if (clip != null && clip.isNotEmpty) {
      appendText(clip);
    }
  }

  Future<void> toggleVoiceDictation({
    required String voiceDisabledMessage,
    required String micPermissionMessage,
  }) async {
    final speech = controller.platform.speechDictation;
    if (_speechState == SpeechDictationState.listening ||
        _speechState == SpeechDictationState.processing) {
      await speech.stopListening();
      return;
    }
    final prefs = controller.snapshot?.preferences;
    if (prefs?.voiceEngine == FfiVoiceEngine.disabled) {
      _speechError = voiceDisabledMessage;
      _notify();
      return;
    }
    var granted = await speech.hasMicrophonePermission();
    if (!granted) {
      granted = await speech.requestMicrophonePermission();
    }
    if (!granted) {
      if (!_disposed) {
        _speechState = SpeechDictationState.permissionDenied;
        _speechError = micPermissionMessage;
        _notify();
      }
      return;
    }
    final mode = prefs?.voiceEngine == FfiVoiceEngine.offlineWhisper
        ? SpeechDictationMode.offline
        : SpeechDictationMode.system;
    await speech.startListening(mode: mode);
  }

  void addAttachment(PickedFile file) {
    _attachments.add(file);
    _sendError = null;
    _notify();
  }

  void removeAttachmentAt(int index) {
    final removed = _attachments.removeAt(index);
    _uploadedPaths.remove(removed);
    _sendError = null;
    _notify();
  }

  Future<void> pickPhoto() async {
    final generation = _targetGeneration;
    final picked = await controller.platform.mediaAndClipboard
        .pickImage(source: ImagePickSource.gallery);
    if (_disposed || generation != _targetGeneration || picked == null) return;
    addAttachment(picked);
  }

  static String _formatAttachmentPath(String path) {
    if (!RegExp(r'\s').hasMatch(path)) return path;
    return "'${path.replaceAll("'", r"'\''")}'";
  }

  /// Uploads pending attachments idempotently and sends them with the typed
  /// prompt to the Terminal snapshotted at call time. Returns `true` when sent
  /// while still targeting the same Terminal.
  Future<bool> submit() async {
    if (_sending) return false;
    final text = textController.text.trim();
    if (text.isEmpty && _attachments.isEmpty) return false;

    final generation = _targetGeneration;
    final targetMachine = _machineId;
    final targetAddr = _terminalAddr;
    final files = List<PickedFile>.of(_attachments);
    final cachedPaths = Map<PickedFile, String>.identity()
      ..addAll(_uploadedPaths);

    _sending = true;
    _sendError = null;
    _notify();
    _draftDebounce?.cancel();
    _draftDebounce = null;
    if (_speechState == SpeechDictationState.listening) {
      await controller.platform.speechDictation.stopListening();
    }
    if (_disposed || generation != _targetGeneration) return false;

    try {
      final paths = <String>[];
      for (final file in files) {
        var remotePath = cachedPaths[file];
        if (remotePath == null) {
          final put = await controller.client.pasteTerminalImage(
            machineId: targetMachine,
            terminalAddr: targetAddr,
            filename: file.filename,
            bytes: file.bytes,
            pastePath: false,
          );
          if (_disposed || generation != _targetGeneration) return false;
          if (put.path.isEmpty) {
            throw StateError(
              'Attachment upload returned an empty path for ${file.filename}',
            );
          }
          remotePath = put.path;
          cachedPaths[file] = remotePath;
          _uploadedPaths[file] = remotePath;
        }
        paths.add(_formatAttachmentPath(remotePath));
      }
      if (_disposed || generation != _targetGeneration) return false;

      // One send carries the attachment paths and the typed text together so the
      // uploaded path is not treated as an unsent human draft in the terminal.
      final message = <String>[...paths, if (text.isNotEmpty) text].join(' ');
      if (message.isNotEmpty) {
        await controller.client.sendTerminalText(
          machineId: targetMachine,
          terminalAddr: targetAddr,
          text: message,
          force: true,
        );
      }
      // Draft deletion is already performed on send; keep best-effort so a local
      // store error never tricks the user into resending a delivered message.
      try {
        await controller.client.saveComposeDraft(
          machineId: targetMachine,
          terminalAddr: targetAddr,
          text: '',
        );
      } catch (_) {}
      if (_disposed || generation != _targetGeneration) return false;
      textController.clear();
      _attachments.clear();
      _uploadedPaths.clear();
      _draftSaved = false;
      _notify();
      return true;
    } catch (err) {
      if (!_disposed && generation == _targetGeneration) {
        _sendError = '$err';
        _notify();
      }
      return false;
    } finally {
      if (!_disposed && generation == _targetGeneration) {
        _sending = false;
        _notify();
      }
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _draftDebounce?.cancel();
    _speechSub?.cancel();
    if (_speechState == SpeechDictationState.listening) {
      unawaited(controller.platform.speechDictation.cancelListening());
    }
    textController.removeListener(_refreshActiveSuggestions);
    textController.dispose();
    super.dispose();
  }
}

/// Raised compose panel above the Key Bar: attachment thumbnails, borderless
/// editor, clipboard paste, image attach, dictation, and an inverted Send circle.
class FloatingComposeCard extends StatefulWidget {
  const FloatingComposeCard({
    super.key,
    required this.controller,
    required this.machineId,
    required this.terminalAddr,
    required this.onClose,
    this.commandCatalog,
  });

  final AnywhereController controller;
  final String machineId;
  final String terminalAddr;
  final VoidCallback onClose;
  final ComposeCommandCatalog? commandCatalog;

  @override
  State<FloatingComposeCard> createState() => _FloatingComposeCardState();
}

class _FloatingComposeCardState extends State<FloatingComposeCard> {
  final FocusNode _focusNode = FocusNode();
  late ComposeSessionController _session;

  ComposeSessionController _createSession() => ComposeSessionController(
    controller: widget.controller,
    machineId: widget.machineId,
    terminalAddr: widget.terminalAddr,
    commandCatalog: widget.commandCatalog,
    onRequestFocus: () {
      if (mounted) _focusNode.requestFocus();
    },
  );

  @override
  void initState() {
    super.initState();
    _session = _createSession();
  }

  @override
  void didUpdateWidget(covariant FloatingComposeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _session.dispose();
      _session = _createSession();
    } else if (oldWidget.machineId != widget.machineId ||
        oldWidget.terminalAddr != widget.terminalAddr ||
        oldWidget.commandCatalog != widget.commandCatalog) {
      _session.switchTarget(
        widget.machineId,
        widget.terminalAddr,
        commandCatalog: widget.commandCatalog,
      );
    }
  }

  Future<void> _submit() async {
    final sent = await _session.submit();
    if (sent && mounted) {
      widget.onClose();
    }
  }

  @override
  void dispose() {
    _session.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String _sourceLabel(BuildContext context, ComposeCommandSource source) =>
      switch (source) {
        ComposeCommandSource.project =>
          context.l10n.composeCommandSourceProject,
        ComposeCommandSource.custom =>
          context.l10n.composeCommandSourceCustom,
        ComposeCommandSource.skill => context.l10n.composeCommandSourceSkill,
        ComposeCommandSource.builtin =>
          context.l10n.composeCommandSourceBuiltin,
      };

  Widget _buildCommandSuggestions(BuildContext context, AnywhereTokens tokens) {
    final trigger = _session.activeTrigger;
    final filtered = _session.filteredCommands;
    final syncing = _session.syncingCommands;
    if (trigger == null) return const SizedBox.shrink();
    if (filtered.isEmpty && !syncing) {
      return const SizedBox.shrink();
    }
    final title = trigger.prefix == r'$'
        ? context.l10n.composeSkillsTitle
        : context.l10n.composeCommandsTitle;

    return Container(
      key: const Key('compose-command-suggestions'),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.borderHairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
            child: Row(
              children: <Widget>[
                Text(
                  title.toUpperCase(),
                  style: AnywhereTypography.sectionKicker(tokens),
                ),
                if (syncing) ...<Widget>[
                  const SizedBox(width: 8),
                  InstrumentSpinner(size: 11, color: tokens.fgMuted),
                  const SizedBox(width: 5),
                  Text(
                    context.l10n.composeSyncingCommands,
                    style: AnywhereTypography.microMeta(tokens).copyWith(
                      fontSize: 10.5,
                    ),
                  ),
                ],
                const Spacer(),
                InstrumentIconButton(
                  key: const Key('compose-commands-refresh-btn'),
                  icon: LucideIcons300.refreshCw,
                  tooltip: context.l10n.composeRefreshCommands,
                  visualSize: 32,
                  iconSize: 14,
                  iconColor: tokens.fgMuted,
                  onPressed: syncing
                      ? null
                      : () => unawaited(
                            _session.syncCommands(forceRefresh: true),
                          ),
                ),
              ],
            ),
          ),
          if (filtered.isNotEmpty) ...<Widget>[
            Divider(height: 1, color: tokens.borderHairline),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 160),
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: filtered.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  indent: 10,
                  endIndent: 10,
                  color: tokens.borderHairline,
                ),
                itemBuilder: (context, index) {
                  final item = filtered[index];
                  return InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _session.selectSuggestion(item);
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Text(
                                    item.insertText,
                                    style: AnywhereTypography.terminalMono(
                                      color: tokens.fgPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (item.description != null &&
                                      item.description!.isNotEmpty) ...<Widget>[
                                    const SizedBox(height: 1),
                                    Text(
                                      item.description!,
                                      style: AnywhereTypography.caption(tokens),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            InstrumentBadge(
                              label: _sourceLabel(context, item.source),
                              foreground: tokens.fgMuted,
                              background: tokens.bgSurfaceHover,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _session,
      builder: (context, _) => _buildCard(context),
    );
  }

  Widget _buildCard(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final screenH = MediaQuery.sizeOf(context).height;
    final maxCardHeight = math.max(176.0, screenH * 0.54);
    final attachments = _session.attachments;
    final sendError = _session.sendError;
    final isListening = _session.speechState == SpeechDictationState.listening;
    final listeningColor = tokens.signalNeedsYou;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxCardHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
        child: Container(
          key: const Key('floating-compose-card'),
          decoration: BoxDecoration(
            color: tokens.bgSurfaceRaised,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.borderTopHighlight),
            boxShadow: instrumentFloatShadow(tokens),
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (attachments.isNotEmpty) ...<Widget>[
                  SizedBox(
                    height: 60,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: attachments.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final item = attachments[index];
                        return SizedBox(
                          width: 56,
                          height: 56,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: <Widget>[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.memory(
                                  item.bytes,
                                  width: 56,
                                  height: 56,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    width: 56,
                                    height: 56,
                                    color: tokens.bgSurfaceRaised,
                                    alignment: Alignment.center,
                                    child: Icon(
                                      LucideIcons300.image,
                                      size: 20,
                                      color: tokens.fgSecondary,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                top: -6,
                                right: -6,
                                child: Semantics(
                                  button: true,
                                  label: context.l10n.composeRemoveAttachment(item.filename),
                                  child: Tooltip(
                                    message: context.l10n.composeRemoveAttachment(
                                      item.filename,
                                    ),
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        _session.removeAttachmentAt(index);
                                      },
                                      child: SizedBox(
                                        width: 36,
                                        height: 36,
                                        child: Center(
                                          child: Container(
                                            width: 20,
                                            height: 20,
                                            decoration: BoxDecoration(
                                              color: tokens.accentButton,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: tokens.bgSurfaceRaised,
                                                width: 1.5,
                                              ),
                                            ),
                                            alignment: Alignment.center,
                                            child: Icon(
                                              LucideIcons300.x,
                                              size: 11,
                                              color: tokens.onAccent,
                                            ),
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
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                _buildCommandSuggestions(context, tokens),
                TextField(
                  controller: _session.textController,
                  focusNode: _focusNode,
                  minLines: 1,
                  maxLines: 5,
                  style: AnywhereTypography.cardSecondary(tokens).copyWith(
                    fontSize: 15,
                    color: tokens.fgPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: context.l10n.composeHint,
                    hintStyle: AnywhereTypography.cardSecondary(tokens).copyWith(
                      fontSize: 15,
                      color: tokens.fgMuted,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  ),
                  onChanged: _session.onTextChanged,
                ),
                if (sendError != null) ...<Widget>[
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        sendError,
                        key: const Key('compose-send-error'),
                        style: AnywhereTypography.microMeta(tokens).copyWith(
                          color: tokens.signalDanger,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    InstrumentIconButton(
                      icon: LucideIcons300.clipboard,
                      tooltip: context.l10n.composePaste,
                      onPressed: () => unawaited(_session.pasteClipboard()),
                      iconColor: tokens.fgSecondary,
                      iconSize: 19,
                    ),
                    InstrumentIconButton(
                      icon: LucideIcons300.paperclip,
                      tooltip: context.l10n.composeAttachImage,
                      onPressed: () => unawaited(_session.pickPhoto()),
                      iconColor: tokens.fgSecondary,
                      iconSize: 19,
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: _buildInlineStatus(
                          tokens,
                          isListening: isListening,
                          listeningColor: listeningColor,
                        ),
                      ),
                    ),
                    InstrumentIconButton(
                      key: const Key('compose-mic-btn'),
                      icon: LucideIcons300.mic,
                      tooltip: context.l10n.composeVoice,
                      filled: true,
                      circular: true,
                      visualSize: 40,
                      iconSize: 18,
                      fillColor: isListening
                          ? tokens.badgeFill
                          : Colors.transparent,
                      iconColor: isListening
                          ? tokens.badgeForeground
                          : tokens.fgSecondary,
                      onPressed: () => unawaited(
                        _session.toggleVoiceDictation(
                          voiceDisabledMessage:
                              context.l10n.composeVoiceDisabled,
                          micPermissionMessage:
                              context.l10n.composeMicPermission,
                        ),
                      ),
                    ),
                    InstrumentIconButton(
                      key: const Key('compose-send-btn'),
                      icon: LucideIcons300.arrowUp,
                      tooltip: context.l10n.composeSend,
                      filled: true,
                      circular: true,
                      visualSize: 40,
                      iconSize: 18,
                      fillColor: tokens.accentButton,
                      iconColor: tokens.onAccent,
                      onPressed:
                          _session.sending ? null : () => unawaited(_submit()),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInlineStatus(
    AnywhereTokens tokens, {
    required bool isListening,
    required Color listeningColor,
  }) {
    final partial = _session.partialTranscript;
    final speechError = _session.speechError;
    if (isListening || partial.isNotEmpty) {
      return Text(
        partial.isNotEmpty ? partial : context.l10n.composeListening,
        style: AnywhereTypography.microMeta(tokens).copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          color: listeningColor,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    if (speechError != null) {
      return Text(
        speechError,
        style: AnywhereTypography.microMeta(tokens).copyWith(
          color: tokens.signalDanger,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    if (_session.draftSaved) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          InstrumentStatusDot(color: tokens.signalPositive, size: 6),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              context.l10n.composeDraftSaved,
              key: const Key('draft-saved-label'),
              style: AnywhereTypography.microMeta(tokens),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  }
}
