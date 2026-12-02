import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import '../../theme/instrument_spinner.dart';
import '../settings/instrument_chrome.dart';

/// Optional initial sub-flow when launching `WorktreeManagerSheet` from another menu.
enum WorktreeInitialAction { none, create, open }

/// Git Worktree Manager supporting New, Open, and guarded Remove flows.
class WorktreeManagerSheet extends StatefulWidget {
  const WorktreeManagerSheet({
    super.key,
    required this.controller,
    required this.machineId,
    required this.repoPath,
    this.spaceId,
    this.initialAction = WorktreeInitialAction.none,
    this.onOpenTerminalView,
  });

  final AnywhereController controller;
  final String machineId;
  final String repoPath;
  final String? spaceId;
  final WorktreeInitialAction initialAction;
  final VoidCallback? onOpenTerminalView;

  @override
  State<WorktreeManagerSheet> createState() => _WorktreeManagerSheetState();
}

class _WorktreeManagerSheetState extends State<WorktreeManagerSheet> {
  List<FfiWorktreeInfo> _worktrees = const <FfiWorktreeInfo>[];
  bool _loading = true;
  String? _error;
  String? _feedback;
  bool _initialActionHandled = false;

  @override
  void initState() {
    super.initState();
    _loadWorktrees();
  }

