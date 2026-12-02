import 'dart:convert';

import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';

FfiUserPreferences _prefsOf(AnywhereController controller) =>
    controller.snapshot?.preferences ?? defaultUserPreferences();

/// Opens the Alerts, default Worktree directory, and Config JSON export/import sheet.
Future<void> showAlertsAndBackupSheet({
  required BuildContext context,
  required AnywhereController controller,
  required Future<void> Function(FfiUserPreferences next) onSavePrefs,
  required ValueChanged<String> onFeedback,
  required ValueChanged<String> onError,
}) {
  final worktreeCtrl = TextEditingController(
    text: _prefsOf(controller).defaultWorktreeDir,
  );

  Future<void> exportConfigJson(BuildContext hostCtx) async {
    try {
      final jsonText = await controller.client.exportConfigJson();
      if (!hostCtx.mounted) return;
      await showDialog<void>(
        context: hostCtx,
        builder: (BuildContext ctx) {
          final dTokens = AnywhereTokens.of(ctx);
          return AlertDialog(
            backgroundColor: dTokens.bgSurface,
            surfaceTintColor: Colors.transparent,
            shape: instrumentDialogShape(dTokens),
            title: Text(
              'Export Config JSON',
              style: AnywhereTypography.cardPrimary(dTokens),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  InstrumentCallout(
                    icon: LucideIcons300.shieldCheck,
                    title: 'Non-secret backup only',
                    body:
                        'Private keys, passphrases, and CA certificates are excluded from JSON export.',
                    accentColor: dTokens.signalPositive,
                  ),
                  const SizedBox(height: 10),
                  HerdrGroupCard(
                    borderRadius: BorderRadius.circular(12),
                    backgroundColor: dTokens.bgSurfaceRaised,
                    padding: const EdgeInsets.all(10),
                    child: SelectableText(
                      jsonText,
                      style: AnywhereTypography.terminalMono(
                        color: dTokens.fgPrimary,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                child: const Text('Close'),
              ),
              FilledButton.icon(
                key: const ValueKey<String>('config-export-copy'),
                style: instrumentPrimaryButtonStyle(ctx),
                onPressed: () async {
                  await controller.platform.mediaAndClipboard
                      .writeClipboardText(jsonText);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                icon: const Icon(LucideIcons300.copy, size: 15),
                label: const Text('Copy JSON'),
              ),
            ],
          );
        },
      );
    } catch (err) {
      onError('$err');
    }
  }

  Future<void> importConfigJson(BuildContext hostCtx) async {
    final imported = await showDialog<bool>(
      context: hostCtx,
      builder: (BuildContext ctx) =>
          _ImportConfigJsonDialog(controller: controller),
    );
    if (imported == true) {
      onFeedback('Imported configuration JSON.');
    }
  }

  return showHerdrSheet<void>(
    context: context,
    builder: (BuildContext sheetContext) {
      return ValueListenableBuilder<FfiAppSnapshot?>(
        valueListenable: controller.snapshotListenable,
        builder: (BuildContext ctx, _, _) {
          final tokens = AnywhereTokens.of(ctx);
          final gutter = instrumentGutter(ctx);
          final prefs = _prefsOf(controller);

          return HerdrSheetFrame(
            title: 'Alerts & backup',
            maxHeightFactor: 0.85,
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 24),
              children: <Widget>[
                const InstrumentSectionHeader(
                  'Alerts',
                  padding: EdgeInsets.fromLTRB(4, 8, 4, 8),
                ),
                HerdrGroupCard.list(
                  dividerIndent: 14,
                  children: <Widget>[
                    HerdrSettingsRow(
                      label: 'Alert sounds',
                      trailing: Switch(
                        key: const ValueKey<String>('alert-sound-enabled'),
                        value: prefs.alertSoundEnabled,
                        onChanged: (bool v) =>
                            onSavePrefs(prefs.copyWith(alertSoundEnabled: v)),
                      ),
                    ),
                    HerdrSettingsRow(
                      label: 'Mute all alerts',
                      trailing: Switch(
                        key: const ValueKey<String>('alert-muted-toggle'),
                        value: prefs.alertMuted,
                        onChanged: (bool v) =>
                            onSavePrefs(prefs.copyWith(alertMuted: v)),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          OutlinedButton.icon(
                            key: const ValueKey<String>(
                              'alert-preview-blocked',
                            ),
                            style: instrumentSecondaryButtonStyle(
                              ctx,
                              foreground: tokens.signalNeedsYou,
                              borderColor:
                                  tokens.signalNeedsYou.withValues(alpha: 0.42),
                            ),
                            onPressed: () => controller
                                .platform.soundAlertPlayer
                                .playAlert(
                              AlertToneKind.blocked,
                              muted: prefs.alertMuted,
                              preview: true,
                            ),
                            icon: const Icon(LucideIcons300.play, size: 15),
                            label: const Text('Preview Blocked'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey<String>('alert-preview-done'),
                            style: instrumentSecondaryButtonStyle(
                              ctx,
                              foreground: tokens.signalDone,
                              borderColor:
                                  tokens.signalDone.withValues(alpha: 0.42),
                            ),
                            onPressed: () => controller
                                .platform.soundAlertPlayer
                                .playAlert(
                              AlertToneKind.done,
                              muted: prefs.alertMuted,
                              preview: true,
                            ),
                            icon: const Icon(LucideIcons300.play, size: 15),
                            label: const Text('Preview Done'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const InstrumentSectionHeader('Worktree & config backup'),
                HerdrGroupCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: TextField(
                              key: const ValueKey<String>(
                                'settings-worktree-dir-field',
                              ),
                              controller: worktreeCtrl,
                              style: AnywhereTypography.terminalMono(
                                color: tokens.fgPrimary,
                                fontSize: 12.5,
                              ),
                              decoration: instrumentInputDecoration(
                                tokens,
                                labelText: 'Default worktree directory',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            key: const ValueKey<String>(
                              'settings-worktree-dir-save',
                            ),
                            style: instrumentPrimaryButtonStyle(ctx),
                            onPressed: () async {
                              final dir = worktreeCtrl.text.trim();
                              if (dir.isEmpty) return;
                              await onSavePrefs(
                                prefs.copyWith(defaultWorktreeDir: dir),
                              );
                              onFeedback('Saved default worktree directory.');
                            },
                            child: const Text('Save'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          OutlinedButton.icon(
                            key: const ValueKey<String>('config-export-btn'),
                            style: instrumentSecondaryButtonStyle(ctx),
                            onPressed: () => exportConfigJson(ctx),
                            icon: const Icon(LucideIcons300.share, size: 15),
                            label: const Text('Export Config JSON'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey<String>('config-import-btn'),
                            style: instrumentSecondaryButtonStyle(ctx),
                            onPressed: () => importConfigJson(ctx),
                            icon: const Icon(LucideIcons300.upload, size: 15),
                            label: const Text('Import Config JSON'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  ).whenComplete(worktreeCtrl.dispose);
}

/// Shows the About & open-source licenses dialog.
Future<void> showAboutAnywhereDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) {
      final tokens = AnywhereTokens.of(dialogContext);
      return AlertDialog(
        backgroundColor: tokens.bgSurface,
        surfaceTintColor: Colors.transparent,
        shape: instrumentDialogShape(tokens),
        title: Row(
          children: <Widget>[
            const SettingsBadgeIcon(
              color: Color(0xFF6E707A),
              icon: LucideIcons300.info,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Anywhere',
                style: AnywhereTypography.cardPrimary(tokens),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Mobile terminal & coding-agent client for herdr-core.',
              style: AnywhereTypography.cardSecondary(tokens),
            ),
            const SizedBox(height: 12),
            Text(
              'Version 1.0.0\nTerminal engine: libghostty-vt',
              style: AnywhereTypography.terminalMono(
                color: tokens.fgSecondary,
                fontSize: 12,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              showLicensePage(
                context: context,
                applicationName: 'Anywhere',
                applicationVersion: '1.0.0',
              );
            },
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: const Text('Licenses'),
          ),
          FilledButton(
            style: instrumentPrimaryButtonStyle(dialogContext),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      );
    },
  );
}

class _ImportConfigJsonDialog extends StatefulWidget {
  const _ImportConfigJsonDialog({required this.controller});

  final AnywhereController controller;

  @override
  State<_ImportConfigJsonDialog> createState() =>
      _ImportConfigJsonDialogState();
}

class _ImportConfigJsonDialogState extends State<_ImportConfigJsonDialog> {
  final TextEditingController _jsonCtrl = TextEditingController();
  String? _dialogError;

  @override
  void dispose() {
    _jsonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dTokens = AnywhereTokens.of(context);
    return AlertDialog(
      backgroundColor: dTokens.bgSurface,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(dTokens),
      title: Text(
        'Import Config JSON',
        style: AnywhereTypography.cardPrimary(dTokens),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (_dialogError != null) ...<Widget>[
              InstrumentCallout(
                icon: LucideIcons300.triangleAlert,
                title: 'Invalid JSON',
                body: _dialogError,
                accentColor: dTokens.signalDanger,
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton.icon(
              style: instrumentSecondaryButtonStyle(context),
              onPressed: () async {
                final picked = await widget
                    .controller.platform.mediaAndClipboard
                    .pickDocument(
                  allowedMimeTypes: const <String>['application/json'],
                );
                if (picked != null && mounted) {
                  _jsonCtrl.text =
                      utf8.decode(picked.bytes, allowMalformed: true);
                  setState(() => _dialogError = null);
                }
              },
              icon: const Icon(LucideIcons300.folderOpen, size: 15),
              label: const Text('Pick JSON File'),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey<String>('config-import-input'),
              controller: _jsonCtrl,
              maxLines: 6,
              style: AnywhereTypography.terminalMono(
                color: dTokens.fgPrimary,
                fontSize: 11.5,
              ),
              decoration: instrumentInputDecoration(
                dTokens,
                labelText: 'Paste Config JSON',
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('config-import-submit'),
          style: instrumentPrimaryButtonStyle(context),
          onPressed: () async {
            final raw = _jsonCtrl.text.trim();
            try {
              final decoded = jsonDecode(raw);
              if (decoded is! Map<String, dynamic>) {
                throw const FormatException('Expected a JSON object');
              }
              await widget.controller.client.importConfigJson(jsonText: raw);
              if (context.mounted) Navigator.of(context).pop(true);
            } catch (err) {
              if (mounted) setState(() => _dialogError = '$err');
            }
          },
          child: const Text('Import'),
        ),
      ],
    );
  }
}
