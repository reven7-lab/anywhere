import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';

/// Host key verification dialog supporting Jump Host / Target hops, CA certificate
/// inspection, key-changed warnings, and strict lockout on revoked keys.
class HostKeyPromptDialog extends StatefulWidget {
  const HostKeyPromptDialog({
    super.key,
    required this.controller,
    required this.prompt,
    this.popOnResolve = true,
  });

  final AnywhereController controller;
  final FfiHostKeyPrompt prompt;
  final bool popOnResolve;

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
    var resolved = false;
    try {
      await widget.controller.resolveHostKeyPrompt(
        widget.prompt.requestId,
        decision,
      );
      resolved = true;
    } finally {
      if (mounted) {
        final nav =
            resolved && widget.popOnResolve ? Navigator.maybeOf(context) : null;
        if (nav != null && nav.canPop()) {
          nav.pop(decision);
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
    final cert = prompt.certDetails;

    final reasonColor = _reasonColor(prompt.failureReason, tokens);

    return AlertDialog(
      backgroundColor: tokens.bgSurfaceRaised,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(tokens),
      title: Row(
        children: <Widget>[
          SettingsBadgeIcon(
            color: reasonColor,
            iconColor: reasonColor,
            icon: _isRevoked
                ? LucideIcons300.shieldX
                : prompt.failureReason == FfiHostKeyFailureReason.keyChanged
                    ? LucideIcons300.shieldAlert
                    : LucideIcons300.shield,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.hostKeyTitle,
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
            _buildBanner(l10n, prompt, tokens),
            const SizedBox(height: 12),
            HerdrGroupCard(
              borderRadius: BorderRadius.circular(12),
              backgroundColor: tokens.bgSurfaceHover,
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _kvRow(
                    tokens,
                    l10n.hostKeyHost,
                    '${prompt.host}:${prompt.port}',
                  ),
                  const SizedBox(height: 6),
                  _kvRow(tokens, l10n.hostKeyAlgorithm, prompt.keyType),
                  const SizedBox(height: 8),
                  Text(
                    l10n.hostKeyFingerprint,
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
                      l10n.hostKeyPreviousFingerprint,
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
              HerdrGroupCard(
                borderRadius: BorderRadius.circular(12),
                backgroundColor: tokens.bgSurfaceHover,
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
                            color: tokens.fgSecondary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            l10n.hostKeyCertificate,
                            style: AnywhereTypography.cardPrimary(
                              tokens,
                            ).copyWith(fontSize: 13),
                          ),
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
                          ? l10n.hostKeyAnyPrincipal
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
          child: Text(l10n.hostKeyReject),
        ),
        if (!_isKeyChanged)
          OutlinedButton(
            key: const ValueKey<String>('hk-accept-once'),
            onPressed: (_submitting || _isRevoked)
                ? null
                : () => _resolve(FfiHostKeyDecision.acceptOnce),
            style: instrumentSecondaryButtonStyle(context),
            child: Text(l10n.hostKeyAcceptOnce),
          ),
        FilledButton(
          key: const ValueKey<String>('hk-accept-trust'),
          onPressed: (_submitting || _isRevoked)
              ? null
              : () => _resolve(FfiHostKeyDecision.acceptAndTrust),
          style: _isKeyChanged
              ? instrumentDangerButtonStyle(context)
              : instrumentPrimaryButtonStyle(context),
          child: Text(
            _isKeyChanged ? l10n.hostKeyReplaceTrust : l10n.hostKeyAcceptTrust,
          ),
        ),
      ],
    );
  }

  Widget _buildBanner(
    AppLocalizations l10n,
    FfiHostKeyPrompt prompt,
    AnywhereTokens tokens,
  ) {
    return switch (prompt.failureReason) {
      FfiHostKeyFailureReason.unknown => InstrumentCallout(
          icon: LucideIcons300.info,
          title: l10n.hostKeyUnknownTitle,
          body: l10n.hostKeyUnknownBody,
          accentColor: tokens.signalNeedsYou,
        ),
      FfiHostKeyFailureReason.keyChanged => InstrumentCallout(
          icon: LucideIcons300.shieldAlert,
          title: l10n.hostKeyChangedTitle,
          body: l10n.hostKeyChangedBody,
          accentColor: tokens.signalDanger,
        ),
      FfiHostKeyFailureReason.revoked => InstrumentCallout(
          icon: LucideIcons300.shieldX,
          title: l10n.hostKeyRevokedTitle,
          body: l10n.hostKeyRevokedBody,
          accentColor: tokens.signalDanger,
        ),
      FfiHostKeyFailureReason.certificateInvalid => InstrumentCallout(
          icon: LucideIcons300.shieldAlert,
          title: l10n.hostKeyCertInvalidTitle,
          body: l10n.hostKeyCertInvalidBody,
          accentColor: tokens.signalDanger,
        ),
    };
  }

  Color _reasonColor(FfiHostKeyFailureReason reason, AnywhereTokens tokens) {
    return switch (reason) {
      FfiHostKeyFailureReason.unknown => tokens.signalNeedsYou,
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
          width: 80,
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

// Dart DateTime supports up to +/- 8.64e15 ms (~275,760 years). OpenSSH uses
// u64::MAX (18446744073709551615) for "forever" certificates.
final BigInt _kMaxSafeUnixSeconds = BigInt.from(8640000000000);

String _formatUnixTimestamp(BigInt seconds) {
  if (seconds < BigInt.zero || seconds > _kMaxSafeUnixSeconds) {
    return 'forever';
  }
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
