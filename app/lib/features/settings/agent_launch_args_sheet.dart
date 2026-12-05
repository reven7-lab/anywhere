import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';

FfiUserPreferences _prefsOf(AnywhereController controller) =>
    controller.snapshot?.preferences ?? defaultUserPreferences();

/// Opens the per-Agent launch argument editor: one row per Agent, edited in place.
Future<void> showAgentLaunchArgsSheet({
  required BuildContext context,
  required AnywhereController controller,
  required Future<void> Function(FfiUserPreferences next) onSavePrefs,
}) {
  List<FfiAgentLaunchArg> upsertInPlace(
    List<FfiAgentLaunchArg> current,
    FfiAgentLaunchArg next,
  ) {
    final normalized = next.key.trim().toLowerCase();
    var replaced = false;
    final list = <FfiAgentLaunchArg>[];
    for (final entry in current) {
      if (entry.key.trim().toLowerCase() == normalized) {
        if (!replaced) {
          list.add(next);
          replaced = true;
        }
      } else {
        list.add(entry);
      }
    }
    if (!replaced) list.add(next);
    return list;
  }

  Future<void> editEntry(BuildContext hostCtx, String key) async {
    final prefs = _prefsOf(controller);
    final normalized = key.trim().toLowerCase();
    var existingArgs = '';
    for (final entry in prefs.agentLaunchArgs) {
      if (entry.key.trim().toLowerCase() == normalized) {
        existingArgs = entry.args;
        break;
      }
    }
    final saved = await showDialog<String>(
      context: hostCtx,
      builder: (BuildContext ctx) => _AgentLaunchArgsDialog(
        agentKey: key,
        initialArgs: existingArgs,
      ),
    );
    if (saved == null) return;
    final latest = _prefsOf(controller);
    final list = upsertInPlace(
      latest.agentLaunchArgs,
      FfiAgentLaunchArg(key: key, args: saved.trim()),
    );
    await onSavePrefs(latest.copyWith(agentLaunchArgs: list));
  }

  Future<void> addEntry(BuildContext hostCtx) async {
    final added = await showDialog<FfiAgentLaunchArg>(
      context: hostCtx,
      builder: (BuildContext ctx) => const _AgentPickDialog(),
    );
    if (added == null) return;
    final latest = _prefsOf(controller);
    final list = upsertInPlace(latest.agentLaunchArgs, added);
    await onSavePrefs(latest.copyWith(agentLaunchArgs: list));
  }

  Future<void> removeEntry(String key) async {
    final latest = _prefsOf(controller);
    final normalized = key.trim().toLowerCase();
    final list = <FfiAgentLaunchArg>[
      for (final entry in latest.agentLaunchArgs)
        if (entry.key.trim().toLowerCase() != normalized) entry,
    ];
    await onSavePrefs(latest.copyWith(agentLaunchArgs: list));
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
            title: ctx.l10n.agentLaunchArgsTitle,
            subtitle: ctx.l10n.agentLaunchArgsSubtitle,
            maxHeightFactor: 0.85,
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 24),
              children: <Widget>[
                if (prefs.agentLaunchArgs.isEmpty)
                  HerdrGroupCard(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      ctx.l10n.agentLaunchArgsEmpty,
                      style: AnywhereTypography.cardSecondary(tokens),
                    ),
                  )
                else
                  HerdrGroupCard.list(
                    dividerIndent: 14,
                    children: <Widget>[
                      for (final entry in prefs.agentLaunchArgs)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: InkWell(
                                  key: ValueKey<String>(
                                    'agent-args-row-${entry.key}',
                                  ),
                                  onTap: () => editEntry(ctx, entry.key),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minHeight: 52,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        14,
                                        10,
                                        8,
                                        10,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: <Widget>[
                                          Text(
                                            entry.key,
                                            style:
                                                AnywhereTypography.terminalMono(
                                                  color: tokens.fgPrimary,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            entry.args.isEmpty
                                                ? ctx.l10n
                                                      .agentLaunchArgsNoExtra
                                                : entry.args,
                                            style:
                                                AnywhereTypography.terminalMono(
                                                  color: tokens.fgMuted,
                                                  fontSize: 11.5,
                                                ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              InstrumentIconButton(
                                key: ValueKey<String>(
                                  'agent-args-delete-${entry.key}',
                                ),
                                icon: LucideIcons300.trash2,
                                tooltip: ctx.l10n.agentLaunchArgsRemove,
                                iconColor: tokens.fgMuted,
                                iconSize: 17,
                                onPressed: () => removeEntry(entry.key),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 14),
                HerdrGroupCard(
                  child: InkWell(
                    key: const ValueKey<String>('agent-args-add'),
                    onTap: () => addEntry(ctx),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(
                          children: <Widget>[
                            ExcludeSemantics(
                              child: Icon(
                                LucideIcons300.plus,
                                size: 16,
                                color: tokens.fgSecondary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              ctx.l10n.agentLaunchArgsAdd,
                              style: AnywhereTypography.cardPrimary(tokens),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

class _AgentLaunchArgsDialog extends StatefulWidget {
  const _AgentLaunchArgsDialog({
    required this.agentKey,
    required this.initialArgs,
  });

  final String agentKey;
  final String initialArgs;

  @override
  State<_AgentLaunchArgsDialog> createState() => _AgentLaunchArgsDialogState();
}

class _AgentLaunchArgsDialogState extends State<_AgentLaunchArgsDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.initialArgs,
  );

  @override
  void dispose() {
    _ctrl.dispose();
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
        context.l10n.agentLaunchArgsEditTitle(widget.agentKey),
        style: AnywhereTypography.title(tokens),
      ),
      content: SingleChildScrollView(
        child: TextField(
          key: const ValueKey<String>('agent-args-args-field'),
          controller: _ctrl,
          autofocus: true,
          style: AnywhereTypography.terminalMono(
            color: tokens.fgPrimary,
            fontSize: 13,
          ),
          decoration: instrumentInputDecoration(
            tokens,
            labelText: context.l10n.agentLaunchArgsArgsLabel,
            hintText: '--dangerously-skip-permissions',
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
          key: const ValueKey<String>('agent-args-save'),
          style: instrumentPrimaryButtonStyle(context),
          onPressed: () => Navigator.of(context).pop(_ctrl.text),
          child: Text(context.l10n.commonSave),
        ),
      ],
    );
  }
}

class _AgentPickDialog extends StatefulWidget {
  const _AgentPickDialog();

  @override
  State<_AgentPickDialog> createState() => _AgentPickDialogState();
}

class _AgentPickDialogState extends State<_AgentPickDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _keyCtrl = TextEditingController();
  final TextEditingController _argsCtrl = TextEditingController();

  @override
  void dispose() {
    _keyCtrl.dispose();
    _argsCtrl.dispose();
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
        context.l10n.agentLaunchArgsAdd,
        style: AnywhereTypography.title(tokens),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextFormField(
                key: const ValueKey<String>('agent-args-key-field'),
                controller: _keyCtrl,
                autofocus: true,
                style: AnywhereTypography.terminalMono(
                  color: tokens.fgPrimary,
                  fontSize: 13,
                ),
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: context.l10n.agentLaunchArgsKeyLabel,
                  hintText: 'codex',
                ),
                validator: (String? value) =>
                    (value == null || value.trim().isEmpty)
                        ? context.l10n.newMenuRequired
                        : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('agent-args-new-args-field'),
                controller: _argsCtrl,
                style: AnywhereTypography.terminalMono(
                  color: tokens.fgPrimary,
                  fontSize: 13,
                ),
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: context.l10n.agentLaunchArgsArgsLabel,
                  hintText: '--dangerously-skip-permissions',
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
          key: const ValueKey<String>('agent-args-add-save'),
          style: instrumentPrimaryButtonStyle(context),
          onPressed: () {
            if (_formKey.currentState?.validate() != true) return;
            final key = _keyCtrl.text.trim().toLowerCase();
            Navigator.of(
              context,
            ).pop(FfiAgentLaunchArg(key: key, args: _argsCtrl.text.trim()));
          },
          child: Text(context.l10n.commonSave),
        ),
      ],
    );
  }
}
