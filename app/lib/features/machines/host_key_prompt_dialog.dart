import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import '../settings/instrument_chrome.dart';

/// Host key verification dialog supporting Jump Host / Target hops, CA certificate
/// inspection, key-changed warnings, and strict lockout on revoked keys.
class HostKeyPromptDialog extends StatefulWidget {
  const HostKeyPromptDialog({
    super.key,
    required this.controller,
    required this.prompt,
  });

  final AnywhereController controller;
  final FfiHostKeyPrompt prompt;

  @override
  State<HostKeyPromptDialog> createState() => _HostKeyPromptDialogState();
}

class _HostKeyPromptDialogState extends State<HostKeyPromptDialog> {
  bool _submitting = false;

  bool get _isRevoked =>
      widget.prompt.failureReason == FfiHostKeyFailureReason.revoked;

  bool get _isKeyChanged =>
      widget.prompt.failureReason == FfiHostKeyFailureReason.keyChanged;

  Future<void> _resolve(FfiHostKeyDecision decision) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    await widget.controller.resolveHostKeyPrompt(
      widget.prompt.requestId,
      decision,
    );
    if (!mounted) return;
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop(decision);
    } else {
      setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final prompt = widget.prompt;
    final hopLabel = prompt.hop == FfiHopKind.jumpHost ? 'Jump Host' : 'Target';
    final cert = prompt.certDetails;

    final reasonColor = _reasonColor(prompt.failureReason, tokens);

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
              color: reasonColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: reasonColor.withValues(alpha: 0.35)),
            ),
            child: ExcludeSemantics(
              child: Icon(
                _isRevoked
                    ? LucideIcons300.shieldX
                    : prompt.failureReason == FfiHostKeyFailureReason.keyChanged
                    ? LucideIcons300.shieldAlert
                    : LucideIcons300.shield,
                size: 16,
                color: reasonColor,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Verify Host Key',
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
            _buildBanner(prompt, tokens),
            const SizedBox(height: 12),
            InstrumentCard(
              radius: 12,
              elevated: false,
              color: tokens.bgSurfaceRaised.withValues(alpha: 0.8),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _kvRow(tokens, 'Host', '${prompt.host}:${prompt.port}'),
                  const SizedBox(height: 6),
                  _kvRow(tokens, 'Algorithm', prompt.keyType),
                  const SizedBox(height: 8),
                  Text(
                    'SHA-256 FINGERPRINT',
                    style: AnywhereTypography.sectionKicker(tokens),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    prompt.fingerprintSha256,
                    style: AnywhereTypography.terminalMono(
                      color: tokens.fgPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (prompt.expectedFingerprints.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      'PREVIOUSLY TRUSTED FINGERPRINT',
                      style: AnywhereTypography.sectionKicker(
                        tokens,
                      ).copyWith(color: tokens.signalDanger),
                    ),
                    const SizedBox(height: 4),
                    for (final fp in prompt.expectedFingerprints)
                      SelectableText(
                        fp,
                        style: AnywhereTypography.terminalMono(
                          color: tokens.signalDanger,
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ],
              ),
            ),
            if (cert != null) ...<Widget>[
              const SizedBox(height: 10),
              InstrumentCard(
                radius: 12,
                elevated: false,
                color: tokens.bgSurfaceRaised.withValues(alpha: 0.8),
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        ExcludeSemantics(
                          child: Icon(
                            LucideIcons300.badgeCheck,
                            size: 15,
                            color: tokens.signalDone,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'OpenSSH Host Certificate',
                          style: AnywhereTypography.cardPrimary(
                            tokens,
                          ).copyWith(fontSize: 13),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _kvRow(tokens, 'Key ID', cert.keyId),
                    const SizedBox(height: 4),
                    _kvRow(tokens, 'Serial', '${cert.serial}'),
                    const SizedBox(height: 4),
                    _kvRow(
                      tokens,
                      'Principals',
                      cert.validPrincipals.isEmpty
                          ? '(any)'
                          : cert.validPrincipals.join(', '),
                    ),
                    const SizedBox(height: 4),
                    _kvRow(tokens, 'CA Fingerprint', cert.caFingerprintSha256),
                    const SizedBox(height: 4),
                    _kvRow(
                      tokens,
                      'Validity',
                      '${_formatUnixTimestamp(cert.validAfter)} → ${_formatUnixTimestamp(cert.validBefore)}',
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const ValueKey<String>('hk-reject'),
          onPressed: _submitting
              ? null
              : () => _resolve(FfiHostKeyDecision.reject),
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            foregroundColor: tokens.signalDanger,
          ),
          child: const Text('Reject'),
        ),
        if (!_isKeyChanged)
          OutlinedButton(
            key: const ValueKey<String>('hk-accept-once'),
            onPressed: (_submitting || _isRevoked)
                ? null
                : () => _resolve(FfiHostKeyDecision.acceptOnce),
            style: instrumentSecondaryButtonStyle(context),
            child: const Text('Accept Once'),
          ),
        FilledButton(
          key: const ValueKey<String>('hk-accept-trust'),
          onPressed: (_submitting || _isRevoked)
              ? null
              : () => _resolve(FfiHostKeyDecision.acceptAndTrust),
          style: _isKeyChanged
              ? instrumentDangerButtonStyle(context)
              : instrumentPrimaryButtonStyle(context),
          child: Text(_isKeyChanged ? 'Replace & Trust Key' : 'Accept & Trust'),
        ),
      ],
    );
  }

  Widget _buildBanner(FfiHostKeyPrompt prompt, AnywhereTokens tokens) {
    return switch (prompt.failureReason) {
      FfiHostKeyFailureReason.unknown => InstrumentCallout(
          icon: LucideIcons300.info,
          title: 'Unknown host key',
          body:
              'Verify this fingerprint out-of-band before trusting the remote Machine.',
          accentColor: tokens.signalDone,
        ),
      FfiHostKeyFailureReason.keyChanged => InstrumentCallout(
          icon: LucideIcons300.shieldAlert,
          title: 'Host key changed — possible MITM warning',
          body:
              'The presented key differs from your saved known_hosts entry. Only proceed if you intentionally rebuilt this host.',
          accentColor: tokens.signalDanger,
        ),
      FfiHostKeyFailureReason.revoked => InstrumentCallout(
          icon: LucideIcons300.shieldX,
          title: 'Host key is revoked',
          body:
              'This key is explicitly revoked in known_hosts. Accepting is disabled for your protection.',
          accentColor: tokens.signalDanger,
        ),
      FfiHostKeyFailureReason.certificateInvalid => InstrumentCallout(
          icon: LucideIcons300.shieldAlert,
          title: 'Host certificate validation failed',
          body:
              'The presented OpenSSH host certificate is expired, untrusted, or does not match the hostname.',
          accentColor: tokens.signalDanger,
        ),
    };
  }

  Color _reasonColor(FfiHostKeyFailureReason reason, AnywhereTokens tokens) {
    return switch (reason) {
      FfiHostKeyFailureReason.unknown => tokens.signalDone,
      FfiHostKeyFailureReason.keyChanged ||
      FfiHostKeyFailureReason.revoked ||
      FfiHostKeyFailureReason.certificateInvalid =>
        tokens.signalDanger,
    };
  }

  Widget _kvRow(AnywhereTokens tokens, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 102,
          child: Text(label, style: AnywhereTypography.microMeta(tokens)),
        ),
        Expanded(
          child: Text(
            value,
            style: AnywhereTypography.terminalMono(
              color: tokens.fgPrimary,
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }
}

String _formatUnixTimestamp(BigInt seconds) {
  final dt = DateTime.fromMillisecondsSinceEpoch(
    seconds.toInt() * 1000,
    isUtc: true,
  );
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final h = dt.hour.toString().padLeft(2, '0');
  final min = dt.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $h:${min}Z';
}
