import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/anywhere_client.dart';
import '../theme/anywhere_theme.dart';

/// Cached decoded Kitty image paired with its generation counter.
class _DecodedKittyImage {
  const _DecodedKittyImage({
    required this.generation,
    required this.image,
  });

  final BigInt generation;
  final ui.Image image;
}

/// Interactive or thumbnail full-bleed terminal canvas backed by a custom
/// `RenderBox` wrapped in a `RepaintBoundary`. Decodes Kitty RGBA8888 buffers
/// asynchronously into GPU `ui.Image` textures and drives Kitty animations.
class TerminalCanvasView extends StatefulWidget {
  const TerminalCanvasView({
    super.key,
    required this.controller,
    required this.machineId,
    required this.terminalAddr,
    this.isThumbnail = false,
    this.panOffsetX = 0.0,
    this.zoomScale = 1.0,
    this.overrideFontSize,
    this.renderBoxKey,
    this.onMetricsChanged,
  });

  final AnywhereController controller;
  final String machineId;
  final String terminalAddr;
  final bool isThumbnail;
  final double panOffsetX;
  final double zoomScale;
  final double? overrideFontSize;
  final GlobalKey? renderBoxKey;
  final void Function(double cellWidth, double cellHeight)? onMetricsChanged;

  @override
  State<TerminalCanvasView> createState() => _TerminalCanvasViewState();
}

