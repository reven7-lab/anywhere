import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';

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
  late final RemoteOpScope _opScope = RemoteOpScope(widget.controller);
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

  @override
  void dispose() {
    _opScope.dispose();
    super.dispose();
  }

  Future<void> _loadWorktrees() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _opScope.run(
        'wt-list',
        (String opId) => widget.controller.client.listWorktrees(
          opId: opId,
          machineId: widget.machineId,
          folder: widget.repoPath,
        ),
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
      setState(() => _feedback = context.l10n.worktreeAttached);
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
        _feedback = context.l10n.worktreeCreated(
          created.branch ?? created.path,
        );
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
      final check = await _opScope.run(
        'wt-inspect',
        (String opId) => widget.controller.client.inspectWorktreeRemoval(
          opId: opId,
          machineId: widget.machineId,
          worktreePath: worktree.path,
        ),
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
        setState(
          () => _feedback = context.l10n.worktreeRemoved(
            worktree.branch ?? worktree.path,
          ),
        );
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

    return HerdrSheetFrame(
      title: context.l10n.worktreeTitle,
      subtitle: '${widget.machineId} · ${widget.repoPath}',
      leadingIcon: LucideIcons300.gitBranch,
      actions: <Widget>[
        InstrumentIconButton(
          icon: LucideIcons300.refreshCw,
          tooltip: context.l10n.worktreeRefresh,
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
                label: Text(context.l10n.worktreeNew),
              ),
              OutlinedButton.icon(
                key: const ValueKey<String>('wt-open-custom-btn'),
                style: instrumentSecondaryButtonStyle(context),
                onPressed: _showOpenCustomWorktreeDialog,
                icon: const Icon(LucideIcons300.folderGit2, size: 16),
                label: Text(context.l10n.worktreeOpenByPath),
              ),
            ],
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 12),
            InstrumentCallout(
              icon: LucideIcons300.triangleAlert,
              title: context.l10n.worktreeOperationFailed,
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
          InstrumentSectionHeader(
            context.l10n.worktreeSection,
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
                    color: tokens.fgSecondary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    context.l10n.worktreeLoading,
                    style: AnywhereTypography.cardSecondary(tokens),
                  ),
                ],
              ),
            )
          else if (_worktrees.isEmpty)
            HerdrGroupCard(
              padding: const EdgeInsets.all(14),
              child: Text(
                context.l10n.worktreeEmpty,
                style: AnywhereTypography.cardSecondary(tokens),
              ),
            )
          else
            ..._worktrees.map((wt) {
              final isLocked = wt.locked != null && wt.locked!.isNotEmpty;
              final accent = isLocked
                  ? tokens.signalNeedsYou
                  : tokens.fgSecondary;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: HerdrGroupCard(
                  padding: const EdgeInsets.all(14),
                  borderColor: isLocked
                      ? tokens.signalNeedsYou.withValues(alpha: 0.36)
                      : tokens.borderHairline,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          SettingsBadgeIcon(
                            color: accent,
                            icon: LucideIcons300.gitBranch,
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
                            label: wt.isMain
                                ? context.l10n.worktreeMain
                                : context.l10n.worktreeLinked,
                            foreground: tokens.fgSecondary,
                            background: tokens.bgSurfaceHover,
                          ),
                          if (isLocked) ...<Widget>[
                            const SizedBox(width: 6),
                            InstrumentBadge(
                              icon: LucideIcons300.lock,
                              label: context.l10n.worktreeLocked,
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
                          color: tokens.bgSurfaceHover,
                          borderRadius: BorderRadius.circular(8),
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
                          title: context.l10n.worktreeLockedTitle,
                          body: context.l10n.worktreeLockReason(wt.locked ?? ''),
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
                              label: Text(context.l10n.worktreeOpenAsSpace),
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
                              label: Text(context.l10n.worktreeRemove),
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
      backgroundColor: tokens.bgSurfaceRaised,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(tokens),
      title: Text(
        context.l10n.worktreeOpenExisting,
        style: AnywhereTypography.title(tokens),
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
            labelText: context.l10n.worktreePath,
            hintText: '/path/to/worktree',
          ),
          validator: (String? v) =>
              (v == null || v.trim().isEmpty) ? context.l10n.worktreePathRequired : null,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: Text(context.l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey<String>('wt-open-submit'),
          style: instrumentPrimaryButtonStyle(context),
          onPressed: () {
            if (_formKey.currentState?.validate() != true) return;
            Navigator.of(context).pop(_pathCtrl.text.trim());
          },
          child: Text(context.l10n.commonOpen),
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
  late final RemoteOpScope _opScope = RemoteOpScope(widget.controller);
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
    _opScope.dispose();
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
      backgroundColor: tokens.bgSurfaceRaised,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(tokens),
      title: Text(
        context.l10n.worktreeNew,
        style: AnywhereTypography.title(tokens),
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
                  title: context.l10n.worktreeCreateFailed,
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
                  labelText: context.l10n.worktreeBranchName,
                  hintText: context.l10n.worktreeBranchHint,
                ),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? context.l10n.worktreeBranchRequired : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('wt-base-ref-field'),
                controller: _baseRefCtrl,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: context.l10n.worktreeBaseRef,
                  hintText: context.l10n.worktreeBaseRefHint,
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
                  labelText: context.l10n.worktreeTargetDir,
                  helperText: context.l10n.worktreeTargetDirHelper,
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
          child: Text(context.l10n.commonCancel),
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
                    final created = await _opScope.run(
                      'wt-create',
                      (String opId) => widget.controller.client.createWorktree(
                        opId: opId,
                        machineId: widget.machineId,
                        repoFolder: widget.repoPath,
                        branch: branch,
                        baseRef: baseRef.isEmpty ? null : baseRef,
                        worktreeRootOverride:
                            dirOverride.isEmpty ? null : dirOverride,
                      ),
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
          child: Text(
            _creating
                ? context.l10n.worktreeCreating
                : context.l10n.worktreeCreate,
          ),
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
  late final RemoteOpScope _opScope = RemoteOpScope(widget.controller);
  bool _forceConfirmed = false;
  bool _removing = false;
  String? _error;

  @override
  void dispose() {
    _opScope.dispose();
    super.dispose();
  }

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
      await _opScope.run(
        'wt-remove',
        (String opId) => widget.controller.client.removeWorktree(
          opId: opId,
          machineId: widget.machineId,
          worktreePath: widget.worktree.path,
          force: force,
        ),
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
      backgroundColor: tokens.bgSurfaceRaised,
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
              context.l10n.worktreeRemoveTitle,
              style: AnywhereTypography.title(tokens),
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
                title: context.l10n.worktreeRemoveFailed,
                body: _error,
                accentColor: tokens.signalDanger,
              ),
              const SizedBox(height: 10),
            ],
            if (!check.isLinked) ...<Widget>[
              InstrumentCallout(
                icon: LucideIcons300.ban,
                title: context.l10n.worktreeMainCannotRemove,
                body: context.l10n.worktreeOnlyLinked,
                accentColor: tokens.signalDanger,
              ),
              const SizedBox(height: 8),
            ],
            if (check.dirty) ...<Widget>[
              InstrumentCallout(
                icon: LucideIcons300.triangleAlert,
                title: context.l10n.worktreeDirty,
                body:
                    context.l10n.worktreeDirtyBody,
                accentColor: tokens.signalDanger,
              ),
              const SizedBox(height: 8),
            ],
            if (check.unpushedSubmodules.isNotEmpty) ...<Widget>[
              InstrumentCallout(
                icon: LucideIcons300.shieldAlert,
                title: context.l10n.worktreeUnpushed,
                body:
                    context.l10n.worktreeUnpushedBody(
                  check.unpushedSubmodules.join(', '),
                ),
                accentColor: tokens.signalDanger,
              ),
              const SizedBox(height: 8),
            ],
            if (_hasLocked) ...<Widget>[
              InstrumentCallout(
                icon: LucideIcons300.lock,
                title: context.l10n.worktreeLockedFirst,
                body:
                    context.l10n.worktreeLockedBody(check.locked ?? ''),
                accentColor: tokens.signalNeedsYou,
              ),
              const SizedBox(height: 8),
            ],
            if (_hasForceableGuards && !_hasLocked) ...<Widget>[
              const SizedBox(height: 4),
              HerdrGroupCard(
                backgroundColor: tokens.bgSurfaceHover,
                child: CheckboxListTile(
                  key: const ValueKey<String>('wt-force-confirm-toggle'),
                  value: _forceConfirmed,
                  onChanged: _removing
                      ? null
                      : (bool? v) =>
                          setState(() => _forceConfirmed = v ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    context.l10n.worktreeConfirmForce,
                    style: AnywhereTypography.cardPrimary(
                      tokens,
                    ).copyWith(fontSize: 13.5),
                  ),
                  subtitle: Text(
                    context.l10n.worktreeConfirmForceBody,
                    style: AnywhereTypography.caption(tokens),
                  ),
                ),
              ),
            ] else if (!_hasGuards)
              InstrumentCallout(
                icon: LucideIcons300.shieldCheck,
                title: context.l10n.worktreeClean,
                body: context.l10n.worktreeCleanBody,
                accentColor: tokens.signalPositive,
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _removing ? null : () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: Text(context.l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey<String>('wt-confirm-remove-normal'),
          style: instrumentPrimaryButtonStyle(context),
          onPressed: (!_removing && check.isLinked && !_hasGuards)
              ? () => _executeRemove(force: false)
              : null,
          child: Text(context.l10n.worktreeRemove),
        ),
        if (_hasForceableGuards && !_hasLocked)
          FilledButton(
            key: const ValueKey<String>('wt-confirm-remove-force'),
            style: instrumentDangerButtonStyle(context),
            onPressed: (!_removing && check.isLinked && _forceConfirmed)
                ? () => _executeRemove(force: true)
                : null,
            child: Text(context.l10n.worktreeForceRemove),
          ),
      ],
    );
  }
}
