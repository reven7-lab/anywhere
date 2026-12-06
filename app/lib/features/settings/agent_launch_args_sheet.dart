import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import '../new_menu/agent_launch_args.dart';

/// Opens the per-Agent launch argument editor: one row per Agent, edited in place.
Future<void> showAgentLaunchArgsSheet({
  required BuildContext context,
  required AnywhereController controller,
  required Future<void> Function(FfiUserPreferences next) onSavePrefs,
}) {
  Future<void> editEntry(BuildContext hostCtx, String key) async {
    final existingArgs = agentLaunchArgsFor(controller.preferences, key);
    final saved = await showDialog<FfiAgentLaunchArg>(
      context: hostCtx,
      builder: (BuildContext ctx) => _AgentLaunchArgDialog(
        fixedKey: key,
        initialArgs: existingArgs,
      ),
    );
    if (saved == null) return;
    final latest = controller.preferences;
    await onSavePrefs(
      latest.copyWith(
        agentLaunchArgs: upsertAgentLaunchArg(latest.agentLaunchArgs, saved),
      ),
    );
  }

  Future<void> addEntry(BuildContext hostCtx) async {
    final added = await showDialog<FfiAgentLaunchArg>(
      context: hostCtx,
      builder: (BuildContext ctx) => const _AgentLaunchArgDialog(),
    );
    if (added == null) return;
    final latest = controller.preferences;
    await onSavePrefs(
      latest.copyWith(
        agentLaunchArgs: upsertAgentLaunchArg(latest.agentLaunchArgs, added),
      ),
    );
  }

  Future<void> removeEntry(String key) async {
    final latest = controller.preferences;
    await onSavePrefs(
      latest.copyWith(
        agentLaunchArgs: removeAgentLaunchArg(latest.agentLaunchArgs, key),
      ),
    );
  }

  return showHerdrSheet<void>(
    context: context,
    builder: (BuildContext sheetContext) {
      return ValueListenableBuilder<FfiAppSnapshot?>(
        valueListenable: controller.snapshotListenable,
        builder: (BuildContext ctx, _, _) {
          final tokens = AnywhereTokens.of(ctx);
          final gutter = instrumentGutter(ctx);
          final prefs = controller.preferences;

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

class _AgentLaunchArgDialog extends StatefulWidget {
  const _AgentLaunchArgDialog({this.fixedKey, this.initialArgs = ''});

  final String? fixedKey;
  final String initialArgs;

  @override
  State<_AgentLaunchArgDialog> createState() => _AgentLaunchArgDialogState();
}

class _AgentLaunchArgDialogState extends State<_AgentLaunchArgDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _keyCtrl = TextEditingController();
  late final TextEditingController _argsCtrl = TextEditingController(
    text: widget.initialArgs,
  );

  bool get _isEditing => widget.fixedKey != null;

  @override
  void dispose() {
    _keyCtrl.dispose();
    _argsCtrl.dispose();
    super.dispose();
  }

  void _save() {
    if (!_isEditing && _formKey.currentState?.validate() != true) return;
    final key = widget.fixedKey ?? _keyCtrl.text.trim().toLowerCase();
    Navigator.of(
      context,
    ).pop(FfiAgentLaunchArg(key: key, args: _argsCtrl.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final fixedKey = widget.fixedKey;
    return AlertDialog(
      title: Text(
        fixedKey != null
            ? context.l10n.agentLaunchArgsEditTitle(fixedKey)
            : context.l10n.agentLaunchArgsAdd,
        style: AnywhereTypography.title(tokens),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (!_isEditing) ...<Widget>[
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
              ],
              TextFormField(
                key: ValueKey<String>(
                  _isEditing
                      ? 'agent-args-args-field'
                      : 'agent-args-new-args-field',
                ),
                controller: _argsCtrl,
                autofocus: _isEditing,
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
          key: ValueKey<String>(
            _isEditing ? 'agent-args-save' : 'agent-args-add-save',
          ),
          style: instrumentPrimaryButtonStyle(context),
          onPressed: _save,
          child: Text(context.l10n.commonSave),
        ),
      ],
    );
  }
}
