import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import 'instrument_widgets.dart';

class _ControlKeySpec {
  const _ControlKeySpec({
    required this.label,
    required this.keys,
    required this.tooltip,
    this.icon,
  });

  final String label;
  final List<String> keys;
  final String tooltip;
  final IconData? icon;
}

const List<_ControlKeySpec> _controlKeys = <_ControlKeySpec>[
  _ControlKeySpec(label: 'esc', keys: <String>['escape'], tooltip: 'Escape'),
  _ControlKeySpec(label: '^C', keys: <String>['ctrl+c'], tooltip: 'Ctrl+C'),
  _ControlKeySpec(label: 'tab', keys: <String>['tab'], tooltip: 'Tab'),
  _ControlKeySpec(
    label: '⇧tab',
    keys: <String>['shift+tab'],
    tooltip: 'Shift+Tab',
  ),
  _ControlKeySpec(
    label: '←',
    keys: <String>['left'],
    tooltip: 'Left arrow',
    icon: LucideIcons300.arrowLeft,
  ),
  _ControlKeySpec(
    label: '↓',
    keys: <String>['down'],
    tooltip: 'Down arrow',
    icon: LucideIcons300.arrowDown,
  ),
  _ControlKeySpec(
    label: '↑',
    keys: <String>['up'],
    tooltip: 'Up arrow',
    icon: LucideIcons300.arrowUp,
  ),
  _ControlKeySpec(
    label: '→',
    keys: <String>['right'],
    tooltip: 'Right arrow',
    icon: LucideIcons300.arrowRight,
  ),
];

const Set<String> _controlLabels = <String>{
  'esc',
  '^c',
  'tab',
  '⇧tab',
  '←',
  '↓',
  '↑',
  '→',
};

const List<FfiKeyBarMacro> _defaultAccentMacros = <FfiKeyBarMacro>[
  FfiKeyBarMacro(label: '1', sendText: '1', keys: <String>[]),
  FfiKeyBarMacro(label: 'yes', sendText: 'yes', keys: <String>[]),
  FfiKeyBarMacro(label: '/new', sendText: '/new', keys: <String>[]),
];

/// Flush bottom tactile key bar with crisp control keycaps, accent-tinted user
/// macros, and Direct Keyboard / Floating Compose toggle buttons.
class TactileKeyBar extends StatelessWidget {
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

  List<FfiKeyBarMacro> _resolveMacros() {
    final configured =
        controller.snapshot?.preferences.keyBarMacros ?? const <FfiKeyBarMacro>[];
    final custom = configured
        .where((m) => !_controlLabels.contains(m.label.trim().toLowerCase()))
        .toList(growable: false);
    if (custom.isNotEmpty) return custom;
    return _defaultAccentMacros;
  }

  Future<void> _sendKeys(List<String> keys) async {
    HapticFeedback.lightImpact();
    await controller.client.sendTerminalKeys(
      machineId: machineId,
      terminalAddr: terminalAddr,
      keys: keys,
    );
  }

