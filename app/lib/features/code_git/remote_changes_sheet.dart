import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';

/// Remote repository git status, unified diff viewer, and pinned Stage all & Commit bar.
class RemoteChangesSheet extends StatefulWidget {
  const RemoteChangesSheet({
    super.key,
    required this.controller,
    required this.machineId,
    required this.repoPath,
  });

  final AnywhereController controller;
  final String machineId;
  final String repoPath;

  @override
  State<RemoteChangesSheet> createState() => _RemoteChangesSheetState();
}

class _RemoteChangesSheetState extends State<RemoteChangesSheet> {
  final TextEditingController _commitController = TextEditingController();

  late final RemoteOpScope _opScope = RemoteOpScope(widget.controller);
  FfiRepoStatus? _status;
  FfiChangedFile? _selectedFile;
  FfiFileDiff? _diff;
  FfiCommitResult? _lastCommit;
  bool _loadingStatus = true;
  bool _loadingDiff = false;
  bool _committing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _opScope.dispose();
    _commitController.dispose();
    super.dispose();
  }

  Future<void> _cancelActiveOp() async {
    if (!_opScope.isBusy) return;
    await _opScope.cancelActive();
    if (!mounted) return;
    setState(() {
      _loadingStatus = false;
      _loadingDiff = false;
    });
  }

  Future<void> _loadStatus() async {
    setState(() {
      _loadingStatus = true;
      _error = null;
    });
    try {
      final status = await _opScope.run(
        'git-status',
        (String opId) => widget.controller.client.getRepoStatus(
          opId: opId,
          machineId: widget.machineId,
          cwd: widget.repoPath,
        ),
      );
      if (!mounted) return;
      setState(() {
        _status = status;
        _loadingStatus = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _loadingStatus = false;
      });
    }
  }

  Future<void> _openDiff(FfiChangedFile file) async {
    final status = _status;
    if (status == null) return;
    setState(() {
      _selectedFile = file;
      _loadingDiff = true;
      _error = null;
    });
    try {
      final diff = await _opScope.run(
        'git-diff',
        (String opId) => widget.controller.client.getFileDiff(
          opId: opId,
          machineId: widget.machineId,
          root: status.root,
          path: file.path,
          isUntracked: file.untracked,
          hasHead: status.hasHead,
        ),
      );
      if (!mounted) return;
      setState(() {
        _diff = diff;
        _loadingDiff = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _loadingDiff = false;
      });
    }
  }

  Future<void> _commitAll() async {
    final status = _status;
    final message = _commitController.text.trim();
    if (status == null || message.isEmpty || _committing) return;
    setState(() {
      _committing = true;
      _error = null;
    });
    try {
      final result = await _opScope.run(
        'git-commit',
        (String opId) => widget.controller.client.gitCommitAll(
          opId: opId,
          machineId: widget.machineId,
          root: status.root,
          message: message,
        ),
      );
      if (!mounted) return;
      _commitController.clear();
      setState(() {
        _lastCommit = result;
        _committing = false;
        _selectedFile = null;
        _diff = null;
      });
      await _loadStatus();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _committing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final gutter = instrumentGutter(context);
    final status = _status;

    return HerdrSheetFrame(
      title: _selectedFile != null
          ? context.l10n.changesDiffTitle
          : context.l10n.changesTitle,
      subtitle: '${widget.machineId} · ${status?.root ?? widget.repoPath}',
      leadingIcon: _selectedFile != null
          ? LucideIcons300.fileDiff
          : LucideIcons300.gitCommitHorizontal,
      actions: <Widget>[
        if (_selectedFile != null)
          InstrumentIconButton(
            key: const ValueKey<String>('diff-back-btn'),
            icon: LucideIcons300.chevronLeft,
            tooltip: context.l10n.changesBack,
            onPressed: () => setState(() {
              _selectedFile = null;
              _diff = null;
            }),
          ),
        if (_opScope.isBusy)
          TextButton.icon(
            onPressed: _cancelActiveOp,
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: tokens.signalNeedsYou,
            ),
            icon: const Icon(LucideIcons300.ban, size: 15),
            label: Text(context.l10n.commonCancel),
          )
        else
          InstrumentIconButton(
            icon: LucideIcons300.refreshCw,
            tooltip: context.l10n.changesRefresh,
            onPressed: _loadStatus,
          ),
      ],
      bottomBar: _buildCommitBar(tokens, gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (status != null) _buildRepoHeader(status, tokens, gutter),
          if (_error != null)
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
              child: InstrumentCallout(
                icon: LucideIcons300.triangleAlert,
                title: context.l10n.changesFailed,
                body: _error,
                accentColor: tokens.signalDanger,
              ),
            ),
          if (_lastCommit != null)
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
              child: InstrumentCallout(
                icon: LucideIcons300.gitCommitHorizontal,
                title: context.l10n.changesCommitted(_lastCommit!.hash),
                body: _lastCommit!.summary,
                accentColor: tokens.signalPositive,
              ),
            ),
          Expanded(
            child: _selectedFile != null
                ? _buildDiffView(tokens, gutter)
                : _buildChangedFilesList(tokens, gutter),
          ),
        ],
      ),
    );
  }

  Widget _buildRepoHeader(
    FfiRepoStatus status,
    AnywhereTokens tokens,
    double gutter,
  ) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 10),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border(bottom: BorderSide(color: tokens.borderHairline)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          InstrumentBadge(
            icon: LucideIcons300.gitBranch,
            label: status.branch ?? context.l10n.changesDetached,
            foreground: tokens.fgPrimary,
            background: tokens.bgSurface,
            borderColor: tokens.borderHairline,
          ),
          InstrumentBadge(
            label: '↑${status.ahead} ↓${status.behind}',
            foreground: tokens.fgSecondary,
            background: tokens.bgSurfaceHover,
          ),
          InstrumentBadge(
            label: context.l10n.changesDirty(status.dirtyCount),
            foreground: status.dirtyCount > 0
                ? tokens.signalNeedsYou
                : tokens.signalPositive,
            background: (status.dirtyCount > 0
                    ? tokens.signalNeedsYou
                    : tokens.signalPositive)
                .withValues(alpha: 0.12),
          ),
          Text(
            context.l10n.changesSummary(
              status.stagedCount,
              status.unstagedCount,
              status.untrackedCount,
            ),
            style: AnywhereTypography.microMeta(tokens),
          ),
        ],
      ),
    );
  }

  Widget _buildChangedFilesList(AnywhereTokens tokens, double gutter) {
    if (_loadingStatus && _status == null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              InstrumentSpinner(
                size: 16,
                color: tokens.fgSecondary,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  context.l10n.changesLoading,
                  style: AnywhereTypography.cardSecondary(tokens),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final status = _status;
    if (status == null || status.files.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(gutter),
          child: Text(
            context.l10n.changesClean,
            style: AnywhereTypography.cardSecondary(tokens),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 16),
      itemCount: status.files.length + (status.limited ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (BuildContext context, int index) {
        if (status.limited && index == 0) {
          return InstrumentCallout(
            icon: LucideIcons300.triangleAlert,
            title: context.l10n.changesTruncated,
            body: context.l10n.changesTruncatedBody,
            accentColor: tokens.signalNeedsYou,
          );
        }
        final file = status.files[status.limited ? index - 1 : index];
        final badgeColor = _statusBadgeColor(file.status, tokens);
        final stateTags = <String>[
          if (file.staged) context.l10n.changesStaged,
          if (file.unstaged) context.l10n.changesUnstaged,
          if (file.untracked) context.l10n.changesUntracked,
        ].join(' · ');

        return HerdrGroupCard(
          key: ValueKey<String>('changed-file-${file.path}'),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: () => _openDiff(file),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 54),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: badgeColor.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        file.status.isEmpty ? '?' : file.status[0],
                        style: AnywhereTypography.terminalMono(
                          color: badgeColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            file.path,
                            style: AnywhereTypography.terminalMono(
                              color: tokens.fgPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (stateTags.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 2),
                            Text(
                              stateTags,
                              style: AnywhereTypography.microMeta(tokens),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (file.binary)
                      InstrumentBadge(
                        label: context.l10n.changesBinaryTag,
                        foreground: tokens.fgMuted,
                        background: tokens.bgSurfaceRaised,
                      )
                    else
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            '+${file.additions}',
                            style: AnywhereTypography.terminalMono(
                              color: tokens.signalPositive,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '-${file.deletions}',
                            style: AnywhereTypography.terminalMono(
                              color: tokens.signalDanger,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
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
      },
    );
  }

  Widget _buildDiffView(AnywhereTokens tokens, double gutter) {
    if (_loadingDiff) {
      return Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            InstrumentSpinner(
              size: 16,
              color: tokens.fgSecondary,
            ),
            const SizedBox(width: 10),
            Text(
              context.l10n.changesLoadingDiff,
              style: AnywhereTypography.cardSecondary(tokens),
            ),
          ],
        ),
      );
    }

    final diff = _diff;
    if (diff == null) return const SizedBox.shrink();

    final isLight = Theme.of(context).brightness == Brightness.light;
    final numberedRows = _annotateDiffLineNumbers(diff.lines);
    final additions = _selectedFile?.additions ??
        diff.lines.where((l) => l.kind == '+').length;
    final deletions = _selectedFile?.deletions ??
        diff.lines.where((l) => l.kind == '-').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 8),
          child: Row(
            children: <Widget>[
              ExcludeSemantics(
                child: Icon(
                  LucideIcons300.fileDiff,
                  size: 14,
                  color: tokens.fgSecondary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  diff.path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AnywhereTypography.terminalMono(
                    color: tokens.fgPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (!diff.isBinary) ...<Widget>[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.signalPositive.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '+$additions',
                    style: AnywhereTypography.terminalMono(
                      color: tokens.signalPositive,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.signalDanger.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '-$deletions',
                    style: AnywhereTypography.terminalMono(
                      color: tokens.signalDanger,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (diff.truncated)
          Padding(
            padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 8),
            child: InstrumentCallout(
              icon: LucideIcons300.triangleAlert,
              title: context.l10n.changesDiffTruncated,
              body: context.l10n.changesDiffTruncatedBody,
              accentColor: tokens.signalNeedsYou,
            ),
          ),
        Expanded(
          child: diff.isBinary
              ? Padding(
                  padding: EdgeInsets.all(gutter),
                  child: InstrumentCallout(
                    icon: LucideIcons300.fileQuestion,
                    title: context.l10n.changesBinary,
                    body: context.l10n.changesBinaryBody,
                    accentColor: tokens.fgSecondary,
                  ),
                )
              : Container(
                  margin: EdgeInsets.fromLTRB(gutter, 0, gutter, 10),
                  decoration: BoxDecoration(
                    color: tokens.bgTerminal,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isLight
                          ? tokens.borderHairline
                          : tokens.borderTopHighlight,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListView.builder(
                    padding: EdgeInsets.only(
                      top: numberedRows.isNotEmpty &&
                              numberedRows.first.line.kind == '@'
                          ? 0
                          : 6,
                      bottom: 8,
                    ),
                    itemCount: numberedRows.length,
                    itemBuilder: (BuildContext context, int index) {
                      final row = numberedRows[index];
                      final kind = row.line.kind;
                      final isAdd = kind == '+';
                      final isDel = kind == '-';
                      final isHunk = kind == '@';

                      if (isHunk) {
                        return Container(
                          margin: EdgeInsets.only(top: index == 0 ? 0 : 4, bottom: 2),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.signalWorking.withValues(
                              alpha: isLight ? 0.09 : 0.14,
                            ),
                            border: Border(
                              top: index == 0
                                  ? BorderSide.none
                                  : BorderSide(
                                      color: tokens.signalWorking
                                          .withValues(alpha: 0.22),
                                      width: 1,
                                    ),
                              bottom: BorderSide(
                                color: tokens.signalWorking.withValues(alpha: 0.22),
                                width: 1,
                              ),
                            ),
                          ),
                          child: Row(
                            children: <Widget>[
                              Container(
                                width: 2.5,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: tokens.signalWorking,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  row.line.text,
                                  style: AnywhereTypography.terminalMono(
                                    color: tokens.signalWorking,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      final bg = isAdd
                          ? tokens.signalPositive.withValues(
                              alpha: isLight ? 0.10 : 0.12,
                            )
                          : isDel
                          ? tokens.signalDanger.withValues(
                              alpha: isLight ? 0.10 : 0.12,
                            )
                          : null;
                      final fg = isAdd
                          ? tokens.signalPositive
                          : isDel
                          ? tokens.signalDanger
                          : tokens.fgPrimary;
                      final stripColor = isAdd
                          ? tokens.signalPositive
                          : isDel
                          ? tokens.signalDanger
                          : Colors.transparent;
                      final gutterBg = isAdd
                          ? tokens.signalPositive.withValues(
                              alpha: isLight ? 0.06 : 0.08,
                            )
                          : isDel
                          ? tokens.signalDanger.withValues(
                              alpha: isLight ? 0.06 : 0.08,
                            )
                          : tokens.bgSurface.withValues(
                              alpha: isLight ? 0.55 : 0.42,
                            );

                      return Container(
                        color: bg,
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Container(width: 2.5, color: stripColor),
                              Container(
                                color: gutterBg,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    SizedBox(
                                      width: 30,
                                      child: Text(
                                        row.oldLine?.toString() ?? '',
                                        textAlign: TextAlign.right,
                                        style: AnywhereTypography.terminalMono(
                                          color: tokens.fgMuted,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    SizedBox(
                                      width: 30,
                                      child: Text(
                                        row.newLine?.toString() ?? '',
                                        textAlign: TextAlign.right,
                                        style: AnywhereTypography.terminalMono(
                                          color: tokens.fgMuted,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                key: ValueKey<String>(
                                  'diff-gutter-divider-$index',
                                ),
                                width: 1,
                                color: tokens.borderHairline,
                              ),
                              const SizedBox(width: 8),
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: SizedBox(
                                  width: 14,
                                  child: Text(
                                    kind,
                                    style: AnywhereTypography.terminalMono(
                                      color: fg,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    0,
                                    2,
                                    10,
                                    2,
                                  ),
                                  child: Text(
                                    row.line.text,
                                    style: AnywhereTypography.terminalMono(
                                      color: fg,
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

  Widget _buildCommitBar(AnywhereTokens tokens, double gutter) {
    final canCommit =
        !_committing && _commitController.text.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 10),
      child: Row(
        children: <Widget>[
          Expanded(
            child: TextField(
              key: const ValueKey<String>('git-commit-message'),
              controller: _commitController,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _commitAll(),
              style: AnywhereTypography.cardPrimary(tokens)
                  .copyWith(fontSize: 13.5, fontWeight: FontWeight.w500),
              decoration: instrumentInputDecoration(
                tokens,
                hintText: context.l10n.changesCommitHint,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: FilledButton.icon(
                key: const ValueKey<String>('git-commit-submit'),
                style: instrumentPrimaryButtonStyle(context),
                onPressed: canCommit ? _commitAll : null,
                icon: const Icon(LucideIcons300.gitCommitHorizontal, size: 16),
                label: Text(
                  _committing
                      ? context.l10n.changesCommitting
                      : context.l10n.changesCommit,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _statusBadgeColor(String status, AnywhereTokens tokens) {
    final code = status.isEmpty ? '?' : status[0].toUpperCase();
    return switch (code) {
      'A' => tokens.signalPositive,
      'D' => tokens.signalDanger,
      'M' || 'R' => tokens.signalNeedsYou,
      _ => tokens.fgMuted,
    };
  }
}

class _NumberedDiffLine {
  const _NumberedDiffLine({
    required this.line,
    this.oldLine,
    this.newLine,
  });

  final FfiDiffLine line;
  final int? oldLine;
  final int? newLine;
}

final RegExp _hunkHeaderRe = RegExp(r'^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@');

List<_NumberedDiffLine> _annotateDiffLineNumbers(List<FfiDiffLine> lines) {
  int? oldCursor;
  int? newCursor;
  final out = <_NumberedDiffLine>[];
  for (final line in lines) {
    if (line.kind == '@') {
      final m = _hunkHeaderRe.firstMatch(line.text);
      if (m != null) {
        oldCursor = int.tryParse(m.group(1)!);
        newCursor = int.tryParse(m.group(2)!);
      }
      out.add(_NumberedDiffLine(line: line));
    } else if (line.kind == '-') {
      final oldNo = oldCursor ?? line.lineNumber;
      if (oldCursor != null) oldCursor = oldCursor + 1;
      out.add(_NumberedDiffLine(line: line, oldLine: oldNo));
    } else if (line.kind == '+') {
      final newNo = newCursor ?? line.lineNumber;
      if (newCursor != null) newCursor = newCursor + 1;
      out.add(_NumberedDiffLine(line: line, newLine: newNo));
    } else {
      final oldNo = oldCursor ?? line.lineNumber;
      final newNo = newCursor ?? line.lineNumber;
      if (oldCursor != null) oldCursor = oldCursor + 1;
      if (newCursor != null) newCursor = newCursor + 1;
      out.add(_NumberedDiffLine(line: line, oldLine: oldNo, newLine: newNo));
    }
  }
  return out;
}
