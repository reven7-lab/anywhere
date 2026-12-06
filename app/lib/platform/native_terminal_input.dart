import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Backend strategy for direct terminal text/IME input.
enum TerminalInputBackend {
  flutter,
  androidPlatformView,
}

/// Event kind emitted by a `NativeTerminalInputDelegate`.
enum TerminalInputEventKind {
  commitText,
  composingText,
  deleteBackward,
  keyEvent,
}

/// Normalized direct terminal input event emitted from either Flutter `TextInputClient`
/// or the Android native `InputConnection` fallback view.
class TerminalInputEvent {
  const TerminalInputEvent({
    required this.kind,
    this.text = '',
    this.deleteCount = 0,
    this.key = '',
    this.modsBits = 0,
    this.isDown = true,
  });

  const TerminalInputEvent.commitText(String value)
      : this(kind: TerminalInputEventKind.commitText, text: value);

  const TerminalInputEvent.composingText(String value)
      : this(kind: TerminalInputEventKind.composingText, text: value);

  const TerminalInputEvent.deleteBackward(int count)
      : this(kind: TerminalInputEventKind.deleteBackward, deleteCount: count);

  const TerminalInputEvent.keyEvent({
    required String key,
    int modsBits = 0,
    bool isDown = true,
  }) : this(
          kind: TerminalInputEventKind.keyEvent,
          key: key,
          modsBits: modsBits,
          isDown: isDown,
        );

  final TerminalInputEventKind kind;
  final String text;
  final int deleteCount;
  final String key;
  final int modsBits;
  final bool isDown;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TerminalInputEvent &&
          kind == other.kind &&
          text == other.text &&
          deleteCount == other.deleteCount &&
          key == other.key &&
          modsBits == other.modsBits &&
          isDown == other.isDown;

  @override
  int get hashCode =>
      Object.hash(kind, text, deleteCount, key, modsBits, isDown);
}

/// Platform-agnostic contract for direct terminal keyboard and IME input.
abstract class NativeTerminalInputDelegate {
  TerminalInputBackend get backend;

  Stream<TerminalInputEvent> get events;

  Future<void> focus();

  Future<void> unfocus();

  Future<void> dispose();
}

