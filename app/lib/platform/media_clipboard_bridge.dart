import 'package:flutter/services.dart';

/// Source for image selection when uploading attachments to a remote terminal.
enum ImagePickSource {
  gallery,
  camera,
}

/// Raw file payload returned by platform document/image pickers.
class PickedFile {
  const PickedFile({
    required this.filename,
    required this.bytes,
    this.mimeType,
  });

  final String filename;
  final Uint8List bytes;
  final String? mimeType;

  static PickedFile? fromMap(Map<Object?, Object?>? map) {
    if (map == null) return null;
    final filename = map['filename'] as String?;
    final rawBytes = map['bytes'];
    if (filename == null || rawBytes is! Uint8List) return null;
    return PickedFile(
      filename: filename,
      bytes: rawBytes,
      mimeType: map['mimeType'] as String?,
    );
  }
}

/// Platform-agnostic bridge for SAF document import, photo picker, and sensitivity-aware clipboard.
abstract class MediaAndClipboardBridge {
  Future<PickedFile?> pickDocument({List<String>? allowedMimeTypes});

  Future<PickedFile?> pickImage({required ImagePickSource source});

  Future<String?> readClipboardText();

  Future<void> writeClipboardText(String text, {bool sensitive = false});
}

/// Production bridge backed by native Android SAF, MediaStore, and ClipboardManager.
class MethodChannelMediaAndClipboardBridge implements MediaAndClipboardBridge {
  MethodChannelMediaAndClipboardBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'dev.anywhere/media_clipboard';

  final MethodChannel _channel;

  @override
  Future<PickedFile?> pickDocument({List<String>? allowedMimeTypes}) async {
    final result = await _channel.invokeMapMethod<Object?, Object?>(
      'pickDocument',
      <String, Object?>{
        'mimeTypes': allowedMimeTypes ?? const <String>['*/*'],
      },
    );
    return PickedFile.fromMap(result);
  }

  @override
  Future<PickedFile?> pickImage({required ImagePickSource source}) async {
    final result = await _channel.invokeMapMethod<Object?, Object?>(
      'pickImage',
      <String, Object?>{'source': source.name},
    );
    return PickedFile.fromMap(result);
  }

  @override
  Future<String?> readClipboardText() {
    return _channel.invokeMethod<String>('readClipboardText');
  }

  @override
  Future<void> writeClipboardText(String text, {bool sensitive = false}) async {
    await _channel.invokeMethod<void>('writeClipboardText', <String, Object?>{
      'text': text,
      'sensitive': sensitive,
    });
  }
}

/// Deterministic in-memory test double for `MediaAndClipboardBridge`.
class FakeMediaAndClipboardBridge implements MediaAndClipboardBridge {
  PickedFile? nextDocument;
  PickedFile? nextImage;
  String? clipboardText;
  bool lastWriteWasSensitive = false;

  @override
  Future<PickedFile?> pickDocument({List<String>? allowedMimeTypes}) async =>
      nextDocument;

  @override
  Future<PickedFile?> pickImage({required ImagePickSource source}) async =>
      nextImage;

  @override
  Future<String?> readClipboardText() async => clipboardText;

  @override
  Future<void> writeClipboardText(String text, {bool sensitive = false}) async {
    clipboardText = text;
    lastWriteWasSensitive = sensitive;
  }
}