class _TerminalCanvasViewState extends State<TerminalCanvasView> {
  final Map<int, _DecodedKittyImage> _decodedImages =
      <int, _DecodedKittyImage>{};
  final Set<int> _decodingIds = <int>{};
  ValueListenable<FfiTerminalFrame?>? _frameListenable;
  Timer? _kittyAnimTimer;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _bindFrameListenable();
    _syncKittyImages();
  }

  void _bindFrameListenable() {
    _frameListenable?.removeListener(_onFrameUpdated);
    _frameListenable = widget.controller.frameListenableFor(
      widget.machineId,
      widget.terminalAddr,
      isThumbnail: widget.isThumbnail,
    );
    _frameListenable!.addListener(_onFrameUpdated);
  }

  @override
  void didUpdateWidget(covariant TerminalCanvasView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final targetChanged = oldWidget.controller != widget.controller ||
        oldWidget.machineId != widget.machineId ||
        oldWidget.terminalAddr != widget.terminalAddr ||
        oldWidget.isThumbnail != widget.isThumbnail;
    if (targetChanged) {
      _bindFrameListenable();
    }
    if (oldWidget.machineId != widget.machineId ||
        oldWidget.terminalAddr != widget.terminalAddr) {
      _disposeAllImages();
      _syncKittyImages();
    } else if (targetChanged) {
      _syncKittyImages();
    }
  }

  void _onFrameUpdated() {
    if (_disposed || !mounted) return;
    _syncKittyImages();
    setState(() {});
  }

  FfiTerminalFrame? get _currentFrame => _frameListenable?.value;

  void _syncKittyImages() {
    final kittyFrames = widget.controller.kittyFramesFor(
      widget.machineId,
      widget.terminalAddr,
    );
    final frame = _currentFrame;
    final removedIds = frame?.delta.removedImageIds;
    if (removedIds != null) {
      for (final id in removedIds) {
        final removed = _decodedImages.remove(id);
        removed?.image.dispose();
        _decodingIds.remove(id);
      }
    }

    // Evict images no longer present in the controller cache.
    final staleIds = _decodedImages.keys
        .where((id) => !kittyFrames.containsKey(id))
        .toList(growable: false);
    for (final id in staleIds) {
      _decodedImages.remove(id)?.image.dispose();
    }

    for (final entry in kittyFrames.entries) {
      final id = entry.key;
      final raw = entry.value;
      final existing = _decodedImages[id];
      if (existing != null && existing.generation == raw.generation) {
        continue;
      }
      if (_decodingIds.contains(id) ||
          raw.width <= 0 ||
          raw.height <= 0 ||
          raw.rgba.length < raw.width * raw.height * 4) {
        continue;
      }
      _decodingIds.add(id);
      ui.decodeImageFromPixels(
        raw.rgba,
        raw.width,
        raw.height,
        ui.PixelFormat.rgba8888,
        (ui.Image decoded) {
          _decodingIds.remove(id);
          if (_disposed || !mounted) {
            decoded.dispose();
            return;
          }
          final previous = _decodedImages[id];
          previous?.image.dispose();
          _decodedImages[id] = _DecodedKittyImage(
            generation: raw.generation,
            image: decoded,
          );
          setState(() {});
        },
      );
    }

    // Drive Kitty animation timer only when images exist and animations are allowed.
    final hasKitty =
        kittyFrames.isNotEmpty || (frame?.delta.imagePlacements.isNotEmpty ?? false);
    if (hasKitty && !widget.isThumbnail) {
      _scheduleKittyTick();
    } else {
      _kittyAnimTimer?.cancel();
      _kittyAnimTimer = null;
    }
  }

  void _scheduleKittyTick([Duration delay = const Duration(milliseconds: 120)]) {
    if (_disposed || !mounted) return;
    if (_kittyAnimTimer != null && _kittyAnimTimer!.isActive) return;
    _kittyAnimTimer = Timer(delay, () async {
      _kittyAnimTimer = null;
      if (_disposed || !mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) return;
      try {
        final nowMs = BigInt.from(DateTime.now().millisecondsSinceEpoch);
        final res = await widget.controller.client.tickKittyAnimations(
          nowMs: nowMs,
        );
        if (_disposed || !mounted) return;
        final nextMs = res.nextDueMs;
        if (nextMs != null) {
          final deltaMs = (nextMs - nowMs).toInt().clamp(16, 1000);
          _scheduleKittyTick(Duration(milliseconds: deltaMs));
        }
      } catch (_) {
        // Ignore transient bridge errors during teardown.
      }
    });
  }

  void _disposeAllImages() {
    for (final entry in _decodedImages.values) {
      entry.image.dispose();
    }
    _decodedImages.clear();
    _decodingIds.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    _kittyAnimTimer?.cancel();
    _frameListenable?.removeListener(_onFrameUpdated);
    _frameListenable = null;
    _disposeAllImages();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final prefs = widget.controller.snapshot?.preferences;
    final preset = AnywhereThemePresetMapping.of(context);
    final palette = GhosttyTerminalPalette.resolve(
      schemeIdOrConfig: prefs?.ghosttyScheme,
      tokens: tokens,
      preset: preset,
    );
    final baseFontSize = widget.overrideFontSize ??
        (widget.isThumbnail ? 6.5 : (prefs?.fontSize ?? 13.0));
    final fontSize = (baseFontSize * widget.zoomScale).clamp(5.0, 28.0);
    final fontFamily =
        prefs?.fontFamily ?? AnywhereTypography.defaultMonoFontFamily;
    final ligatures = prefs?.ligatures ?? true;
    final imageMap = <int, ui.Image>{
      for (final entry in _decodedImages.entries) entry.key: entry.value.image,
    };

    return RepaintBoundary(
      child: TerminalCanvasLeaf(
        key: widget.renderBoxKey,
        frame: _currentFrame,
        palette: palette,
        tokens: tokens,
        fontFamily: fontFamily,
        fontSize: fontSize,
        ligatures: ligatures,
        panOffsetX: widget.panOffsetX,
        kittyImages: imageMap,
        isThumbnail: widget.isThumbnail,
        onMetricsChanged: widget.onMetricsChanged,
      ),
    );
  }
}

/// Custom `LeafRenderObjectWidget` mounting `TerminalCanvasRenderBox`.
class TerminalCanvasLeaf extends LeafRenderObjectWidget {
  const TerminalCanvasLeaf({
    super.key,
    required this.frame,
    required this.palette,
    required this.tokens,
    required this.fontFamily,
    required this.fontSize,
    required this.ligatures,
    required this.panOffsetX,
    required this.kittyImages,
    this.isThumbnail = false,
    this.onMetricsChanged,
  });

  final FfiTerminalFrame? frame;
  final GhosttyTerminalPalette palette;
  final AnywhereTokens tokens;
  final String fontFamily;
  final double fontSize;
  final bool ligatures;
  final double panOffsetX;
  final Map<int, ui.Image> kittyImages;
  final bool isThumbnail;
  final void Function(double cellWidth, double cellHeight)? onMetricsChanged;

