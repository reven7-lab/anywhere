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

  void _showError(BuildContext context, Object err) {
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final tokens = AnywhereTokens.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: tokens.bgSurfaceRaised,
          content: Text(
            '$err',
            style: AnywhereTypography.microMeta(tokens).copyWith(
              color: tokens.signalDanger,
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
  }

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
      if (context.mounted) _showError(context, err);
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
      if (context.mounted) _showError(context, err);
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
  final TextEditingController _textCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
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

  ComposeCommandCatalog get _catalog =>
      widget.commandCatalog ?? ComposeCommandCatalog.shared;

  ({String? spaceFolder, String agentKey}) _resolveTerminalContext() {
    final snapshot = widget.controller.snapshot;
    final paneCtx = resolvePaneByTerminal(
      snapshot,
      widget.machineId,
      widget.terminalAddr,
    );
    final inbox =
        paneCtx != null ? inboxItemsByPane(snapshot)[paneCtx.pane.id] : null;
    final agentKey = normalizeAgentKey(
      inbox?.program.key,
      paneCtx?.pane.name,
    );
    return (spaceFolder: paneCtx?.space.folder, agentKey: agentKey);
  }

  @override
  void initState() {
    super.initState();
    _textCtrl.addListener(_refreshActiveSuggestions);
    _loadDraft();
    _initCommands();
    _speechSub = widget.controller.platform.speechDictation.events.listen(
      _onSpeechEvent,
    );
  }

  @override
  void didUpdateWidget(covariant FloatingComposeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.machineId != widget.machineId ||
        oldWidget.terminalAddr != widget.terminalAddr ||
        oldWidget.commandCatalog != widget.commandCatalog) {
      if (oldWidget.machineId != widget.machineId ||
          oldWidget.terminalAddr != widget.terminalAddr) {
        _uploadedPaths.clear();
        _sendError = null;
      }
      _loadDraft();
      _initCommands();
    }
  }

  void _initCommands() {
    final ctx = _resolveTerminalContext();
    _commands = _catalog.peek(
      machineId: widget.machineId,
      spaceFolder: ctx.spaceFolder,
      agentKey: ctx.agentKey,
    );
    _recomputeFiltered();
    unawaited(_syncCommands(forceRefresh: false));
  }

  Future<void> _syncCommands({required bool forceRefresh}) async {
    final ctx = _resolveTerminalContext();
    final targetMachine = widget.machineId;
    final targetAddr = widget.terminalAddr;
    if (mounted) {
      setState(() => _syncingCommands = true);
    }
    try {
      final synced = await _catalog.sync(
        client: widget.controller.client,
        machineId: targetMachine,
        spaceFolder: ctx.spaceFolder,
        agentKey: ctx.agentKey,
        forceRefresh: forceRefresh,
      );
      if (!mounted ||
          widget.machineId != targetMachine ||
          widget.terminalAddr != targetAddr) {
        return;
      }
      setState(() {
        _commands = synced;
        _syncingCommands = false;
        _recomputeFiltered();
      });
    } catch (_) {
      if (mounted) {
        setState(() => _syncingCommands = false);
      }
    }
  }

  void _recomputeFiltered() {
    final sel = _textCtrl.selection;
    final cursor = sel.isValid && sel.isCollapsed
        ? sel.baseOffset
        : _textCtrl.text.length;
    final trigger = detectCommandTrigger(_textCtrl.text, cursor);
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
    if (mounted &&
        (prevTrigger?.prefix != _activeTrigger?.prefix ||
            prevTrigger?.query != _activeTrigger?.query ||
            prevCount != _filteredCommands.length ||
            prevFirst != nextFirst)) {
      setState(() {});
    }
  }

  void _selectSuggestion(ComposeCommandSuggestion item) {
    final trigger = _activeTrigger;
    if (trigger == null) return;
    HapticFeedback.selectionClick();
    final updated = applyCommandSuggestion(_textCtrl.value, trigger, item);
    _textCtrl.value = updated;
    _onTextChanged(updated.text);
    _focusNode.requestFocus();
  }

  Future<void> _loadDraft() async {
    _loadingDraft = true;
    final saved = await widget.controller.client.getComposeDraft(
      machineId: widget.machineId,
      terminalAddr: widget.terminalAddr,
    );
    if (!mounted) return;
    _loadingDraft = false;
    if (saved != null && saved.isNotEmpty) {
      _textCtrl.text = saved;
      _textCtrl.selection = TextSelection.collapsed(offset: saved.length);
      setState(() => _draftSaved = true);
    }
  }

  void _onTextChanged(String value) {
    if (_loadingDraft) return;
    if (_draftSaved || _sendError != null) {
      setState(() {
        _draftSaved = false;
        _sendError = null;
      });
    }
    _draftDebounce?.cancel();
    _draftDebounce = Timer(const Duration(milliseconds: 350), () async {
      await widget.controller.client.saveComposeDraft(
        machineId: widget.machineId,
        terminalAddr: widget.terminalAddr,
        text: value,
      );
      if (mounted) {
        setState(() => _draftSaved = value.isNotEmpty);
      }
    });
  }

  void _onSpeechEvent(SpeechDictationEvent event) {
    if (!mounted) return;
    setState(() {
      _speechState = event.state;
      _partialTranscript = event.partialText;
      _speechError = event.errorMessage;
    });
    if (event.finalText.trim().isNotEmpty) {
      _appendText(event.finalText.trim());
    }
  }

  void _appendText(String snippet) {
    final current = _textCtrl.text;
    final spacer =
        current.isEmpty || current.endsWith(' ') || current.endsWith('\n')
            ? ''
            : ' ';
    final updated = '$current$spacer$snippet';
    _textCtrl.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: updated.length),
      composing: TextRange.empty,
    );
    _onTextChanged(updated);
    _focusNode.requestFocus();
  }

  Future<void> _pasteClipboard() async {
    HapticFeedback.selectionClick();
    final clip = await widget.controller.platform.mediaAndClipboard
        .readClipboardText();
    if (clip != null && clip.isNotEmpty && mounted) {
      _appendText(clip);
    }
  }

  Future<void> _toggleVoiceDictation() async {
    final speech = widget.controller.platform.speechDictation;
    if (_speechState == SpeechDictationState.listening ||
        _speechState == SpeechDictationState.processing) {
      await speech.stopListening();
      return;
    }
    final prefs = widget.controller.snapshot?.preferences;
    if (prefs?.voiceEngine == FfiVoiceEngine.disabled) {
      setState(
        () => _speechError = context.l10n.composeVoiceDisabled,
      );
      return;
    }
    var granted = await speech.hasMicrophonePermission();
    if (!granted) {
      granted = await speech.requestMicrophonePermission();
    }
    if (!granted) {
      if (mounted) {
        setState(() {
          _speechState = SpeechDictationState.permissionDenied;
          _speechError = context.l10n.composeMicPermission;
        });
      }
      return;
    }
    final mode = prefs?.voiceEngine == FfiVoiceEngine.offlineWhisper
        ? SpeechDictationMode.offline
        : SpeechDictationMode.system;
    await speech.startListening(mode: mode);
  }

  Future<void> _pickPhoto() async {
    final picked = await widget.controller.platform.mediaAndClipboard
        .pickImage(source: ImagePickSource.gallery);
    if (picked != null && mounted) {
      setState(() {
        _attachments.add(picked);
        _sendError = null;
      });
    }
  }

  static String _formatAttachmentPath(String path) {
    if (!RegExp(r'\s').hasMatch(path)) return path;
    return "'${path.replaceAll("'", r"'\''")}'";
  }

  Future<void> _submit() async {
    if (_sending) return;
    final text = _textCtrl.text.trim();
    if (text.isEmpty && _attachments.isEmpty) return;

    setState(() {
      _sending = true;
      _sendError = null;
    });
    _draftDebounce?.cancel();
    if (_speechState == SpeechDictationState.listening) {
      await widget.controller.platform.speechDictation.stopListening();
    }
    try {
      final paths = <String>[];
      for (final file in _attachments) {
        var remotePath = _uploadedPaths[file];
        if (remotePath == null) {
          final put = await widget.controller.client.pasteTerminalImage(
            machineId: widget.machineId,
            terminalAddr: widget.terminalAddr,
            filename: file.filename,
            bytes: file.bytes,
            pastePath: false,
          );
          if (put.path.isEmpty) {
            throw StateError(
              'Attachment upload returned an empty path for ${file.filename}',
            );
          }
          remotePath = put.path;
          _uploadedPaths[file] = remotePath;
        }
        paths.add(_formatAttachmentPath(remotePath));
      }
      // One send carries the attachment paths and the typed text together so the
      // uploaded path is not treated as an unsent human draft in the terminal.
      final message = <String>[...paths, if (text.isNotEmpty) text].join(' ');
      if (message.isNotEmpty) {
        await widget.controller.client.sendTerminalText(
          machineId: widget.machineId,
          terminalAddr: widget.terminalAddr,
          text: message,
          force: true,
        );
      }
      // Draft deletion is already performed on send; keep best-effort so a local
      // store error never tricks the user into resending a delivered message.
      try {
        await widget.controller.client.saveComposeDraft(
          machineId: widget.machineId,
          terminalAddr: widget.terminalAddr,
          text: '',
        );
      } catch (_) {}
      if (!mounted) return;
      _textCtrl.clear();
      _attachments.clear();
      _uploadedPaths.clear();
      widget.onClose();
    } catch (err) {
      if (mounted) {
        setState(() => _sendError = '$err');
      }
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  @override
  void dispose() {
    _draftDebounce?.cancel();
    _speechSub?.cancel();
    if (_speechState == SpeechDictationState.listening) {
      unawaited(widget.controller.platform.speechDictation.cancelListening());
    }
    _textCtrl.removeListener(_refreshActiveSuggestions);
    _textCtrl.dispose();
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
    final trigger = _activeTrigger;
    if (trigger == null) return const SizedBox.shrink();
    if (_filteredCommands.isEmpty && !_syncingCommands) {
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
                if (_syncingCommands) ...<Widget>[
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
                  onPressed: _syncingCommands
                      ? null
                      : () => unawaited(_syncCommands(forceRefresh: true)),
                ),
              ],
            ),
          ),
          if (_filteredCommands.isNotEmpty) ...<Widget>[
            Divider(height: 1, color: tokens.borderHairline),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 160),
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: _filteredCommands.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  indent: 10,
                  endIndent: 10,
                  color: tokens.borderHairline,
                ),
                itemBuilder: (context, index) {
                  final item = _filteredCommands[index];
                  return InkWell(
                    onTap: () => _selectSuggestion(item),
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
    final tokens = AnywhereTokens.of(context);
    final screenH = MediaQuery.sizeOf(context).height;
    final maxCardHeight = math.max(176.0, screenH * 0.54);
    final isListening = _speechState == SpeechDictationState.listening;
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
                if (_attachments.isNotEmpty) ...<Widget>[
                  SizedBox(
                    height: 60,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _attachments.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final item = _attachments[index];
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
                                        setState(() {
                                          final removed =
                                              _attachments.removeAt(index);
                                          _uploadedPaths.remove(removed);
                                          _sendError = null;
                                        });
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
                  controller: _textCtrl,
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
                  onChanged: _onTextChanged,
                ),
                if (_sendError != null) ...<Widget>[
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _sendError!,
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
                      onPressed: () => unawaited(_pasteClipboard()),
                      iconColor: tokens.fgSecondary,
                      iconSize: 19,
                    ),
                    InstrumentIconButton(
                      icon: LucideIcons300.paperclip,
                      tooltip: context.l10n.composeAttachImage,
                      onPressed: () => unawaited(_pickPhoto()),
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
                    _CircleActionButton(
                      key: const Key('compose-mic-btn'),
                      icon: LucideIcons300.mic,
                      tooltip: context.l10n.composeVoice,
                      backgroundColor: isListening
                          ? tokens.badgeFill
                          : Colors.transparent,
                      foregroundColor: isListening
                          ? tokens.badgeForeground
                          : tokens.fgSecondary,
                      onTap: () => unawaited(_toggleVoiceDictation()),
                    ),
                    _CircleActionButton(
                      key: const Key('compose-send-btn'),
                      icon: LucideIcons300.arrowUp,
                      tooltip: context.l10n.composeSend,
                      backgroundColor: tokens.accentButton,
                      foregroundColor: tokens.onAccent,
                      onTap: _sending ? null : () => unawaited(_submit()),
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
    if (isListening || _partialTranscript.isNotEmpty) {
      return Text(
        _partialTranscript.isNotEmpty
            ? _partialTranscript
            : context.l10n.composeListening,
        style: AnywhereTypography.microMeta(tokens).copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          color: listeningColor,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    if (_speechError != null) {
      return Text(
        _speechError!,
        style: AnywhereTypography.microMeta(tokens).copyWith(
          color: tokens.signalDanger,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    if (_draftSaved) {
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

class _CircleActionButton extends StatelessWidget {
  const _CircleActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap != null
                ? () {
                    HapticFeedback.selectionClick();
                    onTap?.call();
                  }
                : null,
            borderRadius: BorderRadius.circular(999),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Center(
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: backgroundColor,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    icon,
                    size: 18,
                    color: foregroundColor,
                    semanticLabel: '',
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
