import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';

/// Opens a graphical folder browser on [machineId] starting at [initialPath]
/// and returns the selected remote directory path, or `null` if cancelled.
Future<String?> showRemoteDirectoryPickerSheet({
  required BuildContext context,
  required AnywhereController controller,
  required String machineId,
  required String initialPath,
}) {
  return showHerdrSheet<String>(
    context: context,
    builder: (_) => RemoteDirectoryPickerSheet(
      controller: controller,
      machineId: machineId,
      initialPath: initialPath,
    ),
  );
}

/// Normalizes a remote POSIX or Windows directory path for display and comparison.
String normalizeRemoteDirPath(String raw) {
  final cleaned = raw.trim().replaceAll('\\', '/');
  if (cleaned.isEmpty) return '~';
  if (cleaned == '/' || cleaned == '~') return cleaned;
  var out = cleaned;
  while (out.length > 1 && out.endsWith('/')) {
    // Keep Windows drive root like "C:/".
    if (out.length == 3 && out[1] == ':') break;
    out = out.substring(0, out.length - 1);
  }
  return out;
}

/// Returns the parent directory of [path], or `null` at filesystem root (`/` or `C:/`).
String? parentRemoteDirPath(String path) {
  final norm = normalizeRemoteDirPath(path);
  if (norm == '/' || norm == '~') return null;
  if (norm.length == 3 && norm[1] == ':' && norm.endsWith('/')) return null;
  final idx = norm.lastIndexOf('/');
  if (idx < 0) return null;
  if (idx == 0) return '/';
  if (idx == 2 && norm[1] == ':') return '${norm.substring(0, 2)}/';
  return norm.substring(0, idx);
}

/// Joins [childName] onto [dirPath] without doubling slashes.
String joinRemoteDirPath(String dirPath, String childName) {
  final norm = normalizeRemoteDirPath(dirPath);
  if (norm == '/') return '/$childName';
  if (norm.endsWith('/')) return '$norm$childName';
  return '$norm/$childName';
}

/// Splits [path] into clickable breadcrumb `(label, fullPath)` pairs.
List<({String label, String path})> remotePathBreadcrumbs(String path) {
  final norm = normalizeRemoteDirPath(path);
  if (norm == '~') return const <({String label, String path})>[(label: '~', path: '~')];
  if (norm == '/') return const <({String label, String path})>[(label: '/', path: '/')];

  final crumbs = <({String label, String path})>[];
  if (norm.startsWith('/')) {
    crumbs.add((label: '/', path: '/'));
    final parts = norm.substring(1).split('/').where((p) => p.isNotEmpty);
    var acc = '';
    for (final part in parts) {
      acc = '$acc/$part';
      crumbs.add((label: part, path: acc));
    }
    return crumbs;
  }

  final parts = norm.split('/').where((p) => p.isNotEmpty).toList();
  var acc = '';
  for (var i = 0; i < parts.length; i++) {
    final part = parts[i];
    if (i == 0 && part.endsWith(':')) {
      acc = '$part/';
    } else if (acc.isEmpty) {
      acc = part;
    } else if (acc.endsWith('/')) {
      acc = '$acc$part';
    } else {
      acc = '$acc/$part';
    }
    crumbs.add((label: part, path: acc));
  }
  return crumbs;
}

/// Graphical remote folder browser backed by `listRemoteDirectory`.
class RemoteDirectoryPickerSheet extends StatefulWidget {
  const RemoteDirectoryPickerSheet({
    super.key,
    required this.controller,
    required this.machineId,
    required this.initialPath,
  });

  final AnywhereController controller;
  final String machineId;
  final String initialPath;

  @override
  State<RemoteDirectoryPickerSheet> createState() =>
      _RemoteDirectoryPickerSheetState();
}