  @override
  TerminalCanvasRenderBox createRenderObject(BuildContext context) {
    return TerminalCanvasRenderBox(
      frame: frame,
      palette: palette,
      tokens: tokens,
      fontFamily: fontFamily,
      fontSize: fontSize,
      ligatures: ligatures,
      panOffsetX: panOffsetX,
      kittyImages: kittyImages,
      isThumbnail: isThumbnail,
      onMetricsChanged: onMetricsChanged,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    TerminalCanvasRenderBox renderObject,
  ) {
    renderObject
      ..frame = frame
      ..palette = palette
      ..tokens = tokens
      ..fontFamily = fontFamily
      ..fontSize = fontSize
      ..ligatures = ligatures
      ..panOffsetX = panOffsetX
      ..kittyImages = kittyImages
      ..isThumbnail = isThumbnail
      ..onMetricsChanged = onMetricsChanged;
  }
}

/// Whether [row] is part of the input the cursor sits in: the cursor's row, the rows above that
/// run into it (a wrapped line, a `│` box, a shared background), and one row either side for the
/// box's borders or padding. Programs may hide the cursor while keeping it at the caret, so only
/// its position counts.
bool rowIsInInput(Map<int, FfiDirtyRow> rows, int? cursorRow, int row) {
  if (cursorRow == null) return false;
  var top = cursorRow;
  while (top > 0 && _runsInto(rows[top - 1], rows[top])) {
    top--;
  }
  return row >= top - 1 && row <= cursorRow + 1;
}

bool _runsInto(FfiDirtyRow? above, FfiDirtyRow? below) {
  if (above == null || below == null) return false;
  if (above.wrapped) return true;
  final a = above.runs.firstOrNull;
  final b = below.runs.firstOrNull;
  if (a == null || b == null) return false;
  if (a.style.bg != null && a.style.bg == b.style.bg) return true;
  String lead(FfiDirtyRow r) => r.runs.map((run) => run.text).join().trimLeft();
  return lead(above).startsWith('│') && lead(below).startsWith('│');
}

/// High-throughput terminal `RenderBox` painting incremental dirty-row deltas,
/// 24-bit RGB styling, underline styles, wide cells, selection/search overlays,
/// cursor styles, and z-ordered Kitty RGBA8888 image placements.
class TerminalCanvasRenderBox extends RenderBox {
  TerminalCanvasRenderBox({
    required FfiTerminalFrame? frame,
    required this._palette,
    required this._tokens,
    required this._fontFamily,
    required this._fontSize,
    required this._ligatures,
    required this._panOffsetX,
    required this._kittyImages,
    required this._isThumbnail,
    this.onMetricsChanged,
  }) {
    _measureCellMetrics();
    _applyFrame(frame);
  }

  FfiTerminalFrame? _frame;
  GhosttyTerminalPalette _palette;
  AnywhereTokens _tokens;
  String _fontFamily;
  double _fontSize;
  bool _ligatures;
  double _panOffsetX;
  Map<int, ui.Image> _kittyImages;
  bool _isThumbnail;
  void Function(double cellWidth, double cellHeight)? onMetricsChanged;

  int _gridCols = 80;
  int _gridRows = 24;
  double _cellWidth = 7.8;
  double _cellHeight = 18.0;
  String _lastTerminalKey = '';
  final Map<int, FfiDirtyRow> _rowsByY = <int, FfiDirtyRow>{};

  int get gridCols => _gridCols;
  int get gridRows => _gridRows;
  double get cellWidth => _cellWidth;
  double get cellHeight => _cellHeight;
  int get cachedRowCount => _rowsByY.length;

  /// Total horizontal pixel width of the remote terminal grid.
  double get contentWidth => _gridCols * _cellWidth;

  /// How far the grid is drawn upward when it is taller than the view (the keyboard has just
  /// shrunk it and the Terminal is not refitted yet), so the bottom rows stay in sight.
  double get rowShift =>
      hasSize ? math.max(0.0, _gridRows * _cellHeight - size.height) : 0.0;

  /// Whether [row] is part of the input the cursor sits in.
  bool isInputRow(int row) => rowIsInInput(_rowsByY, _frame?.delta.cursor.viewportRow, row);

  /// Converts a local viewport coordinate into a clamped `(col, row)` cell pair.
  ({int col, int row}) cellAtOffset(Offset localPosition) {
    final col = ((localPosition.dx + _panOffsetX) / _cellWidth)
        .floor()
        .clamp(0, math.max(0, _gridCols - 1))
        .toInt();
    final row = ((localPosition.dy + rowShift) / _cellHeight)
        .floor()
        .clamp(0, math.max(0, _gridRows - 1))
        .toInt();
    return (col: col, row: row);
  }

  set frame(FfiTerminalFrame? value) {
    if (identical(_frame, value)) return;
    _applyFrame(value);
    markNeedsPaint();
  }

