import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import '../settings/instrument_chrome.dart';

/// Transient in-memory SSH authentication modal for passphrases, passwords, and
/// keyboard-interactive MFA/OTP challenges. Never persists entered secrets.
class AuthPromptDialog extends StatefulWidget {
  const AuthPromptDialog({
    super.key,
    required this.controller,
    required this.prompt,
  });

  final AnywhereController controller;
  final FfiAuthPrompt prompt;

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
            FfiAuthPromptField(
              prompt: switch (widget.prompt.kind) {
                FfiAuthPromptKind.passphrase => 'Key Passphrase',
                FfiAuthPromptKind.password => 'SSH Password',
                FfiAuthPromptKind.keyboardInteractive => 'Verification Code',
              },
              echo: false,
            ),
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
    await widget.controller.resolveAuthPrompt(
      widget.prompt.requestId,
      FfiAuthResponse(cancelled: cancelled, answers: answers),
    );
    for (final ctrl in _controllers) {
      ctrl.clear();
    }
    if (!mounted) return;
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop(!cancelled);
    } else {
      setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final prompt = widget.prompt;
    final hopLabel = prompt.hop == FfiHopKind.jumpHost ? 'Jump Host' : 'Target';
    final kindLabel = switch (prompt.kind) {
      FfiAuthPromptKind.passphrase => 'Passphrase',
      FfiAuthPromptKind.password => 'Password',
      FfiAuthPromptKind.keyboardInteractive => 'MFA / Interactive',
    };

    return AlertDialog(
      backgroundColor: tokens.bgSurface,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(tokens),
      title: Row(
        children: <Widget>[
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: tokens.signalDone.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: tokens.signalDone.withValues(alpha: 0.35),
              ),
            ),
            child: ExcludeSemantics(
              child: Icon(
                LucideIcons300.keyRound,
                size: 16,
                color: tokens.signalDone,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              prompt.title.isEmpty ? 'SSH Authentication' : prompt.title,
              style: AnywhereTypography.cardPrimary(tokens),
            ),
          ),
          InstrumentBadge(
            label: hopLabel,
            foreground: tokens.signalDone,
            background: tokens.signalDone.withValues(alpha: 0.12),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: tokens.bgSurfaceRaised.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tokens.borderHairline),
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
                  InstrumentBadge(
                    label: kindLabel,
                    foreground: tokens.fgSecondary,
                    background: tokens.bgSurface,
                    borderColor: tokens.borderHairline,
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
                  labelText: _fields[i].prompt,
                  suffixIcon: !_fields[i].echo
                      ? InstrumentIconButton(
                          icon: _obscured[i]
                              ? LucideIcons300.eye
                              : LucideIcons300.eyeOff,
                          tooltip: _obscured[i] ? 'Show value' : 'Hide value',
                          onPressed: () =>
                              setState(() => _obscured[i] = !_obscured[i]),
                        )
                      : null,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              'Entered secrets stay in memory only and are never written to SQLite.',
              style: AnywhereTypography.microMeta(tokens),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const ValueKey<String>('auth-cancel'),
          onPressed: _submitting ? null : () => _submit(cancelled: true),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('auth-submit'),
          onPressed: _submitting ? null : () => _submit(cancelled: false),
          style: instrumentPrimaryButtonStyle(context),
          child: const Text('Authenticate'),
        ),
      ],
    );
  }
}