  Future<void> _loadWorktrees() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.controller.client.listWorktrees(
        machineId: widget.machineId,
        folder: widget.repoPath,
      );
      if (!mounted) return;
      setState(() {
        _worktrees = list;
        _loading = false;
      });
      if (!_initialActionHandled) {
        _initialActionHandled = true;
        if (widget.initialAction == WorktreeInitialAction.create) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _showCreateWorktreeDialog();
          });
        } else if (widget.initialAction == WorktreeInitialAction.open) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _showOpenCustomWorktreeDialog();
          });
        }
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _loading = false;
      });
    }
  }

  String _repoBasename() {
    final parts = widget.repoPath.split('/').where((s) => s.isNotEmpty);
    return parts.isEmpty ? 'repo' : parts.last;
  }

  Future<void> _openExistingWorktree(String path) async {
    setState(() {
      _error = null;
      _feedback = null;
    });
    try {
      await widget.controller.client.openWorktree(
        machineId: widget.machineId,
        worktreePath: path,
        mainRepoPath: widget.repoPath,
      );
      if (!mounted) return;
      setState(() => _feedback = 'Attached worktree as nested Space.');
      widget.onOpenTerminalView?.call();
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = '$err');
    }
  }

  Future<void> _showCreateWorktreeDialog() async {
    final defaultRoot =
        widget.controller.snapshot?.preferences.defaultWorktreeDir ??
            '~/.herdr/worktrees';
    final created = await showDialog<FfiWorktreeInfo>(
      context: context,
      builder: (BuildContext dialogContext) => _CreateWorktreeDialog(
        controller: widget.controller,
        machineId: widget.machineId,
        repoPath: widget.repoPath,
        repoName: _repoBasename(),
        defaultWorktreeDir: defaultRoot,
        parentSpaceId: widget.spaceId,
      ),
    );
    if (created != null && mounted) {
      setState(() {
        _feedback =
            'Created worktree ${created.branch ?? created.path} and nested Space.';
      });
      await _loadWorktrees();
      widget.onOpenTerminalView?.call();
    }
  }

  Future<void> _showOpenCustomWorktreeDialog() async {
    final chosen = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => const _OpenWorktreePathDialog(),
    );
    if (chosen != null && mounted) {
      await _openExistingWorktree(chosen);
    }
  }

  Future<void> _startRemoveFlow(FfiWorktreeInfo worktree) async {
    setState(() {
      _error = null;
      _feedback = null;
    });
    try {
      final check = await widget.controller.client.inspectWorktreeRemoval(
        machineId: widget.machineId,
        worktreePath: worktree.path,
      );
      if (!mounted) return;
      final removed = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => _RemoveWorktreeDialog(
          controller: widget.controller,
          machineId: widget.machineId,
          worktree: worktree,
          check: check,
        ),
      );
      if (removed == true && mounted) {
        setState(() => _feedback = 'Removed worktree ${worktree.branch ?? worktree.path}.');
        await _loadWorktrees();
      }
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = '$err');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final gutter = instrumentGutter(context);

    return InstrumentSheetFrame(
      title: 'Git Worktrees',
      subtitle: '${widget.machineId} · ${widget.repoPath}',
      leadingIcon: LucideIcons300.gitBranch,
      actions: <Widget>[
        InstrumentIconButton(
          icon: LucideIcons300.refreshCw,
          tooltip: 'Refresh worktrees',
          onPressed: _loadWorktrees,
        ),
      ],
      child: ListView(
        padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 28),
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton.icon(
                key: const ValueKey<String>('wt-new-btn'),
                style: instrumentPrimaryButtonStyle(context),
                onPressed: _showCreateWorktreeDialog,
                icon: const Icon(LucideIcons300.plus, size: 16),
                label: const Text('New Worktree'),
              ),
              OutlinedButton.icon(
                key: const ValueKey<String>('wt-open-custom-btn'),
                style: instrumentSecondaryButtonStyle(context),
                onPressed: _showOpenCustomWorktreeDialog,
                icon: const Icon(LucideIcons300.folderGit2, size: 16),
                label: const Text('Open by Path'),
              ),
            ],
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 12),
            InstrumentCallout(
              icon: LucideIcons300.triangleAlert,
              title: 'Worktree operation failed',
              body: _error,
              accentColor: tokens.signalDanger,
            ),
          ],
          if (_feedback != null) ...<Widget>[
            const SizedBox(height: 12),
            InstrumentCallout(
              icon: LucideIcons300.check,
              title: _feedback!,
              accentColor: tokens.signalPositive,
            ),
          ],
          InstrumentSectionKicker(
            'Worktrees',
            trailing: Text(
              '${_worktrees.length}',
              style: AnywhereTypography.microMeta(tokens),
            ),
          ),
          if (_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Row(
                children: <Widget>[
                  InstrumentSpinner(
                    size: 16,
                    color: tokens.signalDone,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Loading worktrees...',
                    style: AnywhereTypography.cardSecondary(tokens),
                  ),
                ],
              ),
            )
          else if (_worktrees.isEmpty)
            InstrumentCard(
              padding: const EdgeInsets.all(14),
              child: Text(
                'No git worktrees found for this folder.',
                style: AnywhereTypography.cardSecondary(tokens),
              ),
            )
          else
            ..._worktrees.map((wt) {
              final isLocked = wt.locked != null && wt.locked!.isNotEmpty;
              final accent = isLocked
                  ? tokens.signalNeedsYou
                  : (wt.isMain ? tokens.signalDone : tokens.signalPositive);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InstrumentCard(
                  padding: const EdgeInsets.all(14),
                  borderColor: isLocked
                      ? tokens.signalNeedsYou.withValues(alpha: 0.36)
                      : tokens.borderHairline,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          InstrumentAccentPill(
                            color: accent,
                            width: 3,
                            height: 22,
                          ),
                          const SizedBox(width: 10),
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: tokens.bgSurfaceRaised,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(color: tokens.borderHairline),
                            ),
                            child: ExcludeSemantics(
                              child: Icon(
                                LucideIcons300.gitBranch,
                                size: 15,
                                color: accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              wt.branch ?? 'detached HEAD',
                              style: AnywhereTypography.cardPrimary(tokens),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          InstrumentBadge(
                            label: wt.isMain ? 'Main' : 'Linked',
                            foreground: wt.isMain
                                ? tokens.signalDone
                                : tokens.signalPositive,
                            background: (wt.isMain
                                    ? tokens.signalDone
                                    : tokens.signalPositive)
                                .withValues(alpha: 0.12),
                          ),
                          if (isLocked) ...<Widget>[
                            const SizedBox(width: 6),
                            InstrumentBadge(
                              icon: LucideIcons300.lock,
                              label: 'Locked',
                              foreground: tokens.signalNeedsYou,
                              background: tokens.signalNeedsYouBg,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.bgSurfaceRaised.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: tokens.borderHairline),
                        ),
                        child: Text(
                          wt.path,
                          style: AnywhereTypography.terminalMono(
                            color: tokens.fgSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                      if (isLocked) ...<Widget>[
                        const SizedBox(height: 8),
                        InstrumentCallout(
                          icon: LucideIcons300.lock,
                          title: 'Locked worktree',
                          body: 'Lock reason: ${wt.locked}',
                          accentColor: tokens.signalNeedsYou,
                        ),
                      ],
                      if (!wt.isMain) ...<Widget>[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            OutlinedButton.icon(
                              key: ValueKey<String>('wt-open-${wt.path}'),
                              style: instrumentSecondaryButtonStyle(context),
                              onPressed: () => _openExistingWorktree(wt.path),
                              icon: const Icon(
                                LucideIcons300.folderOpen,
                                size: 15,
                              ),
                              label: const Text('Open as Space'),
                            ),
                            OutlinedButton.icon(
                              key: ValueKey<String>('wt-remove-${wt.path}'),
                              style: instrumentSecondaryButtonStyle(
                                context,
                                foreground: tokens.signalDanger,
                                borderColor: tokens.signalDanger
                                    .withValues(alpha: 0.42),
                              ),
                              onPressed: () => _startRemoveFlow(wt),
                              icon: const Icon(LucideIcons300.trash2, size: 15),
                              label: const Text('Remove'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

/// Converts a git branch name into a clean directory slug.
String slugifyWorktreeBranch(String branch) {
  final lower = branch.trim().toLowerCase();
  final slug = lower
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.isEmpty ? 'worktree' : slug;
}

class _OpenWorktreePathDialog extends StatefulWidget {
  const _OpenWorktreePathDialog();

  @override
  State<_OpenWorktreePathDialog> createState() =>
      _OpenWorktreePathDialogState();
}

class _OpenWorktreePathDialogState extends State<_OpenWorktreePathDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _pathCtrl = TextEditingController();

  @override
  void dispose() {
    _pathCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return AlertDialog(
      backgroundColor: tokens.bgSurface,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(tokens),
      title: Text(
        'Open Existing Worktree',
        style: AnywhereTypography.cardPrimary(tokens),
      ),
      content: Form(
        key: _formKey,
        child: TextFormField(
          key: const ValueKey<String>('wt-open-path-field'),
          controller: _pathCtrl,
          style: AnywhereTypography.terminalMono(
            color: tokens.fgPrimary,
            fontSize: 12.5,
          ),
          decoration: instrumentInputDecoration(
            tokens,
            labelText: 'Worktree Path',
            hintText: '/path/to/worktree',
          ),
          validator: (String? v) =>
              (v == null || v.trim().isEmpty) ? 'Enter a worktree path' : null,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('wt-open-submit'),
          style: instrumentPrimaryButtonStyle(context),
          onPressed: () {
            if (_formKey.currentState?.validate() != true) return;
            Navigator.of(context).pop(_pathCtrl.text.trim());
          },
          child: const Text('Open'),
        ),
      ],
    );
  }
}

class _CreateWorktreeDialog extends StatefulWidget {
  const _CreateWorktreeDialog({
    required this.controller,
    required this.machineId,
    required this.repoPath,
    required this.repoName,
    required this.defaultWorktreeDir,
    required this.parentSpaceId,
  });

  final AnywhereController controller;
  final String machineId;
  final String repoPath;
  final String repoName;
  final String defaultWorktreeDir;
  final String? parentSpaceId;

  @override
  State<_CreateWorktreeDialog> createState() => _CreateWorktreeDialogState();
}

class _CreateWorktreeDialogState extends State<_CreateWorktreeDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _branchCtrl = TextEditingController();
  final TextEditingController _baseRefCtrl = TextEditingController();
  late final TextEditingController _targetDirCtrl;
  bool _userEditedTargetDir = false;
  bool _creating = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _targetDirCtrl = TextEditingController(text: _computeTargetDir(''));
  }

  @override
  void dispose() {
    _branchCtrl.dispose();
    _baseRefCtrl.dispose();
    _targetDirCtrl.dispose();
    super.dispose();
  }

  String _computeTargetDir(String branch) {
    final base = widget.defaultWorktreeDir.endsWith('/')
        ? widget.defaultWorktreeDir.substring(
            0,
            widget.defaultWorktreeDir.length - 1,
          )
        : widget.defaultWorktreeDir;
    final slug = slugifyWorktreeBranch(branch);
    return '$base/${widget.repoName}/$slug';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return AlertDialog(
      backgroundColor: tokens.bgSurface,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(tokens),
      title: Text(
        'New Worktree',
        style: AnywhereTypography.cardPrimary(tokens),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_error != null) ...<Widget>[
                InstrumentCallout(
                  icon: LucideIcons300.triangleAlert,
                  title: 'Create failed',
                  body: _error,
                  accentColor: tokens.signalDanger,
                ),
                const SizedBox(height: 10),
              ],
              TextFormField(
                key: const ValueKey<String>('wt-branch-field'),
                controller: _branchCtrl,
                onChanged: (String value) {
                  if (!_userEditedTargetDir) {
                    _targetDirCtrl.text = _computeTargetDir(value);
                  }
                },
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Branch Name',
                  hintText: 'e.g. feat/retry-jitter',
                ),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'Branch name required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('wt-base-ref-field'),
                controller: _baseRefCtrl,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Base Ref (optional)',
                  hintText: 'e.g. main or origin/main',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('wt-target-dir-field'),
                controller: _targetDirCtrl,
                onChanged: (_) => _userEditedTargetDir = true,
                style: AnywhereTypography.terminalMono(
                  color: tokens.fgPrimary,
                  fontSize: 12,
                ),
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Target Directory Path',
                  helperText: 'Auto-slugified from branch name',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _creating ? null : () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('wt-create-submit'),
          style: instrumentPrimaryButtonStyle(context),
          onPressed: _creating
              ? null
              : () async {
                  if (_formKey.currentState?.validate() != true) return;
                  setState(() {
                    _creating = true;
                    _error = null;
                  });
                  try {
                    final branch = _branchCtrl.text.trim();
                    final baseRef = _baseRefCtrl.text.trim();
                    final dirOverride = _userEditedTargetDir
                        ? _targetDirCtrl.text.trim()
                        : widget.defaultWorktreeDir;
                    final created =
                        await widget.controller.client.createWorktree(
                      machineId: widget.machineId,
                      repoFolder: widget.repoPath,
                      branch: branch,
                      baseRef: baseRef.isEmpty ? null : baseRef,
                      worktreeRootOverride:
                          dirOverride.isEmpty ? null : dirOverride,
                    );
                    await widget.controller.client.spaceCreate(
                      machineId: widget.machineId,
                      name: slugifyWorktreeBranch(branch),
                      folder: created.path,
                      argv: const <String>[],
                      color: const FfiSpaceColor(
                        preset: FfiSpaceColorPreset.teal,
                      ),
                      worktreeParentId: widget.parentSpaceId,
                    );
                    if (context.mounted) {
                      Navigator.of(context).pop(created);
                    }
                  } catch (err) {
                    if (!mounted) return;
                    setState(() {
                      _creating = false;
                      _error = '$err';
                    });
                  }
                },
          child: Text(_creating ? 'Creating...' : 'Create Worktree'),
        ),
      ],
    );
  }
}

class _RemoveWorktreeDialog extends StatefulWidget {
  const _RemoveWorktreeDialog({
    required this.controller,
    required this.machineId,
    required this.worktree,
    required this.check,
  });

  final AnywhereController controller;
  final String machineId;
  final FfiWorktreeInfo worktree;
  final FfiWorktreeRemovalCheck check;

  @override
  State<_RemoveWorktreeDialog> createState() => _RemoveWorktreeDialogState();
}

class _RemoveWorktreeDialogState extends State<_RemoveWorktreeDialog> {
  bool _forceConfirmed = false;
  bool _removing = false;
  String? _error;

  bool get _hasLocked =>
      widget.check.locked != null && widget.check.locked!.trim().isNotEmpty;

  bool get _hasForceableGuards =>
      widget.check.dirty || widget.check.unpushedSubmodules.isNotEmpty;

  bool get _hasGuards => _hasForceableGuards || _hasLocked;

  Future<void> _executeRemove({required bool force}) async {
    setState(() {
      _removing = true;
      _error = null;
    });
    try {
      await widget.controller.client.removeWorktree(
        machineId: widget.machineId,
        worktreePath: widget.worktree.path,
        force: force,
      );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _removing = false;
        _error = '$err';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final check = widget.check;

    return AlertDialog(
      backgroundColor: tokens.bgSurface,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(tokens),
      title: Row(
        children: <Widget>[
          ExcludeSemantics(
            child: Icon(
              _hasGuards ? LucideIcons300.shieldAlert : LucideIcons300.trash2,
              size: 18,
              color: _hasGuards ? tokens.signalDanger : tokens.fgSecondary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Remove Worktree',
              style: AnywhereTypography.cardPrimary(tokens),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              widget.worktree.path,
              style: AnywhereTypography.terminalMono(
                color: tokens.fgSecondary,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 12),
            if (_error != null) ...<Widget>[
              InstrumentCallout(
                icon: LucideIcons300.triangleAlert,
                title: 'Removal failed',
                body: _error,
                accentColor: tokens.signalDanger,
              ),
              const SizedBox(height: 10),
            ],
            if (!check.isLinked) ...<Widget>[
              InstrumentCallout(
                icon: LucideIcons300.ban,
                title: 'Main worktree cannot be removed',
                body: 'Only linked worktrees can be deleted.',
                accentColor: tokens.signalDanger,
              ),
              const SizedBox(height: 8),
            ],
            if (check.dirty) ...<Widget>[
              InstrumentCallout(
                icon: LucideIcons300.triangleAlert,
                title: 'Dirty working tree',
                body:
                    'Uncommitted changes or untracked files exist and will be permanently lost.',
                accentColor: tokens.signalDanger,
              ),
              const SizedBox(height: 8),
            ],
            if (check.unpushedSubmodules.isNotEmpty) ...<Widget>[
              InstrumentCallout(
                icon: LucideIcons300.shieldAlert,
                title: 'Unpushed nested submodules',
                body:
                    'Submodules have unpushed commits: ${check.unpushedSubmodules.join(', ')}',
                accentColor: tokens.signalDanger,
              ),
              const SizedBox(height: 8),
            ],
            if (_hasLocked) ...<Widget>[
              InstrumentCallout(
                icon: LucideIcons300.lock,
                title: 'Worktree is locked — unlock first',
                body:
                    'Lock reason: ${check.locked}. Run `git worktree unlock` before removing; Force Remove is disabled while locked.',
                accentColor: tokens.signalNeedsYou,
              ),
              const SizedBox(height: 8),
            ],
            if (_hasForceableGuards && !_hasLocked) ...<Widget>[
              const SizedBox(height: 4),
              InstrumentCard(
                color: tokens.bgSurfaceRaised,
                borderColor: tokens.signalDanger.withValues(alpha: 0.4),
                child: CheckboxListTile(
                  key: const ValueKey<String>('wt-force-confirm-toggle'),
                  value: _forceConfirmed,
                  onChanged: _removing
                      ? null
                      : (bool? v) =>
                          setState(() => _forceConfirmed = v ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    'Confirm Force Remove',
                    style: AnywhereTypography.cardPrimary(
                      tokens,
                    ).copyWith(fontSize: 13.5),
                  ),
                  subtitle: Text(
                    'Override safety guards and permanently discard local worktree state.',
                    style: AnywhereTypography.microMeta(tokens),
                  ),
                ),
              ),
            ] else if (!_hasGuards)
              InstrumentCallout(
                icon: LucideIcons300.shieldCheck,
                title: 'Worktree is clean',
                body: 'No dirty files, unpushed submodules, or locks detected.',
                accentColor: tokens.signalPositive,
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _removing ? null : () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('wt-confirm-remove-normal'),
          style: instrumentPrimaryButtonStyle(context),
          onPressed: (!_removing && check.isLinked && !_hasGuards)
              ? () => _executeRemove(force: false)
              : null,
          child: const Text('Remove'),
        ),
        if (_hasForceableGuards && !_hasLocked)
          FilledButton(
            key: const ValueKey<String>('wt-confirm-remove-force'),
            style: instrumentDangerButtonStyle(context),
            onPressed: (!_removing && check.isLinked && _forceConfirmed)
                ? () => _executeRemove(force: true)
                : null,
            child: const Text('Force Remove'),
          ),
      ],
    );
  }
}