  void _applyFrame(FfiTerminalFrame? value) {
    _frame = value;
    if (value == null) {
      _rowsByY.clear();
      return;
    }
    final key = '${value.machineId}/${value.terminalAddr}/${value.isThumbnail}';
    final delta = value.delta;
    final dimsChanged =
        delta.cols != _gridCols || delta.rows != _gridRows || key != _lastTerminalKey;
    _lastTerminalKey = key;
    _gridCols = math.max(1, delta.cols);
    _gridRows = math.max(1, delta.rows);

    if (dimsChanged || delta.dirty == FfiDirtyKind.full) {
      _rowsByY.clear();
    }
    for (final row in delta.dirtyRows) {
      if (row.y >= 0 && row.y < _gridRows) {
        _rowsByY[row.y] = row;
      }
    }
  }

  set palette(GhosttyTerminalPalette value) {
    if (_palette == value) return;
    _palette = value;
    markNeedsPaint();
  }

  set tokens(AnywhereTokens value) {
    if (_tokens == value) return;
    _tokens = value;
    markNeedsPaint();
  }

  set fontFamily(String value) {
    if (_fontFamily == value) return;
    _fontFamily = value;
    _measureCellMetrics();
    markNeedsPaint();
  }

  set fontSize(double value) {
    if ((_fontSize - value).abs() < 0.05) return;
    _fontSize = value;
    _measureCellMetrics();
    markNeedsPaint();
  }

  set ligatures(bool value) {
    if (_ligatures == value) return;
    _ligatures = value;
    markNeedsPaint();
  }

  set panOffsetX(double value) {
    if ((_panOffsetX - value).abs() < 0.25) return;
    _panOffsetX = value;
    markNeedsPaint();
  }

  set kittyImages(Map<int, ui.Image> value) {
    _kittyImages = value;
    markNeedsPaint();
  }

  set isThumbnail(bool value) {
    if (_isThumbnail == value) return;
    _isThumbnail = value;
    markNeedsPaint();
  }

