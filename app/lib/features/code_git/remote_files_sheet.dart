import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import '../../theme/instrument_spinner.dart';
import '../settings/instrument_chrome.dart';

/// Lazy remote directory explorer and read-only syntax-tinted file preview sheet.
class RemoteFilesSheet extends StatefulWidget {
  const RemoteFilesSheet({
    super.key,
    required this.controller,
    required this.machineId,
    required this.rootPath,
    this.highlightFilePath,
    this.highlightLine,
    this.highlightEndLine,
    this.onInsertPath,
  });

  final AnywhereController controller;
  final String machineId;
  final String rootPath;
  final String? highlightFilePath;
  final int? highlightLine;
  final int? highlightEndLine;
  final void Function(String path)? onInsertPath;

  @override
  State<RemoteFilesSheet> createState() => _RemoteFilesSheetState();
}

class _RemoteFilesSheetState extends State<RemoteFilesSheet> {
  final Map<String, List<FfiFileEntry>> _childrenByRelPath =
      <String, List<FfiFileEntry>>{};
  final Set<String> _expandedDirs = <String>{};
  final Set<String> _loadingDirs = <String>{};
  final ScrollController _previewScrollController = ScrollController();

  int _opCounter = 0;
  String? _activeOpId;
  bool _anyLimited = false;
  bool _loadingRoot = false;
  bool _loadingPreview = false;
  String? _error;
  String _selectedBreadcrumb = '';
  FfiFilePreview? _preview;
  int? _highlightStart;
  int? _highlightEnd;
  String? _feedbackMessage;

  @override
  void initState() {
    super.initState();
    _highlightStart = widget.highlightLine;
    _highlightEnd = widget.highlightEndLine ?? widget.highlightLine;
    if (widget.highlightFilePath != null &&
        widget.highlightFilePath!.trim().isNotEmpty) {
      _openFilePreview(widget.highlightFilePath!.trim());
    } else {
      _loadDirectory('');
    }
  }

  @override
  void dispose() {
    _previewScrollController.dispose();
    super.dispose();
  }

  String _nextOpId(String prefix) => '$prefix-${++_opCounter}';

  int get _loadedEntryCount {
    var total = 0;
    for (final list in _childrenByRelPath.values) {
      total += list.length;
    }
    return total;
  }

  String _joinPath(String root, String relPath) {
    if (relPath.isEmpty) return root;
    if (relPath.startsWith('/')) return relPath;
    final cleanRoot =
        root.endsWith('/') ? root.substring(0, root.length - 1) : root;
    return '$cleanRoot/$relPath';
  }

  Future<void> _cancelActiveOp() async {
    final opId = _activeOpId;
    if (opId == null) return;
    await widget.controller.client.cancelRemoteOp(opId: opId);
    if (!mounted) return;
    setState(() {
      _activeOpId = null;
      _loadingRoot = false;
      _loadingPreview = false;
      _loadingDirs.clear();
    });
  }