/// Default lightweight Flutter `TextInputClient` adapter for direct terminal input.
class FlutterTerminalInputDelegate
    with TextInputClient
    implements NativeTerminalInputDelegate {
  static const String _sentinel = '\u200B';
  static const TextEditingValue _sentinelValue = TextEditingValue(
    text: _sentinel,
    selection: TextSelection.collapsed(offset: 1),
  );

  final StreamController<TerminalInputEvent> _controller =
      StreamController<TerminalInputEvent>.broadcast();
  TextInputConnection? _connection;
  bool _hardwareHandlerAttached = false;
  TextEditingValue _currentValue = _sentinelValue;

  @override
  TerminalInputBackend get backend => TerminalInputBackend.flutter;

  @override
  Stream<TerminalInputEvent> get events => _controller.stream;

  @override
  TextEditingValue? get currentTextEditingValue => _currentValue;

  @override
  AutofillScope? get currentAutofillScope => null;

  @override
  Future<void> focus() async {
    if (_connection == null || !_connection!.attached) {
      _connection = TextInput.attach(
        this,
        const TextInputConfiguration(
          inputType: TextInputType.multiline,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          inputAction: TextInputAction.newline,
        ),
      );
      _resetSentinel();
    }
    _attachHardwareHandler();
    _connection!.show();
  }

  @override
  Future<void> unfocus() async {
    _detachHardwareHandler();
    _connection?.close();
    _connection = null;
  }

  void _attachHardwareHandler() {
    if (_hardwareHandlerAttached) return;
    HardwareKeyboard.instance.addHandler(handleHardwareKeyEvent);
    _hardwareHandlerAttached = true;
  }

  void _detachHardwareHandler() {
    if (!_hardwareHandlerAttached) return;
    HardwareKeyboard.instance.removeHandler(handleHardwareKeyEvent);
    _hardwareHandlerAttached = false;
  }

  static bool _hasNonSentinelComposing(TextEditingValue value) {
    final composing = value.composing;
    if (!composing.isValid || composing.isCollapsed) return false;
    final start = composing.start.clamp(0, value.text.length);
    final end = composing.end.clamp(start, value.text.length);
    return value.text.substring(start, end).replaceAll(_sentinel, '').isNotEmpty;
  }

  static bool _needsSentinelReset(TextEditingValue value) =>
      value.text != _sentinel ||
      value.selection != _sentinelValue.selection ||
      value.composing.isValid;

  bool get _isComposing => _hasNonSentinelComposing(_currentValue);

  /// Handles hardware or IME-dispatched Enter and Backspace key events while
  /// focused so neither is dropped when the sentinel buffer is empty or desynced,
  /// and returning `true` prevents double dispatch through `InputConnectionAdaptor`.
  bool handleHardwareKeyEvent(KeyEvent event) {
    if (_connection == null || !_connection!.attached || _isComposing) {
      return false;
    }
    final key = event.logicalKey;
    final isEnter =
        key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter;
    final isBackspace = key == LogicalKeyboardKey.backspace;
    if (!isEnter && !isBackspace) {
      return false;
    }
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      if (isEnter) {
        _emit(const TerminalInputEvent.keyEvent(key: 'enter'));
      } else {
        _emit(const TerminalInputEvent.deleteBackward(1));
        if (_needsSentinelReset(_currentValue)) {
          _resetSentinel();
        }
      }
      return true;
    }
    if (event is KeyUpEvent) {
      return true;
    }
    return false;
  }

  void _resetSentinel() {
    _currentValue = _sentinelValue;
    _connection?.setEditingState(_currentValue);
  }

  @override
  void updateEditingValue(TextEditingValue value) {
    final prev = _currentValue;
    final prevHadRealComposing = _hasNonSentinelComposing(prev);
    _currentValue = value;
    final text = value.text;
    final hasLineBreak = text.contains('\n') || text.contains('\r');
    final composing = value.composing;
    if (!hasLineBreak && composing.isValid && !composing.isCollapsed) {
      final start = composing.start.clamp(0, text.length);
      final end = composing.end.clamp(start, text.length);
      final raw = text.substring(start, end).replaceAll(_sentinel, '');
      if (raw.isNotEmpty) {
        _emit(TerminalInputEvent.composingText(raw));
        return;
      }
      // Some voice IMEs wrap only the sentinel in a composing span on stop/cancel;
      // clear it immediately so subsequent backspaces are not trapped.
      if (text.replaceAll(_sentinel, '').isEmpty) {
        _resetSentinel();
        return;
      }
    }

    if (text.isEmpty) {
      if (!prevHadRealComposing || prev.text.contains(_sentinel)) {
        _emit(const TerminalInputEvent.deleteBackward(1));
      }
      _resetSentinel();
      return;
    }

    final committed = text.replaceAll(_sentinel, '');
    if (committed.isNotEmpty) {
      _emitCommittedText(committed, _emit);
      _resetSentinel();
      return;
    }

    // Only sentinel characters remain: restore cursor behind the single sentinel
    // if a voice IME drifted selection to offset 0, selected it, or left composing valid.
    if (_needsSentinelReset(value)) {
      _resetSentinel();
    }
  }

  @override
  void performAction(TextInputAction action) {
    final pending = _currentValue.text.replaceAll(_sentinel, '');
    if (pending.isNotEmpty) {
      _emitCommittedText(pending, _emit);
      _resetSentinel();
    }
    _emit(const TerminalInputEvent.keyEvent(key: 'enter'));
  }

  @override
  void updateFloatingCursor(RawFloatingCursorPoint point) {}

  @override
  void showAutocorrectionPromptRect(int start, int end) {}

  @override
  void connectionClosed() {
    _detachHardwareHandler();
    _connection = null;
  }

  @override
  void performPrivateCommand(String action, Map<String, dynamic> data) {}

  @override
  void insertTextPlaceholder(Size size) {}

  @override
  void removeTextPlaceholder() {}

  @override
  void showToolbar() {}

  @override
  void didChangeInputControl(
    TextInputControl? oldControl,
    TextInputControl? newControl,
  ) {}

  @override
  void insertContent(KeyboardInsertedContent content) {}

  @override
  void performSelector(String selectorName) {}

  void _emit(TerminalInputEvent event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  @override
  Future<void> dispose() async {
    await unfocus();
    await _controller.close();
  }
}