  void _measureCellMetrics() {
    final tp = TextPainter(
      text: TextSpan(
        text: 'M',
        style: AnywhereTypography.terminalMono(
          color: _palette.foreground,
          fontFamily: _fontFamily,
          fontSize: _fontSize,
          ligatures: _ligatures,
          height: _isThumbnail ? 1.25 : 1.4,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final measuredW = tp.width > 1.0 ? tp.width : _fontSize * 0.6;
    final measuredH = tp.height > 1.0 ? tp.height : _fontSize * 1.4;
    tp.dispose();

    final changed =
        (_cellWidth - measuredW).abs() > 0.05 || (_cellHeight - measuredH).abs() > 0.05;
    _cellWidth = measuredW;
    _cellHeight = measuredH;
    if (changed && onMetricsChanged != null) {
      scheduleMicrotask(() => onMetricsChanged?.call(_cellWidth, _cellHeight));
    }
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool hitTestSelf(Offset position) => true;

  static Color _fromRgb(FfiRgb rgb) =>
      Color.fromARGB(255, rgb.r, rgb.g, rgb.b);

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final bounds = offset & size;
    canvas.save();
    canvas.clipRect(bounds);

    final delta = _frame?.delta;
    final defaultBg = _palette.background;
    final defaultFg = _palette.foreground;

    // 1. Terminal canvas background.
    canvas.drawRect(bounds, Paint()..color = defaultBg);

    if (delta == null) {
      canvas.restore();
      return;
    }

    // Apply Observer horizontal pan inside clipped viewport.
    canvas.translate(offset.dx - _panOffsetX, offset.dy - rowShift);

    final placements = delta.imagePlacements;
    // 2. Kitty placements below background.
    _paintKittyLayer(canvas, placements, FfiImageLayer.belowBackground);

    final visibleRows = math.min(
      _gridRows,
      ((size.height + rowShift) / _cellHeight).ceil() + 1,
    );

    // 3. Cell background rectangles.
    final bgPaint = Paint()..style = PaintingStyle.fill;
    for (var y = 0; y < visibleRows; y++) {
      final row = _rowsByY[y];
      if (row == null) continue;
      final top = y * _cellHeight;
      for (final run in row.runs) {
        final style = run.style;
        Color? runBg;
        if (style.inverse) {
          runBg = style.fg != null ? _fromRgb(style.fg!) : defaultFg;
        } else if (style.bg != null) {
          runBg = _fromRgb(style.bg!);
        }
        if (runBg != null) {
          bgPaint.color = runBg;
          canvas.drawRect(
            Rect.fromLTWH(
              run.startCol * _cellWidth,
              top,
              run.colWidth * _cellWidth,
              _cellHeight,
            ),
            bgPaint,
          );
        }
      }
    }

    // 4. Kitty placements below text.
    _paintKittyLayer(canvas, placements, FfiImageLayer.belowText);

    // 5. Search match highlights.
    if (delta.searchMatches.isNotEmpty) {
      final matchPaint = Paint()..style = PaintingStyle.fill;
      for (final match in delta.searchMatches) {
        if (match.row < 0 || match.row >= visibleRows) continue;
        final cols = math.max(1, match.endCol - match.startCol);
        matchPaint.color = match.isSelected
            ? _tokens.signalNeedsYou.withValues(alpha: 0.48)
            : _tokens.signalNeedsYouBg;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              match.startCol * _cellWidth,
              match.row * _cellHeight,
              cols * _cellWidth,
              _cellHeight,
            ),
            const Radius.circular(2),
          ),
          matchPaint,
        );
      }
    }

    // 6. Selection highlight ranges.
    if (delta.selectionRanges.isNotEmpty) {
      final selPaint = Paint()
        ..color = _palette.selectionBackground
        ..style = PaintingStyle.fill;
      for (final range in delta.selectionRanges) {
        if (range.row < 0 || range.row >= visibleRows) continue;
        final cols = math.max(1, range.endCol - range.startCol + 1);
        canvas.drawRect(
          Rect.fromLTWH(
            range.startCol * _cellWidth,
            range.row * _cellHeight,
            cols * _cellWidth,
            _cellHeight,
          ),
          selPaint,
        );
      }
    }

    // 7. Styled text runs + underlines + strikethrough + overline.
    for (var y = 0; y < visibleRows; y++) {
      final row = _rowsByY[y];
      if (row == null) continue;
      final top = y * _cellHeight;
      for (final run in row.runs) {
        if (run.style.invisible || run.text.isEmpty) continue;
        final style = run.style;
        var fg = style.inverse
            ? (style.bg != null ? _fromRgb(style.bg!) : defaultBg)
            : (style.fg != null ? _fromRgb(style.fg!) : defaultFg);
        if (style.faint) {
          fg = fg.withValues(alpha: 0.58);
        }

        final left = run.startCol * _cellWidth;
        final runWidth = run.colWidth * _cellWidth;

        final tp = TextPainter(
          text: TextSpan(
            text: run.text,
            style: AnywhereTypography.terminalMono(
              color: fg,
              fontFamily: _fontFamily,
              fontSize: _fontSize,
              ligatures: _ligatures,
              fontWeight: style.bold ? FontWeight.w700 : FontWeight.w400,
              fontStyle: style.italic ? FontStyle.italic : FontStyle.normal,
              height: _isThumbnail ? 1.25 : 1.4,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        tp.paint(canvas, Offset(left, top));
        tp.dispose();

        final lineColor = style.underlineColor != null
            ? _fromRgb(style.underlineColor!)
            : fg;

        if (style.underline != FfiUnderlineStyle.none) {
          _paintUnderline(
            canvas,
            style.underline,
            left,
            top + _cellHeight - 2.0,
            runWidth,
            lineColor,
          );
        } else if (run.hyperlinkId != null) {
          _paintUnderline(
            canvas,
            FfiUnderlineStyle.dotted,
            left,
            top + _cellHeight - 1.5,
            runWidth,
            fg.withValues(alpha: 0.55),
          );
        }

        if (style.strikethrough) {
          canvas.drawLine(
            Offset(left, top + _cellHeight * 0.52),
            Offset(left + runWidth, top + _cellHeight * 0.52),
            Paint()
              ..color = fg
              ..strokeWidth = 1.0,
          );
        }
        if (style.overline) {
          canvas.drawLine(
            Offset(left, top + 1.0),
            Offset(left + runWidth, top + 1.0),
            Paint()
              ..color = fg
              ..strokeWidth = 1.0,
          );
        }
      }
    }

    // 8. Terminal cursor.
    final cursor = delta.cursor;
    if (cursor.visible &&
        !_isThumbnail &&
        cursor.viewportCol != null &&
        cursor.viewportRow != null) {
      final cCol = cursor.viewportCol!;
      final cRow = cursor.viewportRow!;
      if (cRow >= 0 && cRow < visibleRows && cCol >= 0 && cCol < _gridCols) {
        final cursorColor = delta.cursorColor != null
            ? _fromRgb(delta.cursorColor!)
            : _palette.cursor;
        final cursorRect = Rect.fromLTWH(
          cCol * _cellWidth,
          cRow * _cellHeight,
          cursor.wideTail ? _cellWidth * 2 : _cellWidth,
          _cellHeight,
        );
        switch (cursor.style) {
          case FfiCursorStyle.block:
            canvas.drawRect(
              cursorRect,
              Paint()..color = cursorColor.withValues(alpha: 0.65),
            );
          case FfiCursorStyle.blockHollow:
            canvas.drawRect(
              cursorRect.deflate(0.75),
              Paint()
                ..color = cursorColor
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.5,
            );
          case FfiCursorStyle.bar:
            canvas.drawRect(
              Rect.fromLTWH(cursorRect.left, cursorRect.top, 2.0, _cellHeight),
              Paint()..color = cursorColor,
            );
          case FfiCursorStyle.underline:
            canvas.drawRect(
              Rect.fromLTWH(
                cursorRect.left,
                cursorRect.bottom - 2.0,
                cursorRect.width,
                2.0,
              ),
              Paint()..color = cursorColor,
            );
        }
      }
    }

    // 9. Kitty placements above text.
    _paintKittyLayer(canvas, placements, FfiImageLayer.aboveText);

    canvas.restore();
  }

  void _paintKittyLayer(
    Canvas canvas,
    List<FfiImagePlacement> placements,
    FfiImageLayer layer,
  ) {
    if (placements.isEmpty || _kittyImages.isEmpty) return;
    final matching = placements.where((p) => p.layer == layer).toList()
      ..sort((a, b) => a.z.compareTo(b.z));
    final imgPaint = Paint()..filterQuality = FilterQuality.low;

    for (final p in matching) {
      final img = _kittyImages[p.imageId];
      if (img == null) continue;
      final dstLeft = p.viewportCol * _cellWidth + p.cellOffsetX;
      final dstTop = p.viewportRow * _cellHeight + p.cellOffsetY;
      final dstW = p.pixelWidth > 0
          ? p.pixelWidth.toDouble()
          : math.max(1, p.gridCols) * _cellWidth;
      final dstH = p.pixelHeight > 0
          ? p.pixelHeight.toDouble()
          : math.max(1, p.gridRows) * _cellHeight;
      final srcW = p.sourceWidth > 0 ? p.sourceWidth.toDouble() : img.width.toDouble();
      final srcH = p.sourceHeight > 0 ? p.sourceHeight.toDouble() : img.height.toDouble();
      final srcRect = Rect.fromLTWH(
        p.sourceX.toDouble(),
        p.sourceY.toDouble(),
        srcW,
        srcH,
      );
      final dstRect = Rect.fromLTWH(dstLeft, dstTop, dstW, dstH);
      canvas.drawImageRect(img, srcRect, dstRect, imgPaint);
    }
  }

  void _paintUnderline(
    Canvas canvas,
    FfiUnderlineStyle style,
    double left,
    double y,
    double width,
    Color color,
  ) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    switch (style) {
      case FfiUnderlineStyle.none:
        return;
      case FfiUnderlineStyle.single:
        canvas.drawLine(Offset(left, y), Offset(left + width, y), paint);
      case FfiUnderlineStyle.double:
        canvas.drawLine(Offset(left, y - 1.5), Offset(left + width, y - 1.5), paint);
        canvas.drawLine(Offset(left, y + 0.5), Offset(left + width, y + 0.5), paint);
      case FfiUnderlineStyle.curly:
        final path = Path()..moveTo(left, y);
        const step = 3.0;
        var x = left;
        var up = true;
        while (x < left + width) {
          final nextX = math.min(x + step, left + width);
          path.quadraticBezierTo(
            (x + nextX) / 2,
            up ? y - 2.0 : y + 2.0,
            nextX,
            y,
          );
          x = nextX;
          up = !up;
        }
        canvas.drawPath(path, paint);
      case FfiUnderlineStyle.dotted:
        var x = left;
        while (x < left + width) {
          canvas.drawLine(Offset(x, y), Offset(math.min(x + 1.5, left + width), y), paint);
          x += 3.5;
        }
      case FfiUnderlineStyle.dashed:
        var x = left;
        while (x < left + width) {
          canvas.drawLine(Offset(x, y), Offset(math.min(x + 4.5, left + width), y), paint);
          x += 7.5;
        }
    }
  }
}