  Future<void> _runMacro(FfiKeyBarMacro macro) async {
    HapticFeedback.lightImpact();
    final text = macro.sendText;
    if (text != null && text.isNotEmpty) {
      await controller.client.sendTerminalText(
        machineId: machineId,
        terminalAddr: terminalAddr,
        text: text,
      );
      if (macro.keys.isNotEmpty) {
        await controller.client.sendTerminalKeys(
          machineId: machineId,
          terminalAddr: terminalAddr,
          keys: macro.keys,
        );
      }
      return;
    }
    if (macro.keys.isNotEmpty) {
      await controller.client.sendTerminalKeys(
        machineId: machineId,
        terminalAddr: terminalAddr,
        keys: macro.keys,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final macros = _resolveMacros();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border(
          top: BorderSide(color: tokens.borderHairline, width: 1),
        ),
      ),
      child: SizedBox(
        height: 50,
        child: Row(
          children: <Widget>[
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(left: 8, right: 4),
                child: Row(
                  children: <Widget>[
                    for (final key in _controlKeys)
                      _KeycapButton(
                        label: key.label,
                        tooltip: key.tooltip,
                        icon: key.icon,
                        accent: false,
                        onTap: () => unawaited(_sendKeys(key.keys)),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Container(
                        width: 1,
                        height: 22,
                        color: tokens.borderHairline,
                      ),
                    ),
                    for (final macro in macros)
                      _KeycapButton(
                        label: macro.label,
                        tooltip: 'Run macro ${macro.label}',
                        accent: true,
                        onTap: () => unawaited(_runMacro(macro)),
                      ),
                    _KeycapButton(
                      label: '↵',
                      tooltip: 'Return',
                      icon: LucideIcons300.cornerDownLeft,
                      accent: true,
                      primaryReturn: true,
                      onTap: () => unawaited(_sendKeys(const <String>['enter'])),
                    ),
                  ],
                ),
              ),
            ),
            Container(width: 1, height: 26, color: tokens.borderHairline),
            InstrumentIconButton(
              icon: LucideIcons300.keyboard,
              tooltip: 'Direct keyboard',
              onPressed: onToggleDirectKeyboard,
              active: directKeyboardActive,
              filled: true,
              visualSize: 36,
            ),
            InstrumentIconButton(
              icon: LucideIcons300.squarePen,
              tooltip: 'Compose prompt',
              onPressed: onToggleCompose,
              active: composeOpen,
              filled: true,
              visualSize: 36,
            ),
          ],
        ),
      ),
    );
  }
}

class _KeycapButton extends StatefulWidget {
  const _KeycapButton({
    required this.label,
    required this.tooltip,
    required this.accent,
    required this.onTap,
    this.icon,
    this.primaryReturn = false,
  });

  final String label;
  final String tooltip;
  final bool accent;
  final bool primaryReturn;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  State<_KeycapButton> createState() => _KeycapButtonState();
}