  Future<void> _loadDirectory(String relPath) async {
    final opId = _nextOpId('ls');
    setState(() {
      _activeOpId = opId;
      _error = null;
      if (relPath.isEmpty) {
        _loadingRoot = true;
      } else {
        _loadingDirs.add(relPath);
      }
    });
    try {
      final listing = await widget.controller.client.listRemoteDirectory(
        opId: opId,
        machineId: widget.machineId,
        root: widget.rootPath,
        relPath: relPath,
        totalSoFar: _loadedEntryCount,
      );
      if (!mounted) return;
      final sorted = List<FfiFileEntry>.from(listing.entries)
        ..sort((a, b) {
          if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      setState(() {
        _childrenByRelPath[relPath] = sorted;
        if (listing.limited) _anyLimited = true;
        if (relPath.isNotEmpty) {
          _expandedDirs.add(relPath);
        }
        _loadingRoot = false;
        _loadingDirs.remove(relPath);
        if (_activeOpId == opId) _activeOpId = null;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _loadingRoot = false;
        _loadingDirs.remove(relPath);
        if (_activeOpId == opId) _activeOpId = null;
      });
    }
  }

  Future<void> _toggleDir(FfiFileEntry entry) async {
    setState(() => _selectedBreadcrumb = entry.relPath);
    if (_expandedDirs.contains(entry.relPath)) {
      setState(() => _expandedDirs.remove(entry.relPath));
      return;
    }
    if (_childrenByRelPath.containsKey(entry.relPath)) {
      setState(() => _expandedDirs.add(entry.relPath));
      return;
    }
    await _loadDirectory(entry.relPath);
  }

  Future<void> _openFilePreview(String fullPath, {String? relPath}) async {
    final opId = _nextOpId('preview');
    setState(() {
      _activeOpId = opId;
      _loadingPreview = true;
      _error = null;
      _feedbackMessage = null;
      if (relPath != null) {
        _selectedBreadcrumb = relPath;
        _highlightStart = null;
        _highlightEnd = null;
      }
    });
    try {
      final preview = await widget.controller.client.previewRemoteFile(
        opId: opId,
        machineId: widget.machineId,
        path: fullPath,
      );
      if (!mounted) return;
      setState(() {
        _preview = preview;
        _loadingPreview = false;
        if (_activeOpId == opId) _activeOpId = null;
      });
      if (_highlightStart != null && _highlightStart! > 1) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_previewScrollController.hasClients) {
            final targetOffset = ((_highlightStart! - 2) * 20.0).clamp(
              0.0,
              _previewScrollController.position.maxScrollExtent,
            );
            _previewScrollController.jumpTo(targetOffset);
          }
        });
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _loadingPreview = false;
        if (_activeOpId == opId) _activeOpId = null;
      });
    }
  }

  Future<void> _copyPath(String path) async {
    await widget.controller.platform.mediaAndClipboard.writeClipboardText(path);
    if (!mounted) return;
    setState(() => _feedbackMessage = 'Copied path to clipboard');
  }

  Future<void> _insertPath(String path) async {
    if (widget.onInsertPath != null) {
      widget.onInsertPath!(path);
      if (mounted) {
        setState(() => _feedbackMessage = 'Inserted path into terminal');
      }
      return;
    }
    final focused = widget.controller.snapshot?.focusedTerminal;
    if (focused != null && focused.contains('/')) {
      final slash = focused.indexOf('/');
      final mId = focused.substring(0, slash);
      final addr = focused.substring(slash + 1);
      await widget.controller.client.sendTerminalText(
        machineId: mId,
        terminalAddr: addr,
        text: path,
      );
      if (mounted) {
        setState(() => _feedbackMessage = 'Sent path to active terminal');
      }
    }
  }

  List<_FlatTreeNode> _flattenTree(String parentRel, int depth) {
    final entries = _childrenByRelPath[parentRel] ?? const <FfiFileEntry>[];
    final rows = <_FlatTreeNode>[];
    for (final entry in entries) {
      rows.add(_FlatTreeNode(entry: entry, depth: depth));
      if (entry.isDir && _expandedDirs.contains(entry.relPath)) {
        rows.addAll(_flattenTree(entry.relPath, depth + 1));
      }
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final gutter = instrumentGutter(context);
    final isBusy = _activeOpId != null;

    return InstrumentSheetFrame(
      title: _preview != null ? 'File Preview' : 'Remote Files',
      subtitle: '${widget.machineId} · ${widget.rootPath}',
      leadingIcon:
          _preview != null ? LucideIcons300.fileCode : LucideIcons300.folderTree,
      actions: <Widget>[
        if (_preview != null)
          InstrumentIconButton(
            key: const ValueKey<String>('preview-back-to-tree'),
            icon: LucideIcons300.chevronLeft,
            tooltip: 'Back to file tree',
            onPressed: () {
              setState(() {
                _preview = null;
                _feedbackMessage = null;
              });
              if (!_childrenByRelPath.containsKey('')) {
                _loadDirectory('');
              }
            },
          ),
        if (isBusy)
          TextButton.icon(
            key: const ValueKey<String>('remote-op-cancel'),
            onPressed: _cancelActiveOp,
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: tokens.signalNeedsYou,
            ),
            icon: const Icon(LucideIcons300.ban, size: 15),
            label: const Text('Cancel'),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildBreadcrumbBar(tokens, gutter),
          if (_error != null)
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
              child: InstrumentCallout(
                icon: LucideIcons300.triangleAlert,
                title: 'Remote file error',
                body: _error,
                accentColor: tokens.signalDanger,
              ),
            ),
          if (_feedbackMessage != null)
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
              child: InstrumentCallout(
                icon: LucideIcons300.check,
                title: _feedbackMessage!,
                accentColor: tokens.signalPositive,
              ),
            ),
          Expanded(
            child: _preview != null || _loadingPreview
                ? _buildFilePreview(tokens, gutter)
                : _buildDirectoryTree(tokens, gutter),
          ),
        ],
      ),
    );
  }

  Widget _buildBreadcrumbBar(AnywhereTokens tokens, double gutter) {
    final segments = _selectedBreadcrumb
        .split('/')
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    final rootLabel =
        widget.rootPath.split('/').where((s) => s.isNotEmpty).lastOrNull ??
            widget.rootPath;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 4),
      decoration: BoxDecoration(
        color: tokens.bgSurfaceRaised.withValues(alpha: 0.45),
        border: Border(bottom: BorderSide(color: tokens.borderHairline)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: <Widget>[
            _breadcrumbPill(
              key: const ValueKey<String>('breadcrumb-root'),
              tokens: tokens,
              label: rootLabel,
              icon: LucideIcons300.hardDrive,
              active: segments.isEmpty,
              onTap: () {
                setState(() {
                  _preview = null;
                  _selectedBreadcrumb = '';
                });
                if (!_childrenByRelPath.containsKey('')) {
                  _loadDirectory('');
                }
              },
            ),
            for (var i = 0; i < segments.length; i++) ...<Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: ExcludeSemantics(
                  child: Icon(
                    LucideIcons300.chevronRight,
                    size: 13,
                    color: tokens.fgMuted,
                  ),
                ),
              ),
              _breadcrumbPill(
                tokens: tokens,
                label: segments[i],
                active: i == segments.length - 1,
                onTap: i == segments.length - 1
                    ? null
                    : () {
                        final targetRel = segments.sublist(0, i + 1).join('/');
                        setState(() {
                          _preview = null;
                          _selectedBreadcrumb = targetRel;
                        });
                        if (!_childrenByRelPath.containsKey(targetRel)) {
                          _loadDirectory(targetRel);
                        }
                      },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _breadcrumbPill({
    Key? key,
    required AnywhereTokens tokens,
    required String label,
    IconData? icon,
    required bool active,
    VoidCallback? onTap,
  }) {
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Center(
          widthFactor: 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: active
                  ? tokens.bgSurface
                  : tokens.bgSurfaceRaised.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: active
                    ? tokens.signalDone.withValues(alpha: 0.4)
                    : tokens.borderHairline,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (icon != null) ...<Widget>[
                  ExcludeSemantics(
                    child: Icon(
                      icon,
                      size: 12,
                      color: active ? tokens.signalDone : tokens.fgMuted,
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: AnywhereTypography.microMeta(tokens).copyWith(
                    color: active ? tokens.fgPrimary : tokens.fgSecondary,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDirectoryTree(AnywhereTokens tokens, double gutter) {
    if (_loadingRoot && !_childrenByRelPath.containsKey('')) {
      return Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            InstrumentSpinner(
              size: 16,
              color: tokens.signalDone,
            ),
            const SizedBox(width: 10),
            Text(
              'Listing remote directory...',
              style: AnywhereTypography.cardSecondary(tokens),
            ),
          ],
        ),
      );
    }

    final nodes = _flattenTree('', 0);
    return ListView(
      padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 24),
      children: <Widget>[
        if (_anyLimited) ...<Widget>[
          InstrumentCallout(
            icon: LucideIcons300.triangleAlert,
            title: 'Directory listing truncated',
            body:
                'Showing up to 500 entries per folder (5,000 total cap). Open a subdirectory to inspect deeper paths.',
            accentColor: tokens.signalNeedsYou,
          ),
          const SizedBox(height: 10),
        ],
        if (nodes.isEmpty)
          InstrumentCard(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Directory is empty.',
              style: AnywhereTypography.cardSecondary(tokens),
            ),
          )
        else
          ...nodes.map((node) {
            final entry = node.entry;
            final isExpanded = _expandedDirs.contains(entry.relPath);
            final isLoadingDir = _loadingDirs.contains(entry.relPath);
            final isSymlink = entry.name.endsWith('@');
            final icon = entry.isDir
                ? (isExpanded ? LucideIcons300.folderOpen : LucideIcons300.folder)
                : (isSymlink ? LucideIcons300.link : _iconForFile(entry.name));

            return Padding(
              padding: EdgeInsets.only(left: node.depth * 18.0, bottom: 5),
              child: InstrumentCard(
                key: ValueKey<String>('tree-entry-${entry.relPath}'),
                radius: 12,
                elevated: false,
                color: tokens.bgSurface,
                child: InkWell(
                  onTap: () {
                    if (entry.isDir) {
                      _toggleDir(entry);
                    } else {
                      _openFilePreview(
                        _joinPath(widget.rootPath, entry.relPath),
                        relPath: entry.relPath,
                      );
                    }
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        children: <Widget>[
                          if (entry.isDir) ...<Widget>[
                            ExcludeSemantics(
                              child: Icon(
                                isExpanded
                                    ? LucideIcons300.chevronDown
                                    : LucideIcons300.chevronRight,
                                size: 15,
                                color: tokens.fgMuted,
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          ExcludeSemantics(
                            child: Icon(
                              icon,
                              size: 16,
                              color: entry.isDir
                                  ? tokens.signalDone
                                  : tokens.fgSecondary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              entry.name,
                              style: AnywhereTypography.cardPrimary(tokens)
                                  .copyWith(
                                    fontSize: 13.5,
                                    fontWeight: entry.isDir
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isLoadingDir)
                            InstrumentSpinner(
                              size: 14,
                              color: tokens.signalDone,
                            )
                          else if (entry.isDir &&
                              _childrenByRelPath.containsKey(entry.relPath))
                            InstrumentBadge(
                              label:
                                  '${_childrenByRelPath[entry.relPath]!.length}',
                              foreground: tokens.fgMuted,
                              background: tokens.bgSurfaceRaised,
                              borderColor: tokens.borderHairline,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildFilePreview(AnywhereTokens tokens, double gutter) {
    if (_loadingPreview) {
      return Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            InstrumentSpinner(
              size: 16,
              color: tokens.signalDone,
            ),
            const SizedBox(width: 10),
            Text(
              'Loading file preview...',
              style: AnywhereTypography.cardSecondary(tokens),
            ),
          ],
        ),
      );
    }

    final preview = _preview;
    if (preview == null) return const SizedBox.shrink();

    final rawLines = (preview.content ?? '').split('\n');
    if (rawLines.isNotEmpty && rawLines.last.isEmpty) {
      rawLines.removeLast();
    }
    final isMarkdown = preview.language == 'md' ||
        preview.path.toLowerCase().endsWith('.md');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      preview.path,
                      style: AnywhereTypography.terminalMono(
                        color: tokens.fgPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: <Widget>[
                        InstrumentBadge(
                          label: preview.language.isEmpty
                              ? 'text'
                              : preview.language,
                          foreground: tokens.fgSecondary,
                          background: tokens.bgSurfaceRaised,
                        ),
                        InstrumentBadge(
                          label: '${preview.totalLines} lines',
                          foreground: tokens.fgMuted,
                          background: tokens.bgSurfaceRaised,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton.icon(
                key: const ValueKey<String>('preview-insert-path'),
                style: instrumentPrimaryButtonStyle(context),
                onPressed: () => _insertPath(preview.path),
                icon: const Icon(LucideIcons300.cornerDownLeft, size: 15),
                label: const Text('Insert path into terminal'),
              ),
              OutlinedButton.icon(
                key: const ValueKey<String>('preview-copy-path'),
                style: instrumentSecondaryButtonStyle(context),
                onPressed: () => _copyPath(preview.path),
                icon: const Icon(LucideIcons300.copy, size: 15),
                label: const Text('Copy Path'),
              ),
            ],
          ),
        ),
        if (preview.truncated)
          Padding(
            padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 8),
            child: InstrumentCallout(
              icon: LucideIcons300.triangleAlert,
              title: 'Preview truncated at 400 KiB',
              body: 'Read-only preview displays the first 400 KiB of the file.',
              accentColor: tokens.signalNeedsYou,
            ),
          ),
        Expanded(
          child: preview.isBinary
              ? Padding(
                  padding: EdgeInsets.all(gutter),
                  child: InstrumentCallout(
                    icon: LucideIcons300.fileQuestion,
                    title: 'Binary file cannot be previewed',
                    body: 'You can still copy or insert its remote path into the terminal.',
                    accentColor: tokens.fgSecondary,
                  ),
                )
              : Container(
                  margin: EdgeInsets.fromLTRB(gutter, 0, gutter, 16),
                  decoration: BoxDecoration(
                    color: tokens.bgTerminal,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListView.builder(
                    controller: _previewScrollController,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: rawLines.length,
                    itemBuilder: (BuildContext context, int index) {
                      final isLight =
                          Theme.of(context).brightness == Brightness.light;
                      final lineNumber = index + 1;
                      final text = rawLines[index];
                      final isHighlighted = _highlightStart != null &&
                          lineNumber >= _highlightStart! &&
                          lineNumber <= (_highlightEnd ?? _highlightStart!);

                      return Container(
                        key: ValueKey<String>(
                          isHighlighted
                              ? 'preview-line-highlighted-$lineNumber'
                              : 'preview-line-$lineNumber',
                        ),
                        color: isHighlighted ? tokens.signalNeedsYouBg : null,
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Container(
                                width: 3,
                                color: isHighlighted
                                    ? tokens.signalNeedsYou
                                    : Colors.transparent,
                              ),
                              Container(
                                color: isHighlighted
                                    ? tokens.signalNeedsYou.withValues(
                                        alpha: 0.08,
                                      )
                                    : tokens.bgSurface.withValues(
                                        alpha: isLight ? 0.55 : 0.42,
                                      ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                child: SizedBox(
                                  width: 36,
                                  child: Text(
                                    '$lineNumber',
                                    textAlign: TextAlign.right,
                                    style: AnywhereTypography.terminalMono(
                                      color: isHighlighted
                                          ? tokens.signalNeedsYou
                                          : tokens.fgMuted,
                                      fontSize: 11.5,
                                      fontWeight: isHighlighted
                                          ? FontWeight.w700
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                              ),
                              Container(
                                key: ValueKey<String>(
                                  'preview-gutter-divider-$lineNumber',
                                ),
                                width: 1,
                                color: isHighlighted
                                    ? tokens.signalNeedsYou.withValues(
                                        alpha: 0.4,
                                      )
                                    : tokens.borderHairline,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    0,
                                    2,
                                    10,
                                    2,
                                  ),
                                  child: Text.rich(
                                    _highlightSyntaxLine(
                                      text,
                                      tokens: tokens,
                                      isMarkdown: isMarkdown,
                                    ),
                                    style: AnywhereTypography.terminalMono(
                                      color: tokens.fgPrimary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  IconData _iconForFile(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.md') || lower.endsWith('.txt')) {
      return LucideIcons300.fileText;
    }
    if (lower.endsWith('.dart') ||
        lower.endsWith('.rs') ||
        lower.endsWith('.py') ||
        lower.endsWith('.ts') ||
        lower.endsWith('.js') ||
        lower.endsWith('.go') ||
        lower.endsWith('.json') ||
        lower.endsWith('.yaml') ||
        lower.endsWith('.toml')) {
      return LucideIcons300.fileCode;
    }
    return LucideIcons300.file;
  }
}

class _FlatTreeNode {
  const _FlatTreeNode({required this.entry, required this.depth});

  final FfiFileEntry entry;
  final int depth;
}

final RegExp _codeTokenPattern = RegExp(
  r'(//.*$|#.*$|"(?:\\.|[^"\\])*"|'
  "'(?:\\\\.|[^'\\\\])*'|"
  r'\b(?:class|struct|enum|fn|def|func|function|return|import|export|from|pub|const|final|let|var|async|await|if|else|for|while|match|switch|true|false|null|None|True|False)\b|'
  r'\b\d+(?:\.\d+)?\b)',
);

/// Lightweight semantic-token syntax tinting without external parser dependencies.
TextSpan _highlightSyntaxLine(
  String line, {
  required AnywhereTokens tokens,
  required bool isMarkdown,
}) {
  if (isMarkdown) {
    final trimmed = line.trimLeft();
    if (trimmed.startsWith('#')) {
      return TextSpan(
        text: line,
        style: TextStyle(
          color: tokens.signalDone,
          fontWeight: FontWeight.w700,
        ),
      );
    }
    if (trimmed.startsWith('```') || trimmed.startsWith('>')) {
      return TextSpan(
        text: line,
        style: TextStyle(color: tokens.fgMuted),
      );
    }
  }

  final spans = <InlineSpan>[];
  var cursor = 0;
  for (final match in _codeTokenPattern.allMatches(line)) {
    if (match.start > cursor) {
      spans.add(TextSpan(text: line.substring(cursor, match.start)));
    }
    final token = match.group(0)!;
    Color color;
    FontWeight? weight;
    if (token.startsWith('//') || token.startsWith('#')) {
      color = tokens.fgMuted;
    } else if (token.startsWith('"') || token.startsWith("'")) {
      color = tokens.signalPositive;
    } else if (RegExp(r'^\d').hasMatch(token)) {
      color = tokens.signalNeedsYou;
    } else {
      color = tokens.signalDone;
      weight = FontWeight.w600;
    }
    spans.add(
      TextSpan(
        text: token,
        style: TextStyle(color: color, fontWeight: weight),
      ),
    );
    cursor = match.end;
  }
  if (cursor < line.length) {
    spans.add(TextSpan(text: line.substring(cursor)));
  }
  return TextSpan(children: spans);
}
