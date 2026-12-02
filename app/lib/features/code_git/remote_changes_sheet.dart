import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import '../settings/instrument_chrome.dart';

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

  int _opCounter = 0;
  String? _activeOpId;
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
    _commitController.dispose();
    super.dispose();
  }

  String _nextOpId(String prefix) => '$prefix-${++_opCounter}';

  Future<void> _cancelActiveOp() async {
    final opId = _activeOpId;
    if (opId == null) return;
    await widget.controller.client.cancelRemoteOp(opId: opId);
    if (!mounted) return;
    setState(() {
      _activeOpId = null;
      _loadingStatus = false;
      _loadingDiff = false;
    });
  }

  Future<void> _loadStatus() async {
    final opId = _nextOpId('git-status');
    setState(() {
      _activeOpId = opId;
      _loadingStatus = true;
      _error = null;
    });
    try {
      final status = await widget.controller.client.getRepoStatus(
        opId: opId,
        machineId: widget.machineId,
        cwd: widget.repoPath,
      );
      if (!mounted) return;
      setState(() {
        _status = status;
        _loadingStatus = false;
        if (_activeOpId == opId) _activeOpId = null;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _loadingStatus = false;
        if (_activeOpId == opId) _activeOpId = null;
      });
    }
  }

  Future<void> _openDiff(FfiChangedFile file) async {
    final status = _status;
    if (status == null) return;
    final opId = _nextOpId('git-diff');
    setState(() {
      _activeOpId = opId;
      _selectedFile = file;
      _loadingDiff = true;
      _error = null;
    });
    try {
      final diff = await widget.controller.client.getFileDiff(
        opId: opId,
        machineId: widget.machineId,
        root: status.root,
        path: file.path,
        isUntracked: file.untracked,
        hasHead: status.hasHead,
      );
      if (!mounted) return;
      setState(() {
        _diff = diff;
        _loadingDiff = false;
        if (_activeOpId == opId) _activeOpId = null;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _loadingDiff = false;
        if (_activeOpId == opId) _activeOpId = null;
      });
    }
  }

  Future<void> _commitAll() async {
    final status = _status;
    final message = _commitController.text.trim();
    if (status == null || message.isEmpty || _committing) return;
    final opId = _nextOpId('git-commit');
    setState(() {
      _activeOpId = opId;
      _committing = true;
      _error = null;
    });
    try {
      final result = await widget.controller.client.gitCommitAll(
        opId: opId,
        machineId: widget.machineId,
        root: status.root,
        message: message,
      );
      if (!mounted) return;
      _commitController.clear();
      setState(() {
        _lastCommit = result;
        _committing = false;
        _selectedFile = null;
        _diff = null;
        if (_activeOpId == opId) _activeOpId = null;
      });
      await _loadStatus();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _committing = false;
        if (_activeOpId == opId) _activeOpId = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final gutter = instrumentGutter(context);
    final status = _status;

    return InstrumentSheetFrame(
      title: _selectedFile != null ? 'Unified Diff' : 'Remote Changes',
      subtitle: '${widget.machineId} · ${status?.root ?? widget.repoPath}',
      leadingIcon: _selectedFile != null
          ? LucideIcons.fileDiff
          : LucideIcons.gitCommitHorizontal,
      actions: <Widget>[
        if (_selectedFile != null)
          InstrumentIconButton(
            key: const ValueKey<String>('diff-back-btn'),
            icon: LucideIcons.chevronLeft,
            tooltip: 'Back to changed files',
            onPressed: () => setState(() {
              _selectedFile = null;
              _diff = null;
            }),
          ),
        if (_activeOpId != null)
          TextButton.icon(
            onPressed: _cancelActiveOp,
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: tokens.signalNeedsYou,
            ),
            icon: const Icon(LucideIcons.ban, size: 15),
            label: const Text('Cancel'),
          )
        else
          InstrumentIconButton(
            icon: LucideIcons.refreshCw,
            tooltip: 'Refresh repository status',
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
                icon: LucideIcons.triangleAlert,
                title: 'Git operation failed',
                body: _error,
                accentColor: tokens.signalDanger,
              ),
            ),
          if (_lastCommit != null)
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 0),
              child: InstrumentCallout(
                icon: LucideIcons.gitCommitHorizontal,
                title: 'Committed ${_lastCommit!.hash}',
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
        color: tokens.bgSurfaceRaised.withValues(alpha: 0.5),
        border: Border(bottom: BorderSide(color: tokens.borderHairline)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          InstrumentBadge(
            icon: LucideIcons.gitBranch,
            label: status.branch ?? 'HEAD (detached)',
            foreground: tokens.fgPrimary,
            background: tokens.bgSurface,
            borderColor: tokens.borderHairline,
          ),
          InstrumentBadge(
            label: '↑${status.ahead} ↓${status.behind}',
            foreground: tokens.signalDone,
            background: tokens.signalDone.withValues(alpha: 0.12),
          ),
          InstrumentBadge(
            label: '${status.dirtyCount} dirty',
            foreground: status.dirtyCount > 0
                ? tokens.signalNeedsYou
                : tokens.signalPositive,
            background: (status.dirtyCount > 0
                    ? tokens.signalNeedsYou
                    : tokens.signalPositive)
                .withValues(alpha: 0.12),
          ),
          Text(
            '${status.stagedCount} staged · ${status.unstagedCount} unstaged · ${status.untrackedCount} untracked',
            style: AnywhereTypography.microMeta(tokens),
          ),
        ],
      ),
    );
  }

  Widget _buildChangedFilesList(AnywhereTokens tokens, double gutter) {
    if (_loadingStatus && _status == null) {
      return Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: tokens.signalDone,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Inspecting repository changes...',
              style: AnywhereTypography.cardSecondary(tokens),
            ),
          ],
        ),
      );
    }

    final status = _status;
    if (status == null || status.files.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(gutter),
          child: Text(
            'Working tree is clean.',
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
            icon: LucideIcons.triangleAlert,
            title: 'Changed files list truncated',
            body: 'Repository has more modified files than the display cap.',
            accentColor: tokens.signalNeedsYou,
          );
        }
        final file = status.files[status.limited ? index - 1 : index];
        final badgeColor = _statusBadgeColor(file.status, tokens);
        final stateTags = <String>[
          if (file.staged) 'staged',
          if (file.unstaged) 'unstaged',
          if (file.untracked) 'untracked',
        ].join(' · ');

        return Material(
          key: ValueKey<String>('changed-file-${file.path}'),
          color: tokens.bgSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: tokens.borderHairline),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openDiff(file),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(7),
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
                        label: 'binary',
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
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: tokens.signalDone,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Loading unified diff...',
              style: AnywhereTypography.cardSecondary(tokens),
            ),
          ],
        ),
      );
    }

    final diff = _diff;
    if (diff == null) return const SizedBox.shrink();

    final numberedRows = _annotateDiffLineNumbers(diff.lines);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 6),
          child: Text(
            diff.path,
            style: AnywhereTypography.terminalMono(
              color: tokens.fgPrimary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (diff.truncated)
          Padding(
            padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 8),
            child: InstrumentCallout(
              icon: LucideIcons.triangleAlert,
              title: 'Diff truncated at 1500 lines',
              body: 'Large diff output is capped at 1500 lines for mobile rendering.',
              accentColor: tokens.signalNeedsYou,
            ),
          ),
        Expanded(
          child: diff.isBinary
              ? Padding(
                  padding: EdgeInsets.all(gutter),
                  child: InstrumentCallout(
                    icon: LucideIcons.fileQuestion,
                    title: 'Binary file changed',
                    body: 'Text diff is unavailable for binary assets.',
                    accentColor: tokens.fgSecondary,
                  ),
                )
              : Container(
                  margin: EdgeInsets.fromLTRB(gutter, 0, gutter, 10),
                  decoration: BoxDecoration(
                    color: tokens.bgTerminal,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: numberedRows.length,
                    itemBuilder: (BuildContext context, int index) {
                      final row = numberedRows[index];
                      final kind = row.line.kind;
                      final isAdd = kind == '+';
                      final isDel = kind == '-';
                      final isHunk = kind == '@';

                      final bg = isHunk
                          ? tokens.bgSurfaceRaised
                          : isAdd
                          ? tokens.signalPositive.withValues(alpha: 0.12)
                          : isDel
                          ? tokens.signalDanger.withValues(alpha: 0.12)
                          : null;
                      final fg = isHunk
                          ? tokens.signalDone
                          : isAdd
                          ? tokens.signalPositive
                          : isDel
                          ? tokens.signalDanger
                          : tokens.fgPrimary;

                      return Container(
                        color: bg,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            SizedBox(
                              width: 34,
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
                              width: 34,
                              child: Text(
                                row.newLine?.toString() ?? '',
                                textAlign: TextAlign.right,
                                style: AnywhereTypography.terminalMono(
                                  color: tokens.fgMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 14,
                              child: Text(
                                isHunk ? '' : kind,
                                style: AnywhereTypography.terminalMono(
                                  color: fg,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                row.line.text,
                                style: AnywhereTypography.terminalMono(
                                  color: fg,
                                  fontSize: 12,
                                  fontWeight: isHunk
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                          ],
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
                hintText: 'Commit message...',
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            key: const ValueKey<String>('git-commit-submit'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 48),
              backgroundColor: tokens.signalDone,
              foregroundColor: tokens.bgCanvas,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: canCommit ? _commitAll : null,
            icon: const Icon(LucideIcons.gitCommitHorizontal, size: 16),
            label: Text(_committing ? 'Committing...' : 'Stage all & Commit'),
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
      _ => tokens.signalDone,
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