class _RemoteDirectoryPickerSheetState
    extends State<RemoteDirectoryPickerSheet> {
  late final RemoteOpScope _opScope = RemoteOpScope(widget.controller);
  late String _currentPath;
  List<FfiFileEntry> _entries = const <FfiFileEntry>[];
  bool _loading = true;
  bool _showHidden = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _currentPath = normalizeRemoteDirPath(widget.initialPath);
    _loadPath(_currentPath);
  }

  @override
  void dispose() {
    _opScope.dispose();
    super.dispose();
  }

  Future<void> _loadPath(String path) async {
    final target = normalizeRemoteDirPath(path);
    final opId = _opScope.start('dirpick');
    setState(() {
      _loading = true;
      _error = null;
      _currentPath = target;
    });
    try {
      final listing = await widget.controller.client.listRemoteDirectory(
        opId: opId,
        machineId: widget.machineId,
        root: target,
        relPath: '',
        totalSoFar: 0,
      );
      _opScope.finish(opId);
      if (!mounted) return;
      final resolved = normalizeRemoteDirPath(
        listing.root.isNotEmpty ? listing.root : target,
      );
      final dirs = listing.entries.where((e) => e.isDir).toList(growable: false)
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      setState(() {
        _currentPath = resolved;
        _entries = dirs;
        _loading = false;
      });
    } catch (err) {
      _opScope.finish(opId);
      if (!mounted) return;
      setState(() {
        _error = '$err';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final gutter = instrumentGutter(context);
    final parent = parentRemoteDirPath(_currentPath);
    final crumbs = remotePathBreadcrumbs(_currentPath);
    final visibleDirs = _entries
        .where((e) => _showHidden || !e.name.startsWith('.'))
        .toList(growable: false);

    return HerdrSheetFrame(
      title: context.l10n.newMenuChooseDirectoryTitle,
      leadingIcon: LucideIcons300.folder,
      maxHeightFactor: 0.85,
      actions: <Widget>[
        InstrumentIconButton(
          key: const ValueKey<String>('dir-picker-toggle-hidden'),
          icon: _showHidden ? LucideIcons300.eye : LucideIcons300.eyeOff,
          tooltip: _showHidden
              ? context.l10n.newMenuHideHiddenFolders
              : context.l10n.newMenuShowHiddenFolders,
          active: _showHidden,
          onPressed: () => setState(() => _showHidden = !_showHidden),
        ),
        InstrumentIconButton(
          key: const ValueKey<String>('dir-picker-refresh'),
          icon: LucideIcons300.refreshCw,
          tooltip: context.l10n.newMenuRefreshFolder,
          onPressed: _loading ? null : () => _loadPath(_currentPath),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 6),
              itemCount: crumbs.length,
              separatorBuilder: (_, _) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Icon(
                  LucideIcons300.chevronRight,
                  size: 14,
                  color: tokens.fgMuted,
                ),
              ),
              itemBuilder: (context, index) {
                final crumb = crumbs[index];
                final isLast = index == crumbs.length - 1;
                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: isLast ? null : () => _loadPath(crumb.path),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isLast ? tokens.bgSurfaceHover : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      crumb.label,
                      style: AnywhereTypography.microMeta(tokens).copyWith(
                        color: isLast ? tokens.fgPrimary : tokens.fgSecondary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Divider(height: 1, color: tokens.borderHairline),
          Expanded(
            child: _loading
                ? Center(
                    child: InstrumentSpinner(
                      size: 20,
                      color: tokens.fgSecondary,
                    ),
                  )
                : _error != null
                    ? Padding(
                        padding: EdgeInsets.all(gutter),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            InstrumentCallout(
                              icon: LucideIcons300.triangleAlert,
                              title: context.l10n.newMenuActionFailed,
                              body: _error,
                              accentColor: tokens.signalDanger,
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: () => _loadPath(_currentPath),
                              style: instrumentSecondaryButtonStyle(context),
                              child: Text(context.l10n.commonRetry),
                            ),
                          ],
                        ),
                      )
                    : ListView(
                        padding: EdgeInsets.fromLTRB(gutter, 6, gutter, 12),
                        children: <Widget>[
                          if (parent != null) ...<Widget>[
                            _FolderRow(
                              key: const ValueKey<String>('dir-picker-parent'),
                              icon: LucideIcons300.cornerLeftUp,
                              label: context.l10n.newMenuParentDirectory,
                              subtitle: parent,
                              onTap: () => _loadPath(parent),
                            ),
                            Divider(
                              height: 1,
                              indent: 40,
                              color: tokens.borderHairline,
                            ),
                          ],
                          if (visibleDirs.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 28),
                              child: Center(
                                child: Text(
                                  context.l10n.newMenuNoSubfolders,
                                  style: AnywhereTypography.caption(tokens),
                                ),
                              ),
                            )
                          else
                            for (var i = 0; i < visibleDirs.length; i++) ...<Widget>[
                              if (i > 0)
                                Divider(
                                  height: 1,
                                  indent: 40,
                                  color: tokens.borderHairline,
                                ),
                              _FolderRow(
                                key: ValueKey<String>(
                                  'dir-picker-entry-${visibleDirs[i].name}',
                                ),
                                icon: LucideIcons300.folder,
                                label: visibleDirs[i].name,
                                onTap: () => _loadPath(
                                  joinRemoteDirPath(
                                    _currentPath,
                                    visibleDirs[i].name,
                                  ),
                                ),
                              ),
                            ],
                        ],
                      ),
          ),
          Container(
            decoration: BoxDecoration(
              color: tokens.bgSurfaceRaised,
              border: Border(top: BorderSide(color: tokens.borderHairline)),
            ),
            padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  _currentPath,
                  style: AnywhereTypography.microMeta(tokens).copyWith(
                    color: tokens.fgSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 10),
                FilledButton(
                  key: const ValueKey<String>('dir-picker-confirm'),
                  style: instrumentPrimaryButtonStyle(
                    context,
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: _loading
                      ? null
                      : () => Navigator.of(context).pop(_currentPath),
                  child: Text(context.l10n.newMenuUseDirectory),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FolderRow extends StatelessWidget {
  const _FolderRow({
    super.key,
    required this.icon,
    required this.label,
    this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 18, color: tokens.fgSecondary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      label,
                      style: AnywhereTypography.cardPrimary(tokens),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: AnywhereTypography.microMeta(tokens),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                LucideIcons300.chevronRight,
                size: 16,
                color: tokens.fgMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
