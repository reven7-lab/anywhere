import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';

FfiUserPreferences _prefsOf(AnywhereController controller) =>
    controller.snapshot?.preferences ?? defaultUserPreferences();

/// Opens the voice dictation settings sheet (engine, offline model, Wi-Fi policy).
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