/// Feature-flagged Android `PlatformView` fallback wrapping a native invisible `EditText`
/// and `InputConnection` to work around OEM Chinese IME composing quirks when enabled.
class AndroidPlatformTerminalInputDelegate
    implements NativeTerminalInputDelegate {
  AndroidPlatformTerminalInputDelegate({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName) {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  static const String channelName = 'dev.anywhere/terminal_input';
  static const String viewType = 'dev.anywhere/terminal_input_view';

  final MethodChannel _channel;
  final StreamController<TerminalInputEvent> _controller =
      StreamController<TerminalInputEvent>.broadcast();

  @override
  TerminalInputBackend get backend => TerminalInputBackend.androidPlatformView;

  @override
  Stream<TerminalInputEvent> get events => _controller.stream;

  Future<void> _handleNativeCall(MethodCall call) async {
    final args = call.arguments as Map<Object?, Object?>?;
    switch (call.method) {
      case 'onCommitText':
        final text = (args?['text'] as String?) ?? '';
        if (text.isNotEmpty) {
          _emitCommittedText(text, _emit);
        }
      case 'onComposingText':
        final text = (args?['text'] as String?) ?? '';
        _emit(TerminalInputEvent.composingText(text));
      case 'onDeleteBackward':
        final count = (args?['count'] as int?) ?? 1;
        if (count > 0) {
          _emit(TerminalInputEvent.deleteBackward(count));
        }
      case 'onKeyEvent':
        final key = (args?['key'] as String?) ?? '';
        final modsBits = (args?['modsBits'] as int?) ?? 0;
        final isDown = (args?['isDown'] as bool?) ?? true;
        if (key.isNotEmpty) {
          _emit(
            TerminalInputEvent.keyEvent(
              key: key,
              modsBits: modsBits,
              isDown: isDown,
            ),
          );
        }
    }
  }

  void _emit(TerminalInputEvent event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  @override
  Future<void> focus() async {
    await _channel.invokeMethod<void>('focus');
  }

  @override
  Future<void> unfocus() async {
    await _channel.invokeMethod<void>('unfocus');
  }

  @override
  Future<void> dispose() async {
    _channel.setMethodCallHandler(null);
    await _controller.close();
  }
}

/// Splits committed IME text on line breaks so Android IMEs that insert `\n`/`\r`
/// via `commitText` send proper terminal `enter` key events instead of bare LF bytes.
void _emitCommittedText(
  String raw,
  void Function(TerminalInputEvent event) emit,
) {
  if (!raw.contains('\n') && !raw.contains('\r')) {
    emit(TerminalInputEvent.commitText(raw));
    return;
  }
  final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final segments = normalized.split('\n');
  for (var i = 0; i < segments.length; i++) {
    final segment = segments[i];
    if (segment.isNotEmpty) {
      emit(TerminalInputEvent.commitText(segment));
    }
    if (i < segments.length - 1) {
      emit(const TerminalInputEvent.keyEvent(key: 'enter'));
    }
  }
}

/// Optional invisible host widget mounting the Android native `PlatformView` when
/// `TerminalInputBackend.androidPlatformView` is active.
class NativeTerminalInputHost extends StatelessWidget {
  const NativeTerminalInputHost({super.key, required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled || defaultTargetPlatform != TargetPlatform.android) {
      return const SizedBox.shrink();
    }
    return const SizedBox(
      width: 1,
      height: 1,
      child: AndroidView(
        viewType: AndroidPlatformTerminalInputDelegate.viewType,
        creationParamsCodec: StandardMessageCodec(),
      ),
    );
  }
}
