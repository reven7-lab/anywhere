import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';

FfiUserPreferences _prefsOf(AnywhereController controller) =>
    controller.snapshot?.preferences ?? defaultUserPreferences();

/// Opens the Key Bar macro editor bottom sheet (add, edit, reorder, delete, reset).
Future<void> showKeyBarSettingsSheet({
  required BuildContext context,
  required AnywhereController controller,
  required Future<void> Function(FfiUserPreferences next) onSavePrefs,
}) {
  Future<void> openMacroEditor(BuildContext hostCtx, {int? editIndex}) async {
    final prefs = _prefsOf(controller);
    final existing = editIndex != null ? prefs.keyBarMacros[editIndex] : null;
    final saved = await showDialog<FfiKeyBarMacro>(
      context: hostCtx,
      builder: (BuildContext ctx) => _KeyBarMacroDialog(existing: existing),
    );
    if (saved != null) {
      final latest = _prefsOf(controller);
      final list = List<FfiKeyBarMacro>.from(latest.keyBarMacros);
      if (editIndex != null && editIndex < list.length) {
        list[editIndex] = saved;
      } else {
        list.add(saved);
      }
      await onSavePrefs(latest.copyWith(keyBarMacros: list));
    }
  }

  Future<void> moveMacro(int index, int delta) async {
    final prefs = _prefsOf(controller);
    final target = index + delta;
    if (target < 0 || target >= prefs.keyBarMacros.length) return;
    final list = List<FfiKeyBarMacro>.from(prefs.keyBarMacros);
    final item = list.removeAt(index);
    list.insert(target, item);
    await onSavePrefs(prefs.copyWith(keyBarMacros: list));
  }

  Future<void> deleteMacro(int index) async {
    final prefs = _prefsOf(controller);
    if (index < 0 || index >= prefs.keyBarMacros.length) return;
    final list = List<FfiKeyBarMacro>.from(prefs.keyBarMacros)..removeAt(index);
    await onSavePrefs(prefs.copyWith(keyBarMacros: list));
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
            title: ctx.l10n.settingsKeyBar,
            subtitle: ctx.l10n.keybarSettingsConfigured(
              prefs.keyBarMacros.length,
            ),
            maxHeightFactor: 0.85,
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 24),
              children: <Widget>[
                if (prefs.keyBarMacros.isNotEmpty)
                  HerdrGroupCard.list(
                    dividerIndent: 14,
                    children: <Widget>[
                      for (var i = 0; i < prefs.keyBarMacros.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Row(
                            children: <Widget>[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.bgSurfaceRaised,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: tokens.borderHairline,
                                  ),
                                ),
                                child: Text(
                                  prefs.keyBarMacros[i].label,
                                  style: AnywhereTypography.terminalMono(
                                    color: tokens.fgPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  <String>[
                                    if (prefs.keyBarMacros[i].sendText != null)
                                      '"${prefs.keyBarMacros[i].sendText}"',
                                    if (prefs.keyBarMacros[i].keys.isNotEmpty)
                                      prefs.keyBarMacros[i].keys.join(' + '),
                                  ].join(' · '),
                                  style: AnywhereTypography.microMeta(tokens),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              InstrumentIconButton(
                                icon: LucideIcons300.arrowUp,
                                tooltip: ctx.l10n.keybarSettingsMoveUp,
                                onPressed:
                                    i == 0 ? null : () => moveMacro(i, -1),
                              ),
                              InstrumentIconButton(
                                icon: LucideIcons300.arrowDown,
                                tooltip: ctx.l10n.keybarSettingsMoveDown,
                                onPressed: i == prefs.keyBarMacros.length - 1
                                    ? null
                                    : () => moveMacro(i, 1),
                              ),
                              InstrumentIconButton(
                                icon: LucideIcons300.pencil,
                                tooltip: ctx.l10n.keybarSettingsEdit,
                                onPressed: () =>
                                    openMacroEditor(ctx, editIndex: i),
                              ),
                              InstrumentIconButton(
                                icon: LucideIcons300.trash2,
                                tooltip: ctx.l10n.keybarSettingsDelete,
                                iconColor: tokens.fgMuted,
                                onPressed: () => deleteMacro(i),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    FilledButton.icon(
                      key: const ValueKey<String>('keybar-add-macro'),
                      style: instrumentPrimaryButtonStyle(ctx),
                      onPressed: () => openMacroEditor(ctx),
                      icon: const Icon(LucideIcons300.plus, size: 15),
                      label: Text(ctx.l10n.keybarSettingsAdd),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey<String>('keybar-reset-defaults'),
                      style: instrumentSecondaryButtonStyle(ctx),
                      onPressed: () => onSavePrefs(
                        prefs.copyWith(keyBarMacros: defaultKeyBarMacros()),
                      ),
                      icon: const Icon(LucideIcons300.rotateCcw, size: 15),
                      label: Text(ctx.l10n.keybarSettingsReset),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

/// Opens the Voice Dictation engine and offline model management sheet.
Future<void> showDictationSettingsSheet({
  required BuildContext context,
  required AnywhereController controller,
  required OfflineModelStatus initialStatus,
  required ValueChanged<OfflineModelStatus> onStatusChanged,
  required Future<void> Function(FfiUserPreferences next) onSavePrefs,
}) {
  var offlineStatus = initialStatus;

  return showHerdrSheet<void>(
    context: context,
    builder: (BuildContext sheetContext) {
      return StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setSheetState) {
          return ValueListenableBuilder<FfiAppSnapshot?>(
            valueListenable: controller.snapshotListenable,
            builder: (BuildContext bCtx, _, _) {
              final tokens = AnywhereTokens.of(bCtx);
              final gutter = instrumentGutter(bCtx);
              final prefs = _prefsOf(controller);

              Future<void> prepareOffline() async {
                setSheetState(
                  () => offlineStatus = OfflineModelStatus.downloading,
                );
                onStatusChanged(OfflineModelStatus.downloading);
                final status = await controller.platform.speechDictation
                    .prepareOfflineModel(
                  wifiOnly: _prefsOf(controller).voiceOfflineWifiOnly,
                  networkMonitor: controller.platform.networkMonitor,
                );
                onStatusChanged(status);
                if (bCtx.mounted) {
                  setSheetState(() => offlineStatus = status);
                }
              }

              final l10n = bCtx.l10n;
              final options = <(FfiVoiceEngine, String, String)>[
                (
                  FfiVoiceEngine.system,
                  l10n.dictationSystem,
                  l10n.dictationSystemHint,
                ),
                (
                  FfiVoiceEngine.offlineWhisper,
                  l10n.dictationOnDevice,
                  l10n.dictationOnDeviceHint,
                ),
                (
                  FfiVoiceEngine.disabled,
                  l10n.dictationOff,
                  l10n.dictationOffHint,
                ),
              ];

              return HerdrSheetFrame(
                title: l10n.settingsDictation,
                maxHeightFactor: 0.8,
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 24),
                  children: <Widget>[
                    HerdrGroupCard.list(
                      dividerIndent: 14,
                      children: options.map((opt) {
                        final (engine, title, subtitle) = opt;
                        final selected = prefs.voiceEngine == engine;
                        return HerdrSettingsRow(
                          key: ValueKey<String>(
                            'dictation-option-${engine.name}',
                          ),
                          label: title,
                          subtitle: subtitle,
                          trailing: selected
                              ? Icon(
                                  LucideIcons300.check,
                                  size: 18,
                                  color: tokens.fgPrimary,
                                )
                              : const SizedBox(width: 18),
                          onTap: () =>
                              onSavePrefs(prefs.copyWith(voiceEngine: engine)),
                        );
                      }).toList(growable: false),
                    ),
                    const SizedBox(height: 14),
                    HerdrGroupCard.list(
                      dividerIndent: 14,
                      children: <Widget>[
                        HerdrSettingsRow(
                          label: l10n.dictationWifiOnly,
                          trailing: Switch(
                            key: const ValueKey<String>(
                              'voice-wifi-only-toggle',
                            ),
                            value: prefs.voiceOfflineWifiOnly,
                            onChanged: (bool v) => onSavePrefs(
                              prefs.copyWith(voiceOfflineWifiOnly: v),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      key: const ValueKey<String>(
                                        'voice-prepare-offline-btn',
                                      ),
                                      style:
                                          instrumentSecondaryButtonStyle(bCtx),
                                      onPressed: prepareOffline,
                                      icon: const Icon(
                                        LucideIcons300.download,
                                        size: 15,
                                      ),
                                      label: Text(l10n.dictationPrepareModel),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _offlineStatusBadge(
                                    l10n,
                                    tokens,
                                    offlineStatus,
                                  ),
                                ],
                              ),
                              if (offlineStatus ==
                                  OfflineModelStatus
                                      .blockedNeedsWifi) ...<Widget>[
                                const SizedBox(height: 10),
                                InstrumentCallout(
                                  icon: LucideIcons300.wifiOff,
                                  title: l10n.dictationWifiRequired,
                                  body: l10n.dictationWifiRequiredBody,
                                  accentColor: tokens.signalNeedsYou,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      );
    },
  );
}

Widget _offlineStatusBadge(
  AppLocalizations l10n,
  AnywhereTokens tokens,
  OfflineModelStatus status,
) {
  return switch (status) {
    OfflineModelStatus.ready => InstrumentBadge(
        label: l10n.dictationStatusReady,
        foreground: tokens.signalPositive,
        background: tokens.signalPositive.withValues(alpha: 0.14),
      ),
    OfflineModelStatus.downloading => InstrumentBadge(
        label: l10n.dictationStatusDownloading,
        foreground: tokens.signalWorking,
        background: tokens.signalWorking.withValues(alpha: 0.14),
      ),
    OfflineModelStatus.blockedNeedsWifi => InstrumentBadge(
        label: l10n.dictationStatusNeedsWifi,
        foreground: tokens.signalNeedsYou,
        background: tokens.signalNeedsYouBg,
      ),
    OfflineModelStatus.notInstalled => InstrumentBadge(
        label: l10n.dictationStatusNotInstalled,
        foreground: tokens.fgMuted,
        background: tokens.bgSurfaceRaised,
      ),
  };
}

class _KeyBarMacroDialog extends StatefulWidget {
  const _KeyBarMacroDialog({this.existing});

  final FfiKeyBarMacro? existing;

  @override
  State<_KeyBarMacroDialog> createState() => _KeyBarMacroDialogState();
}

class _KeyBarMacroDialogState extends State<_KeyBarMacroDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelCtrl;
  late final TextEditingController _keysCtrl;
  late final TextEditingController _textCtrl;

  @override
  void initState() {
    super.initState();
    _labelCtrl = TextEditingController(text: widget.existing?.label ?? '');
    _keysCtrl = TextEditingController(
      text: widget.existing != null ? widget.existing!.keys.join(', ') : '',
    );
    _textCtrl = TextEditingController(text: widget.existing?.sendText ?? '');
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _keysCtrl.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dTokens = AnywhereTokens.of(context);
    return AlertDialog(
      backgroundColor: dTokens.bgSurfaceRaised,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(dTokens),
      title: Text(
        widget.existing == null
            ? context.l10n.keybarSettingsAddTitle
            : context.l10n.keybarSettingsEditTitle,
        style: AnywhereTypography.title(dTokens),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextFormField(
                key: const ValueKey<String>('macro-label-field'),
                controller: _labelCtrl,
                decoration: instrumentInputDecoration(
                  dTokens,
                  labelText: context.l10n.keybarSettingsLabel,
                  hintText: context.l10n.keybarSettingsLabelHint,
                ),
                validator: (String? v) => (v == null || v.trim().isEmpty)
                    ? context.l10n.keybarSettingsLabelRequired
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('macro-text-field'),
                controller: _textCtrl,
                decoration: instrumentInputDecoration(
                  dTokens,
                  labelText: context.l10n.keybarSettingsSendText,
                  hintText: context.l10n.keybarSettingsSendTextHint,
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('macro-keys-field'),
                controller: _keysCtrl,
                style: AnywhereTypography.terminalMono(
                  color: dTokens.fgPrimary,
                  fontSize: 12,
                ),
                decoration: instrumentInputDecoration(
                  dTokens,
                  labelText: context.l10n.keybarSettingsKeyTokens,
                  hintText: context.l10n.keybarSettingsKeyTokensHint,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: Text(context.l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey<String>('macro-save-btn'),
          style: instrumentPrimaryButtonStyle(context),
          onPressed: () {
            if (_formKey.currentState?.validate() != true) return;
            final keys = _keysCtrl.text
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList(growable: false);
            final sendText = _textCtrl.text.trim();
            Navigator.of(context).pop(
              FfiKeyBarMacro(
                label: _labelCtrl.text.trim(),
                sendText: sendText.isEmpty ? null : sendText,
                keys: keys,
              ),
            );
          },
          child: Text(context.l10n.commonSave),
        ),
      ],
    );
  }
}
