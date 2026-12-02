import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';

const Set<String> _controlLabels = <String>{
  'esc',
  'ctrl',
  'alt',
  '^c',
  'tab',
  '⇧tab',
  '←',
  '↓',
  '↑',
  '→',
};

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

  List<FfiKeyBarMacro> _resolveMacros() {
    final configured = widget.controller.snapshot?.preferences.keyBarMacros ??
        const <FfiKeyBarMacro>[];
    final custom = configured
        .where((m) => !_controlLabels.contains(m.label.trim().toLowerCase()))
        .toList(growable: false);
    if (custom.isNotEmpty) return custom.take(3).toList(growable: false);
    return kDefaultQuickReplyMacros;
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

  Future<void> _runMacro(FfiKeyBarMacro macro) async {
    HapticFeedback.lightImpact();
    final text = macro.sendText;
    if (text != null && text.isNotEmpty) {
      await widget.controller.client.sendTerminalText(
        machineId: widget.machineId,
        terminalAddr: widget.terminalAddr,
        text: text,
      );
      if (macro.keys.isNotEmpty) {
        await widget.controller.client.sendTerminalKeys(
          machineId: widget.machineId,
          terminalAddr: widget.terminalAddr,
          keys: macro.keys,
        );
      }
      return;
    }
    if (macro.keys.isNotEmpty) {
      await widget.controller.client.sendTerminalKeys(
        machineId: widget.machineId,
        terminalAddr: widget.terminalAddr,
        keys: macro.keys,
      );
    }
  }

  void _goToPage(int index) {
    final clamped = index.clamp(0, 1);
    setState(() => _pageIndex = clamped);
    if (_pageCtrl.hasClients) {
      final duration = AnywhereMotion.resolve(context, AnywhereMotion.fluent);
      if (duration == Duration.zero) {
        _pageCtrl.jumpToPage(clamped);
      } else {
        unawaited(
          _pageCtrl.animateToPage(
            clamped,
            duration: duration,
            curve: AnywhereMotion.enterCurve,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final macros = _resolveMacros();

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
      child: SizedBox(
        height: 48,
        child: Row(
          children: <Widget>[
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final showDpadShortcut = constraints.maxWidth >= 360;
                  return Container(
                    key: const Key('keybar-pill'),
                    height: 44,
                    decoration: BoxDecoration(
                      color: tokens.bgSurface,
                      gradient: tokens.surfaceGradient(),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: isLight
                            ? tokens.borderHairline
                            : tokens.borderTopHighlight,
                        width: 1,
                      ),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: isLight
                              ? const Color(0x1014171F)
                              : const Color(0x38000000),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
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
                            _buildPageTwo(tokens, macros),
                          ],
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 3.5,
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTap: () => _goToPage(_pageIndex == 0 ? 1 : 0),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List<Widget>.generate(2, (i) {
                                final active = i == _pageIndex;
                                return Container(
                                  width: active ? 10 : 3.5,
                                  height: 3,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? tokens.signalDone
                                        : tokens.fgMuted.withValues(alpha: 0.45),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 6),
            InstrumentIconButton(
              key: const Key('keybar-keyboard-btn'),
              icon: LucideIcons300.keyboard,
              tooltip: 'Direct keyboard',
              onPressed: widget.onToggleDirectKeyboard,
              active: widget.directKeyboardActive,
              accentColor: tokens.signalDone,
              filled: true,
              fillColor: tokens.bgSurface,
              visualSize: 44,
              iconSize: 19,
            ),
            const SizedBox(width: 2),
            InstrumentIconButton(
              key: const Key('keybar-compose-btn'),
              icon: LucideIcons300.pencil,
              tooltip: widget.composeOpen ? 'Close compose' : 'Compose prompt',
              onPressed: widget.onToggleCompose,
              active: widget.composeOpen,
              accentColor: tokens.signalNeedsYou,
              filled: true,
              fillColor: tokens.bgSurface,
              visualSize: 44,
              iconSize: 19,
            ),
          ],
        ),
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
            tooltip: 'Escape',
            onTap: () => unawaited(_sendKeys(const <String>['escape'])),
          ),
          _PillKeyItem(
            label: 'ctrl',
            tooltip: 'Control modifier',
            active: _ctrlArmed,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _ctrlArmed = !_ctrlArmed);
            },
          ),
          _PillKeyItem(
            label: 'alt',
            tooltip: 'Alt modifier',
            active: _altArmed,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _altArmed = !_altArmed);
            },
          ),
          _PillKeyItem(
            label: 'tab',
            tooltip: 'Tab',
            onTap: () => unawaited(_sendKeys(const <String>['tab'])),
          ),
          _PillKeyItem(
            label: '⇧tab',
            tooltip: 'Shift+Tab',
            onTap: () => unawaited(_sendKeys(const <String>['shift+tab'])),
          ),
          if (showDpadShortcut)
            _PillKeyItem(
              label: 'arrows',
              tooltip: 'Arrow keys and macros',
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

  Widget _buildPageTwo(AnywhereTokens tokens, List<FfiKeyBarMacro> macros) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: <Widget>[
          _PillKeyItem(
            label: '←',
            tooltip: 'Left arrow',
            icon: LucideIcons300.arrowLeft,
            onTap: () => unawaited(_sendKeys(const <String>['left'])),
          ),
          _PillKeyItem(
            label: '↓',
            tooltip: 'Down arrow',
            icon: LucideIcons300.arrowDown,
            onTap: () => unawaited(_sendKeys(const <String>['down'])),
          ),
          _PillKeyItem(
            label: '↑',
            tooltip: 'Up arrow',
            icon: LucideIcons300.arrowUp,
            onTap: () => unawaited(_sendKeys(const <String>['up'])),
          ),
          _PillKeyItem(
            label: '→',
            tooltip: 'Right arrow',
            icon: LucideIcons300.arrowRight,
            onTap: () => unawaited(_sendKeys(const <String>['right'])),
          ),
          for (final macro in macros)
            _PillKeyItem(
              label: macro.label,
              tooltip: 'Run macro ${macro.label}',
              onTap: () => unawaited(_runMacro(macro)),
            ),
          _PillKeyItem(
            label: '↵',
            tooltip: 'Return',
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
    final fg = (active || accent) ? tokens.signalDone : tokens.fgPrimary;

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
              borderRadius: BorderRadius.circular(999),
              hoverColor: tokens.bgSurfaceHover,
              splashColor: tokens.bgSurfaceHover,
              child: SizedBox(
                height: 44,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 3.5,
                      ),
                      decoration: active
                          ? BoxDecoration(
                              color: tokens.signalDone.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: tokens.signalDone.withValues(alpha: 0.4),
                                width: 1,
                              ),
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
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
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

  Future<void> _sendText(String text) async {
    HapticFeedback.lightImpact();
    await controller.client.sendTerminalText(
      machineId: machineId,
      terminalAddr: terminalAddr,
      text: text,
    );
  }

  Future<void> _sendEscape() async {
    HapticFeedback.lightImpact();
    await controller.client.sendTerminalKeys(
      machineId: machineId,
      terminalAddr: terminalAddr,
      keys: const <String>['escape'],
    );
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
          borderRadius: BorderRadius.circular(999),
          child: ExcludeSemantics(
            child: SizedBox(
              width: 42,
              height: 48,
              child: Center(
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
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
      child: Container(
        key: const Key('answer-strip'),
        height: 48,
        padding: const EdgeInsets.only(left: 14, right: 4),
        decoration: BoxDecoration(
          color: tokens.signalNeedsYouBg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: amber.withValues(alpha: 0.38)),
        ),
        child: Material(
          color: Colors.transparent,
          child: Row(
            children: <Widget>[
              InstrumentStatusDot(color: amber, size: 7),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Needs you',
                  style: AnywhereTypography.microMeta(tokens).copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: amber,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              key('1', 'Answer 1', () => unawaited(_sendText('1'))),
              key('2', 'Answer 2', () => unawaited(_sendText('2'))),
              key('3', 'Answer 3', () => unawaited(_sendText('3'))),
              key('esc', 'Decline with Escape', () => unawaited(_sendEscape())),
              const SizedBox(width: 4),
              Semantics(
                button: true,
                label: 'Reply',
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onReply();
                  },
                  borderRadius: BorderRadius.circular(999),
                  child: ExcludeSemantics(
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: tokens.badgeFill,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Reply',
                        style: AnywhereTypography.microMeta(tokens).copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: tokens.badgeForeground,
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
    );
  }
}

/// Matte floating compose card sitting directly above the Key Bar with
/// attachment thumbnails, borderless editor, clipboard paste, paperclip attach,
/// amber listening indicator + Mic circle, and periwinkle Send circle.
class FloatingComposeCard extends StatefulWidget {
  const FloatingComposeCard({
    super.key,
    required this.controller,
    required this.machineId,
    required this.terminalAddr,
    required this.onClose,
  });

  final AnywhereController controller;
  final String machineId;
  final String terminalAddr;
  final VoidCallback onClose;

  @override
  State<FloatingComposeCard> createState() => _FloatingComposeCardState();
}

class _FloatingComposeCardState extends State<FloatingComposeCard> {
  static const Color _listeningAmber = Color(0xFFF2A33C);

  final TextEditingController _textCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final List<PickedFile> _attachments = <PickedFile>[];

  Timer? _draftDebounce;
  bool _draftSaved = false;
  bool _sending = false;
  bool _loadingDraft = true;

  StreamSubscription<SpeechDictationEvent>? _speechSub;
  SpeechDictationState _speechState = SpeechDictationState.idle;
  String _partialTranscript = '';
  String? _speechError;

  @override
  void initState() {
    super.initState();
    _loadDraft();
    _speechSub = widget.controller.platform.speechDictation.events.listen(
      _onSpeechEvent,
    );
  }

  @override
  void didUpdateWidget(covariant FloatingComposeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.machineId != widget.machineId ||
        oldWidget.terminalAddr != widget.terminalAddr) {
      _loadDraft();
    }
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
    if (_draftSaved) {
      setState(() => _draftSaved = false);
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
    );
    _onTextChanged(updated);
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
      setState(() => _speechError = 'Voice dictation is disabled in Settings.');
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
          _speechError = 'Microphone permission required for dictation.';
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
      setState(() => _attachments.add(picked));
    }
  }

  Future<void> _submit() async {
    if (_sending) return;
    final text = _textCtrl.text.trim();
    if (text.isEmpty && _attachments.isEmpty) return;

    setState(() => _sending = true);
    _draftDebounce?.cancel();
    if (_speechState == SpeechDictationState.listening) {
      await widget.controller.platform.speechDictation.stopListening();
    }
    try {
      for (final file in _attachments) {
        await widget.controller.client.pasteTerminalImage(
          machineId: widget.machineId,
          terminalAddr: widget.terminalAddr,
          filename: file.filename,
          bytes: file.bytes,
          pastePath: true,
        );
      }
      if (text.isNotEmpty) {
        await widget.controller.client.sendTerminalText(
          machineId: widget.machineId,
          terminalAddr: widget.terminalAddr,
          text: text,
        );
      }
      await widget.controller.client.saveComposeDraft(
        machineId: widget.machineId,
        terminalAddr: widget.terminalAddr,
        text: '',
      );
      if (mounted) {
        _textCtrl.clear();
        _attachments.clear();
        widget.onClose();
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
    _textCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;
    final screenH = MediaQuery.sizeOf(context).height;
    final maxCardHeight = math.max(176.0, screenH * 0.44);
    final isListening = _speechState == SpeechDictationState.listening;
    final listeningColor = isLight ? tokens.signalNeedsYou : _listeningAmber;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxCardHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
        child: Container(
          key: const Key('floating-compose-card'),
          decoration: BoxDecoration(
            color: tokens.bgSurface,
            gradient: tokens.surfaceGradient(),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isLight ? tokens.borderHairline : tokens.borderTopHighlight,
              width: 1,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: isLight
                    ? const Color(0x1814171F)
                    : const Color(0x52000000),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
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
                                top: 3,
                                right: 3,
                                child: Semantics(
                                  button: true,
                                  label: 'Remove ${item.filename}',
                                  child: Tooltip(
                                    message: 'Remove ${item.filename}',
                                    child: GestureDetector(
                                      onTap: () => setState(
                                        () => _attachments.removeAt(index),
                                      ),
                                      child: Container(
                                        width: 20,
                                        height: 20,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF111214)
                                              .withValues(alpha: 0.8),
                                          shape: BoxShape.circle,
                                        ),
                                        alignment: Alignment.center,
                                        child: const Icon(
                                          LucideIcons300.x,
                                          size: 12,
                                          color: Colors.white,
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
                    hintText: 'Write a message...',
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
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    InstrumentIconButton(
                      icon: LucideIcons300.clipboard,
                      tooltip: 'Paste clipboard',
                      onPressed: () => unawaited(_pasteClipboard()),
                      iconColor: tokens.fgSecondary,
                      iconSize: 19,
                    ),
                    InstrumentIconButton(
                      icon: LucideIcons300.paperclip,
                      tooltip: 'Attach image',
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
                      tooltip: 'Voice dictation',
                      backgroundColor:
                          isListening ? _listeningAmber : tokens.bgSurfaceRaised,
                      foregroundColor: isListening
                          ? const Color(0xFF111214)
                          : tokens.fgPrimary,
                      borderColor: isListening
                          ? _listeningAmber
                          : tokens.borderTopHighlight,
                      onTap: () => unawaited(_toggleVoiceDictation()),
                    ),
                    _CircleActionButton(
                      key: const Key('compose-send-btn'),
                      icon: LucideIcons300.cornerDownLeft,
                      tooltip: 'Send prompt',
                      backgroundColor: tokens.accentButton,
                      foregroundColor: onPrimary,
                      elevated: true,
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
        _partialTranscript.isNotEmpty ? _partialTranscript : 'Listening...',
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
              'Draft saved',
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
    this.borderColor,
    this.elevated = false,
  });

  final IconData icon;
  final String tooltip;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback? onTap;
  final Color? borderColor;
  final bool elevated;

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
                    border: borderColor != null
                        ? Border.all(color: borderColor!, width: 1)
                        : null,
                    boxShadow: elevated
                        ? <BoxShadow>[
                            BoxShadow(
                              color: backgroundColor.withValues(alpha: 0.35),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : null,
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
