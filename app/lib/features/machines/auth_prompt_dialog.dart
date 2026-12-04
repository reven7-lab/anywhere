import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';

/// Transient in-memory SSH authentication modal for passphrases, passwords, and
/// keyboard-interactive MFA/OTP challenges. Never persists entered secrets.
class AuthPromptDialog extends StatefulWidget {
  const AuthPromptDialog({
    super.key,
    required this.controller,
    required this.prompt,
    this.popOnResolve = true,
  });

  final AnywhereController controller;
  final FfiAuthPrompt prompt;
  final bool popOnResolve;

  @override
  State<AuthPromptDialog> createState() => _AuthPromptDialogState();
}

class _AuthPromptDialogState extends State<AuthPromptDialog> {
  late final List<FfiAuthPromptField> _fields;
  late final List<TextEditingController> _controllers;
  late final List<bool> _obscured;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _fields = widget.prompt.fields.isNotEmpty
        ? widget.prompt.fields
        : <FfiAuthPromptField>[
            // An empty prompt is labelled from the prompt kind at build time.
            const FfiAuthPromptField(prompt: '', echo: false),
          ];
    _controllers = List<TextEditingController>.generate(
      _fields.length,
      (_) => TextEditingController(),
      growable: false,
    );
    _obscured = _fields.map((f) => !f.echo).toList(growable: false);
  }

  @override
  void dispose() {
    for (final ctrl in _controllers) {
      ctrl.clear();
      ctrl.dispose();
    }
    super.dispose();
  }

  Future<void> _submit({required bool cancelled}) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    final answers = cancelled
        ? const <String>[]
        : _controllers.map((c) => c.text).toList(growable: false);
    var resolved = false;
    try {
      await widget.controller.resolveAuthPrompt(
        widget.prompt.requestId,
        FfiAuthResponse(cancelled: cancelled, answers: answers),
      );
      resolved = true;
    } finally {
      for (final ctrl in _controllers) {
        ctrl.clear();
      }
      if (mounted) {
        final nav =
            resolved && widget.popOnResolve ? Navigator.maybeOf(context) : null;
        if (nav != null && nav.canPop()) {
          nav.pop(!cancelled);
        } else {
          setState(() => _submitting = false);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final prompt = widget.prompt;
    final l10n = context.l10n;
    final hopLabel = prompt.hop == FfiHopKind.jumpHost
        ? l10n.authHopJumpHost
        : l10n.authHopTarget;
    final kindLabel = switch (prompt.kind) {
      FfiAuthPromptKind.passphrase => l10n.authKindPassphrase,
      FfiAuthPromptKind.password => l10n.authKindPassword,
      FfiAuthPromptKind.keyboardInteractive => l10n.authKindInteractive,
    };
    final fallbackFieldLabel = switch (prompt.kind) {
      FfiAuthPromptKind.passphrase => l10n.authFieldPassphrase,
      FfiAuthPromptKind.password => l10n.authFieldPassword,
      FfiAuthPromptKind.keyboardInteractive => l10n.authFieldCode,
    };

    return AlertDialog(
      backgroundColor: tokens.bgSurfaceRaised,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(tokens),
      title: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              prompt.title.isEmpty ? l10n.authTitle : prompt.title,
              style: AnywhereTypography.title(tokens),
            ),
          ),
          InstrumentBadge(
            label: hopLabel,
            foreground: tokens.fgSecondary,
            background: tokens.bgSurfaceHover,
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: tokens.bgSurfaceHover,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '${prompt.username}@${prompt.host}',
                      style: AnywhereTypography.terminalMono(
                        color: tokens.fgPrimary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    kindLabel,
                    style: AnywhereTypography.microMeta(tokens),
                  ),
                ],
              ),
            ),
            if (prompt.instructions.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                prompt.instructions,
                style: AnywhereTypography.cardSecondary(tokens),
              ),
            ],
            const SizedBox(height: 12),
            for (var i = 0; i < _fields.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 10),
              TextField(
                key: ValueKey<String>('auth-field-$i'),
                controller: _controllers[i],
                obscureText: _obscured[i],
                enableInteractiveSelection: true,
                autocorrect: false,
                enableSuggestions: false,
                autofillHints: _fields[i].echo
                    ? const <String>[AutofillHints.oneTimeCode]
                    : const <String>[AutofillHints.password],
                onSubmitted: i == _fields.length - 1
                    ? (_) => _submit(cancelled: false)
                    : null,
                style: AnywhereTypography.terminalMono(
                  color: tokens.fgPrimary,
                  fontSize: 13,
                ),
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: _fields[i].prompt.isEmpty
                      ? fallbackFieldLabel
                      : _fields[i].prompt,
                  suffixIcon: !_fields[i].echo
                      ? SizedBox.square(
                          dimension: 48,
                          child: InstrumentIconButton(
                          icon: _obscured[i]
                              ? LucideIcons300.eye
                              : LucideIcons300.eyeOff,
                          tooltip: _obscured[i]
                              ? l10n.authShowValue
                              : l10n.authHideValue,
                          onPressed: () =>
                              setState(() => _obscured[i] = !_obscured[i]),
                          ),
                        )
                      : null,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              l10n.authMemoryOnly,
              style: AnywhereTypography.caption(tokens),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const ValueKey<String>('auth-cancel'),
          onPressed: _submitting ? null : () => _submit(cancelled: true),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey<String>('auth-submit'),
          onPressed: _submitting ? null : () => _submit(cancelled: false),
          style: instrumentPrimaryButtonStyle(context),
          child: Text(l10n.authSubmit),
        ),
      ],
    );
  }
}