class _KeycapButtonState extends State<_KeycapButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = FluentElevation.isLight(context);
    final baseBg = widget.primaryReturn
        ? tokens.signalDone.withValues(alpha: isLight ? 0.18 : 0.24)
        : (widget.accent
            ? tokens.signalDone.withValues(alpha: isLight ? 0.11 : 0.14)
            : tokens.bgSurfaceRaised);
    final topColor = _pressed
        ? tokens.bgSurfaceHover
        : Color.lerp(
            baseBg,
            Colors.white,
            isLight ? 0.32 : (widget.primaryReturn ? 0.14 : 0.07),
          )!;
    final bottomColor = _pressed
        ? baseBg
        : Color.lerp(baseBg, Colors.black, isLight ? 0.04 : 0.14)!;
    final borderColor = widget.primaryReturn
        ? tokens.signalDone.withValues(alpha: 0.58)
        : (widget.accent
            ? tokens.signalDone.withValues(alpha: 0.38)
            : tokens.borderHairline);
    final fgColor = widget.accent ? tokens.signalDone : tokens.fgPrimary;
    final lipColor = isLight
        ? tokens.fgPrimary.withValues(alpha: 0.16)
        : tokens.bgCanvas.withValues(alpha: 0.88);

    return Semantics(
      button: true,
      label: widget.tooltip,
      child: Tooltip(
        message: widget.tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (v) {
              if (_pressed != v) setState(() => _pressed = v);
            },
            borderRadius: BorderRadius.circular(8),
            hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.5),
            splashColor: tokens.bgSurfaceHover.withValues(alpha: 0.6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: AnimatedContainer(
                    duration: AnywhereMotion.resolve(
                      context,
                      AnywhereMotion.press,
                    ),
                    curve: AnywhereMotion.enterCurve,
                    height: 34,
                    constraints: const BoxConstraints(minWidth: 38),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: <Color>[topColor, bottomColor],
                      ),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: borderColor, width: 1),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: tokens.borderTopHighlight.withValues(
                            alpha: isLight ? 0.85 : 0.35,
                          ),
                          offset: const Offset(0, -0.5),
                          blurRadius: 0,
                        ),
                        BoxShadow(
                          color: lipColor,
                          offset: Offset(0, _pressed ? 0.5 : 1.5),
                          blurRadius: 0,
                        ),
                        if (widget.primaryReturn && !isLight)
                          BoxShadow(
                            color: tokens.signalDone.withValues(alpha: 0.22),
                            blurRadius: 8,
                            offset: const Offset(0, 1),
                          ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: widget.icon != null
                        ? Icon(
                            widget.icon,
                            size: 15,
                            color: fgColor,
                            semanticLabel: '',
                          )
                        : Text(
                            widget.label,
                            style: AnywhereTypography.terminalMono(
                              color: fgColor,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              height: 1.0,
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

/// Frosted floating compose card leaving ~50% of the terminal visible above,
/// with draft persistence, photo attachments, and live Voice Dictation waveform.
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
  double _rmsDb = 0.0;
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
      _rmsDb = event.rmsDb;
      _partialTranscript = event.partialText;
      _speechError = event.errorMessage;
    });
    if (event.finalText.trim().isNotEmpty) {
      _appendTranscript(event.finalText.trim());
    }
  }

  void _appendTranscript(String snippet) {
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
    final isLight = FluentElevation.isLight(context);
    final onPrimary = Theme.of(context).colorScheme.onPrimary;
    final screenH = MediaQuery.sizeOf(context).height;
    final maxCardHeight = math.max(180.0, screenH * 0.44);
    final isListening = _speechState == SpeechDictationState.listening;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxCardHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: GlassPillContainer(
          borderRadius: BorderRadius.circular(18),
          blurSigma: 24,
          elevated: true,
          borderColor: isListening
              ? tokens.signalDone.withValues(alpha: 0.65)
              : tokens.borderHairline,
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 10),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Row(
                        children: <Widget>[
                          Text(
                            'Compose',
                            style: AnywhereTypography.sectionKicker(tokens),
                          ),
                          if (_draftSaved) ...<Widget>[
                            const SizedBox(width: 8),
                            Flexible(
                              child: Container(
                                key: const Key('draft-saved-pill'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.signalPositive.withValues(
                                    alpha: 0.14,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: tokens.signalPositive.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Icon(
                                      LucideIcons300.check,
                                      size: 11,
                                      color: tokens.signalPositive,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        'Draft saved',
                                        style: AnywhereTypography.microMeta(
                                          tokens,
                                        ).copyWith(
                                          fontSize: 10.5,
                                          color: tokens.signalPositive,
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
                          ],
                        ],
                      ),
                    ),
                    InstrumentIconButton(
                      icon: LucideIcons300.x,
                      tooltip: 'Close compose',
                      onPressed: widget.onClose,
                      filled: true,
                      visualSize: 32,
                      iconSize: 16,
                    ),
                  ],
                ),
                if (_attachments.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 48,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _attachments.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final item = _attachments[index];
                        return Container(
                          padding: const EdgeInsets.only(left: 6),
                          decoration: BoxDecoration(
                            color: tokens.bgSurfaceRaised,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: tokens.borderHairline),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Image.memory(
                                  item.bytes,
                                  width: 28,
                                  height: 28,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    width: 28,
                                    height: 28,
                                    color: tokens.bgSurface,
                                    child: Icon(
                                      LucideIcons300.image,
                                      size: 14,
                                      color: tokens.fgSecondary,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 110),
                                child: Text(
                                  item.filename,
                                  style: AnywhereTypography.microMeta(tokens)
                                      .copyWith(color: tokens.fgPrimary),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Remove ${item.filename}',
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                padding: EdgeInsets.zero,
                                iconSize: 14,
                                onPressed: () => setState(
                                  () => _attachments.removeAt(index),
                                ),
                                icon: Icon(
                                  LucideIcons300.x,
                                  color: tokens.fgMuted,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
                TextField(
                  controller: _textCtrl,
                  focusNode: _focusNode,
                  minLines: 2,
                  maxLines: 5,
                  style: AnywhereTypography.cardSecondary(tokens).copyWith(
                    color: tokens.fgPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Write a prompt or reply…',
                    hintStyle: AnywhereTypography.cardSecondary(tokens).copyWith(
                      color: tokens.fgMuted,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onChanged: _onTextChanged,
                ),
                if (isListening || _partialTranscript.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.signalDone.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: tokens.signalDone.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        _VoiceWaveformBars(
                          rmsDb: _rmsDb,
                          color: tokens.signalDone,
                          staticMode: disableAnimations,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _partialTranscript.isNotEmpty
                                ? _partialTranscript
                                : 'Listening…',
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
                ],
                if (_speechError != null) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    _speechError!,
                    style: AnywhereTypography.microMeta(tokens).copyWith(
                      color: tokens.signalDanger,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    InstrumentIconButton(
                      icon: LucideIcons300.image,
                      tooltip: 'Attach photo',
                      onPressed: () => unawaited(_pickPhoto()),
                      filled: true,
                      visualSize: 36,
                    ),
                    InstrumentIconButton(
                      icon: isListening ? LucideIcons300.micOff : LucideIcons300.mic,
                      tooltip: 'Voice dictation',
                      onPressed: () => unawaited(_toggleVoiceDictation()),
                      active: isListening,
                      filled: true,
                      visualSize: 36,
                    ),
                    const Spacer(),
                    Semantics(
                      button: true,
                      label: 'Send prompt',
                      child: Tooltip(
                        message: 'Send prompt',
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _sending ? null : () => unawaited(_submit()),
                            borderRadius: BorderRadius.circular(999),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              child: Center(
                                child: Container(
                                  height: 36,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 15,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: <Color>[
                                        Color.lerp(
                                          tokens.signalDone,
                                          Colors.white,
                                          isLight ? 0.08 : 0.14,
                                        )!,
                                        tokens.signalDone,
                                        Color.lerp(
                                          tokens.signalDone,
                                          Colors.black,
                                          0.12,
                                        )!,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.22,
                                      ),
                                    ),
                                    boxShadow: <BoxShadow>[
                                      BoxShadow(
                                        color: tokens.signalDone.withValues(
                                          alpha: isLight ? 0.24 : 0.34,
                                        ),
                                        blurRadius: 12,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Icon(
                                        LucideIcons300.sendHorizontal,
                                        size: 15,
                                        color: onPrimary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Send',
                                        style: AnywhereTypography.microMeta(
                                          tokens,
                                        ).copyWith(
                                          color: onPrimary,
                                          fontWeight: FontWeight.w600,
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
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VoiceWaveformBars extends StatelessWidget {
  const _VoiceWaveformBars({
    required this.rmsDb,
    required this.color,
    required this.staticMode,
  });

  final double rmsDb;
  final Color color;
  final bool staticMode;

  @override
  Widget build(BuildContext context) {
    final normalized = ((rmsDb + 2.0) / 24.0).clamp(0.15, 1.0);
    const multipliers = <double>[0.45, 0.85, 1.0, 0.72, 0.5];
    final duration =
        staticMode ? Duration.zero : const Duration(milliseconds: 90);
    return RepaintBoundary(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final mult in multipliers)
            AnimatedContainer(
              duration: duration,
              width: 3,
              height: staticMode
                  ? (6.0 + 10.0 * mult)
                  : (4.0 + 14.0 * normalized * mult),
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
        ],
      ),
    );
  }
}

/// Composed bottom deck for `TerminalScreen`: optional `FloatingComposeCard`
/// floating above the flush `TactileKeyBar`.
class TerminalBottomDeck extends StatelessWidget {
  const TerminalBottomDeck({
    super.key,
    required this.controller,
    required this.machineId,
    required this.terminalAddr,
    required this.directKeyboardActive,
    required this.composeOpen,
    required this.onToggleDirectKeyboard,
    required this.onToggleCompose,
    required this.onCloseCompose,
  });

  final AnywhereController controller;
  final String machineId;
  final String terminalAddr;
  final bool directKeyboardActive;
  final bool composeOpen;
  final VoidCallback onToggleDirectKeyboard;
  final VoidCallback onToggleCompose;
  final VoidCallback onCloseCompose;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (composeOpen)
          FloatingComposeCard(
            controller: controller,
            machineId: machineId,
            terminalAddr: terminalAddr,
            onClose: onCloseCompose,
          ),
        TactileKeyBar(
          controller: controller,
          machineId: machineId,
          terminalAddr: terminalAddr,
          directKeyboardActive: directKeyboardActive,
          composeOpen: composeOpen,
          onToggleDirectKeyboard: onToggleDirectKeyboard,
          onToggleCompose: onToggleCompose,
        ),
      ],
    );
  }
}
