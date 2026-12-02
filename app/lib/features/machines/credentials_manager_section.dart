import 'dart:convert';

import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import '../settings/instrument_chrome.dart';

/// SSH Credentials & OpenSSH CA Certificates manager backed by platform `CredentialVault`.
class CredentialsManagerSection extends StatefulWidget {
  const CredentialsManagerSection({
    super.key,
    required this.controller,
    required this.credentials,
    required this.onChanged,
  });

  final AnywhereController controller;
  final List<FfiSshCredentialMetaRecord> credentials;
  final Future<void> Function() onChanged;

  @override
  State<CredentialsManagerSection> createState() =>
      _CredentialsManagerSectionState();
}

class _CredentialsManagerSectionState extends State<CredentialsManagerSection> {
  String? _feedback;
  String? _error;

  Future<void> _openKeygenDialog() async {
    final biometricSupported =
        await widget.controller.platform.credentialVault.isBiometricAvailable();
    if (!mounted) return;
    final generated = await showDialog<FfiGeneratedKeyPair>(
      context: context,
      builder: (BuildContext dialogContext) => _KeygenDialog(
        controller: widget.controller,
        biometricAvailable: biometricSupported,
      ),
    );
    if (generated != null && mounted) {
      await widget.onChanged();
      if (!mounted) return;
      await _showPublicKeyDialog(generated);
    }
  }

  Future<void> _showPublicKeyDialog(FfiGeneratedKeyPair kp) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        final tokens = AnywhereTokens.of(dialogContext);
        return AlertDialog(
          backgroundColor: tokens.bgSurface,
          title: Row(
            children: <Widget>[
              ExcludeSemantics(
                child: Icon(
                  LucideIcons300.keyRound,
                  size: 18,
                  color: tokens.signalPositive,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Key Generated',
                  style: AnywhereTypography.cardPrimary(tokens),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Private key is stored strictly inside the platform CredentialVault.',
                  style: AnywhereTypography.cardSecondary(tokens),
                ),
                const SizedBox(height: 10),
                Text(
                  'SHA-256 FINGERPRINT',
                  style: AnywhereTypography.sectionKicker(tokens),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  kp.fingerprintSha256,
                  style: AnywhereTypography.terminalMono(
                    color: tokens.fgPrimary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'PUBLIC KEY (OPENSSH)',
                  style: AnywhereTypography.sectionKicker(tokens),
                ),
                const SizedBox(height: 4),
                InstrumentCard(
                  color: tokens.bgSurfaceRaised,
                  padding: const EdgeInsets.all(10),
                  child: SelectableText(
                    kp.publicKeyOpenssh,
                    style: AnywhereTypography.terminalMono(
                      color: tokens.fgPrimary,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              child: const Text('Done'),
            ),
            FilledButton.icon(
              key: const ValueKey<String>('keygen-copy-pub'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: tokens.signalDone,
                foregroundColor: tokens.bgCanvas,
              ),
              onPressed: () async {
                await widget.controller.platform.mediaAndClipboard
                    .writeClipboardText(kp.publicKeyOpenssh);
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
              icon: const Icon(LucideIcons300.copy, size: 15),
              label: const Text('Copy Public Key'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openImportKeyDialog() async {
    final biometricSupported =
        await widget.controller.platform.credentialVault.isBiometricAvailable();
    if (!mounted) return;
    final imported = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => _ImportCredentialDialog(
        controller: widget.controller,
        biometricAvailable: biometricSupported,
      ),
    );
    if (imported == true && mounted) {
      setState(() {
        _feedback = 'Imported SSH credential into CredentialVault.';
        _error = null;
      });
      await widget.onChanged();
    }
  }

  String _buildSshCopyIdCommand(FfiSshCredentialMetaRecord meta) {
    final escapedPub = meta.publicKeyOpenssh.trim().replaceAll("'", "'\\''");
    return "mkdir -p ~/.ssh && chmod 700 ~/.ssh && printf '%s\\n' '$escapedPub' >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys";
  }

  Future<void> _openReplaceCertDialog(FfiSshCredentialMetaRecord meta) async {
    final replaced = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => _ReplaceCertificateDialog(
        controller: widget.controller,
        meta: meta,
      ),
    );
    if (replaced == true && mounted) {
      final reconnectedCount = await _reconnectAuthPausedForSlot(meta.slotId);
      if (!mounted) return;
      setState(() {
        _feedback = reconnectedCount > 0
            ? 'Replaced OpenSSH CA certificate in-place and reconnecting $reconnectedCount paused Machine${reconnectedCount == 1 ? '' : 's'}.'
            : 'Replaced OpenSSH CA certificate in-place (private key untouched).';
        _error = null;
      });
      await widget.onChanged();
    }
  }

  Future<int> _reconnectAuthPausedForSlot(String slotId) async {
    final snapshot = widget.controller.snapshot;
    if (snapshot == null) return 0;
    final authPausedIds = snapshot.machines
        .where((m) => m.state == FfiMachineConnectionState.authPaused)
        .map((m) => m.machineId)
        .toSet();
    if (authPausedIds.isEmpty) return 0;

    final profiles = await widget.controller.client.listSshProfiles();
    final jumps = await widget.controller.client.listJumpHosts();
    final matchingJumpIds = jumps
        .where((j) => j.credentialSlotId == slotId)
        .map((j) => j.id)
        .toSet();

    var triggered = 0;
    for (final profile in profiles) {
      if (!authPausedIds.contains(profile.id)) continue;
      final usesSlot = profile.credentialSlotId == slotId ||
          (profile.jumpHostId != null &&
              matchingJumpIds.contains(profile.jumpHostId));
      if (!usesSlot) continue;
      try {
        await widget.controller.connectMachineWithVault(profile.id);
        triggered++;
      } catch (_) {
        // Leave machine diagnostics updated by connectMachineWithVault.
      }
    }
    return triggered;
  }

  Future<void> _inspectCertificate(FfiSshCredentialMetaRecord meta) async {
    try {
      final secret = await widget.controller.platform.credentialVault
          .readSecret(meta.slotId, biometricPromptTitle: 'Inspect certificate');
      final certText = secret?.certificateOpenssh;
      if (certText == null || certText.trim().isEmpty) {
        if (mounted) {
          setState(
            () => _error = 'No OpenSSH CA certificate attached to ${meta.label}.',
          );
        }
        return;
      }
      final info = await widget.controller.client.inspectSshCertificate(
        certOpenssh: certText,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (BuildContext dialogContext) {
          final tokens = AnywhereTokens.of(dialogContext);
          return AlertDialog(
            backgroundColor: tokens.bgSurface,
            title: Text(
              'OpenSSH CA Certificate',
              style: AnywhereTypography.cardPrimary(tokens),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _certDetailLine(tokens, 'Key ID', info.keyId),
                  _certDetailLine(tokens, 'Serial', '${info.serial}'),
                  _certDetailLine(tokens, 'Algorithm', info.algorithm),
                  _certDetailLine(
                    tokens,
                    'Principals',
                    info.validPrincipals.join(', '),
                  ),
                  _certDetailLine(
                    tokens,
                    'CA Fingerprint',
                    info.caFingerprintSha256,
                  ),
                  _certDetailLine(
                    tokens,
                    'Validity',
                    '${_fmtEpoch(info.validAfter)} → ${_fmtEpoch(info.validBefore)}',
                  ),
                  if (info.remainingSeconds != null)
                    _certDetailLine(
                      tokens,
                      'Remaining TTL',
                      _fmtDuration(info.remainingSeconds!.toInt()),
                    ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                child: const Text('Close'),
              ),
            ],
          );
        },
      );
    } catch (err) {
      if (mounted) setState(() => _error = '$err');
    }
  }

  Future<void> _deleteCredential(FfiSshCredentialMetaRecord meta) async {
    await widget.controller.platform.credentialVault.deleteSecret(meta.slotId);
    await widget.controller.client.deleteCredentialMeta(slotId: meta.slotId);
    if (mounted) {
      setState(() => _feedback = 'Deleted credential ${meta.label}.');
    }
    await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final gutter = instrumentGutter(context);

    return ListView(
      padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 32),
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            FilledButton.icon(
              key: const ValueKey<String>('cred-keygen-btn'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: tokens.signalDone,
                foregroundColor: tokens.bgCanvas,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _openKeygenDialog,
              icon: const Icon(LucideIcons300.keyRound, size: 16),
              label: const Text('Generate Keypair'),
            ),
            OutlinedButton.icon(
              key: const ValueKey<String>('cred-import-btn'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: tokens.fgPrimary,
                side: BorderSide(color: tokens.borderHairline),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _openImportKeyDialog,
              icon: const Icon(LucideIcons300.upload, size: 16),
              label: const Text('Import Key / Cert'),
            ),
          ],
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 12),
          InstrumentCallout(
            icon: LucideIcons300.triangleAlert,
            title: 'Credential error',
            body: _error,
            accentColor: tokens.signalDanger,
          ),
        ],
        if (_feedback != null) ...<Widget>[
          const SizedBox(height: 12),
          InstrumentCallout(
            icon: LucideIcons300.check,
            title: _feedback!,
            accentColor: tokens.signalPositive,
          ),
        ],
        InstrumentSectionKicker(
          'Vault Credentials & CA Certificates',
          trailing: Text(
            '${widget.credentials.length}',
            style: AnywhereTypography.microMeta(tokens),
          ),
        ),
        if (widget.credentials.isEmpty)
          InstrumentCard(
            padding: const EdgeInsets.all(14),
            child: Text(
              'No SSH credentials stored yet. Generate an Ed25519 keypair or import an existing key and OpenSSH CA certificate.',
              style: AnywhereTypography.cardSecondary(tokens),
            ),
          )
        else
          ...widget.credentials.map(
            (meta) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildCredentialCard(meta, tokens),
            ),
          ),
      ],
    );
  }

  Widget _buildCredentialCard(
    FfiSshCredentialMetaRecord meta,
    AnywhereTokens tokens,
  ) {
    final hasCert = meta.certKeyId != null && meta.certKeyId!.isNotEmpty;
    final expiry = _evaluateCertExpiry(
      validAfter: meta.certValidAfter,
      validBefore: meta.certValidBefore,
      tokens: tokens,
    );

    return InstrumentCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              ExcludeSemantics(
                child: Icon(
                  LucideIcons300.key,
                  size: 16,
                  color: tokens.signalDone,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  meta.label,
                  style: AnywhereTypography.cardPrimary(tokens),
                ),
              ),
              InstrumentBadge(
                label: meta.algorithm,
                foreground: tokens.fgSecondary,
                background: tokens.bgSurfaceRaised,
              ),
              if (hasCert && expiry != null) ...<Widget>[
                const SizedBox(width: 6),
                InstrumentBadge(
                  icon: LucideIcons300.clock,
                  label: expiry.label,
                  foreground: expiry.color,
                  background: expiry.color.withValues(alpha: 0.14),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            meta.fingerprintSha256,
            style: AnywhereTypography.terminalMono(
              color: tokens.fgMuted,
              fontSize: 11.5,
            ),
          ),
          if (hasCert) ...<Widget>[
            const SizedBox(height: 8),
            InstrumentCard(
              color: tokens.bgSurfaceRaised,
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _certDetailLine(tokens, 'CA Cert Key ID', meta.certKeyId!),
                  if (meta.certPrincipals.isNotEmpty)
                    _certDetailLine(
                      tokens,
                      'Principals',
                      meta.certPrincipals.join(', '),
                    ),
                  if (meta.certCaFingerprint != null)
                    _certDetailLine(
                      tokens,
                      'CA Fingerprint',
                      meta.certCaFingerprint!,
                    ),
                  if (meta.certValidAfter != null &&
                      meta.certValidBefore != null)
                    _certDetailLine(
                      tokens,
                      'Validity Window',
                      '${_fmtEpoch(meta.certValidAfter!)} → ${_fmtEpoch(meta.certValidBefore!)}',
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              OutlinedButton.icon(
                key: ValueKey<String>('cred-copy-pub-${meta.slotId}'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: tokens.fgPrimary,
                  side: BorderSide(color: tokens.borderHairline),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () async {
                  await widget.controller.platform.mediaAndClipboard
                      .writeClipboardText(meta.publicKeyOpenssh);
                  if (mounted) {
                    setState(
                      () => _feedback = 'Copied public key for ${meta.label}.',
                    );
                  }
                },
                icon: const Icon(LucideIcons300.copy, size: 15),
                label: const Text('Copy Public Key'),
              ),
              OutlinedButton.icon(
                key: ValueKey<String>('cred-copy-ssh-copy-id-${meta.slotId}'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: tokens.fgPrimary,
                  side: BorderSide(color: tokens.borderHairline),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () async {
                  await widget.controller.platform.mediaAndClipboard
                      .writeClipboardText(_buildSshCopyIdCommand(meta));
                  if (mounted) {
                    setState(
                      () => _feedback =
                          'Copied ssh-copy-id / authorized_keys command for ${meta.label}.',
                    );
                  }
                },
                icon: const Icon(LucideIcons300.terminal, size: 15),
                label: const Text('Copy ssh-copy-id'),
              ),
              OutlinedButton.icon(
                key: ValueKey<String>('cred-replace-cert-${meta.slotId}'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: tokens.signalDone,
                  side: BorderSide(
                    color: tokens.signalDone.withValues(alpha: 0.45),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => _openReplaceCertDialog(meta),
                icon: const Icon(LucideIcons300.badgeCheck, size: 15),
                label: Text(hasCert ? 'Replace CA Cert' : 'Attach CA Cert'),
              ),
              if (hasCert)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: tokens.fgSecondary,
                    side: BorderSide(color: tokens.borderHairline),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () => _inspectCertificate(meta),
                  icon: const Icon(LucideIcons300.info, size: 15),
                  label: const Text('Inspect Cert'),
                ),
              InstrumentIconButton(
                key: ValueKey<String>('cred-delete-${meta.slotId}'),
                icon: LucideIcons300.trash2,
                tooltip: 'Delete credential',
                color: tokens.signalDanger,
                onPressed: () => _deleteCredential(meta),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _certDetailLine(AnywhereTokens tokens, String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 108,
            child: Text(k, style: AnywhereTypography.microMeta(tokens)),
          ),
          Expanded(
            child: Text(
              v,
              style: AnywhereTypography.terminalMono(
                color: tokens.fgPrimary,
                fontSize: 11.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

({String label, Color color})? _evaluateCertExpiry({
  required BigInt? validAfter,
  required BigInt? validBefore,
  required AnywhereTokens tokens,
}) {
  if (validBefore == null) return null;
  final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final beforeSec = validBefore.toInt();
  final afterSec = validAfter?.toInt() ?? 0;
  if (nowSec < afterSec) {
    return (label: 'Not Yet Valid', color: tokens.signalNeedsYou);
  }
  final remaining = beforeSec - nowSec;
  if (remaining <= 0) {
    return (label: 'Expired', color: tokens.signalDanger);
  }
  if (remaining < 86400) {
    return (
      label: 'Expiring ${_fmtDuration(remaining)}',
      color: tokens.signalNeedsYou,
    );
  }
  return (label: 'Valid', color: tokens.signalPositive);
}

String _fmtEpoch(BigInt seconds) {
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

String _fmtDuration(int seconds) {
  if (seconds < 60) return '${seconds}s';
  if (seconds < 3600) return '${seconds ~/ 60}m';
  if (seconds < 86400) return '${seconds ~/ 3600}h';
  return '${seconds ~/ 86400}d';
}

class _KeygenDialog extends StatefulWidget {
  const _KeygenDialog({
    required this.controller,
    required this.biometricAvailable,
  });

  final AnywhereController controller;
  final bool biometricAvailable;

  @override
  State<_KeygenDialog> createState() => _KeygenDialogState();
}

class _KeygenDialogState extends State<_KeygenDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _labelCtrl = TextEditingController();
  final TextEditingController _commentCtrl = TextEditingController();
  final TextEditingController _passphraseCtrl = TextEditingController();
  FfiKeyAlgorithm _algorithm = FfiKeyAlgorithm.ed25519;
  bool _requireBiometric = false;
  bool _working = false;
  String? _error;

  @override
  void dispose() {
    _labelCtrl.dispose();
    _commentCtrl.dispose();
    _passphraseCtrl.clear();
    _passphraseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return AlertDialog(
      backgroundColor: tokens.bgSurface,
      title: Text(
        'Generate SSH Keypair',
        style: AnywhereTypography.cardPrimary(tokens),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_error != null) ...<Widget>[
                InstrumentCallout(
                  icon: LucideIcons300.triangleAlert,
                  title: 'Keygen failed',
                  body: _error,
                  accentColor: tokens.signalDanger,
                ),
                const SizedBox(height: 10),
              ],
              SegmentedButton<FfiKeyAlgorithm>(
                showSelectedIcon: false,
                segments: const <ButtonSegment<FfiKeyAlgorithm>>[
                  ButtonSegment<FfiKeyAlgorithm>(
                    value: FfiKeyAlgorithm.ed25519,
                    label: Text('Ed25519'),
                  ),
                  ButtonSegment<FfiKeyAlgorithm>(
                    value: FfiKeyAlgorithm.ecdsaP256,
                    label: Text('ECDSA P-256'),
                  ),
                ],
                selected: <FfiKeyAlgorithm>{_algorithm},
                onSelectionChanged: (Set<FfiKeyAlgorithm> next) =>
                    setState(() => _algorithm = next.first),
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('keygen-label-field'),
                controller: _labelCtrl,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Credential Label',
                  hintText: 'e.g. phone-ed25519',
                ),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'Label required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('keygen-comment-field'),
                controller: _commentCtrl,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Key Comment',
                  hintText: 'user@device',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('keygen-passphrase-field'),
                controller: _passphraseCtrl,
                obscureText: true,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Passphrase (optional)',
                ),
              ),
              if (widget.biometricAvailable) ...<Widget>[
                const SizedBox(height: 8),
                SwitchListTile(
                  value: _requireBiometric,
                  onChanged: (bool v) => setState(() => _requireBiometric = v),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Require Biometric Unlock',
                    style: AnywhereTypography.cardPrimary(
                      tokens,
                    ).copyWith(fontSize: 13.5),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _working ? null : () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('keygen-submit-btn'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: tokens.signalDone,
            foregroundColor: tokens.bgCanvas,
          ),
          onPressed: _working
              ? null
              : () async {
                  if (_formKey.currentState?.validate() != true) return;
                  setState(() {
                    _working = true;
                    _error = null;
                  });
                  try {
                    final nowMs = DateTime.now().millisecondsSinceEpoch;
                    final slotId = 'cred-$nowMs';
                    final passphrase = _passphraseCtrl.text.isEmpty
                        ? null
                        : _passphraseCtrl.text;
                    final kp = await widget.controller.client.generateSshKeypair(
                      algorithm: _algorithm,
                      comment: _commentCtrl.text.trim(),
                      passphrase: passphrase,
                    );
                    await widget.controller.platform.credentialVault.writeSecret(
                      slotId,
                      CredentialSecretPayload(
                        privateKeyPem: kp.privateKeyPem,
                        passphrase: passphrase,
                      ),
                      requireBiometric: _requireBiometric,
                    );
                    await widget.controller.client.upsertCredentialMeta(
                      record: FfiSshCredentialMetaRecord(
                        slotId: slotId,
                        label: _labelCtrl.text.trim(),
                        algorithm: _algorithm.name,
                        fingerprintSha256: kp.fingerprintSha256,
                        publicKeyOpenssh: kp.publicKeyOpenssh,
                        certPrincipals: const <String>[],
                        createdMs: BigInt.from(nowMs),
                      ),
                    );
                    if (context.mounted) {
                      Navigator.of(context).pop(kp);
                    }
                  } catch (err) {
                    if (!mounted) return;
                    setState(() {
                      _working = false;
                      _error = '$err';
                    });
                  }
                },
          child: Text(_working ? 'Generating...' : 'Generate'),
        ),
      ],
    );
  }
}

class _ImportCredentialDialog extends StatefulWidget {
  const _ImportCredentialDialog({
    required this.controller,
    required this.biometricAvailable,
  });

  final AnywhereController controller;
  final bool biometricAvailable;

  @override
  State<_ImportCredentialDialog> createState() =>
      _ImportCredentialDialogState();
}

class _ImportCredentialDialogState extends State<_ImportCredentialDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _labelCtrl = TextEditingController();
  final TextEditingController _privateKeyCtrl = TextEditingController();
  final TextEditingController _passphraseCtrl = TextEditingController();
  final TextEditingController _certCtrl = TextEditingController();
  bool _requireBiometric = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _labelCtrl.dispose();
    _privateKeyCtrl.clear();
    _privateKeyCtrl.dispose();
    _passphraseCtrl.clear();
    _passphraseCtrl.dispose();
    _certCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFileInto(TextEditingController target) async {
    final picked =
        await widget.controller.platform.mediaAndClipboard.pickDocument();
    if (picked == null) return;
    target.text = utf8.decode(picked.bytes, allowMalformed: true);
    if (_labelCtrl.text.trim().isEmpty) {
      _labelCtrl.text = picked.filename;
    }
    setState(() {});
  }

  Future<void> _pasteClipboardInto(TextEditingController target) async {
    final text =
        await widget.controller.platform.mediaAndClipboard.readClipboardText();
    if (text != null && text.isNotEmpty) {
      target.text = text;
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return AlertDialog(
      backgroundColor: tokens.bgSurface,
      title: Text(
        'Import SSH Key / CA Cert',
        style: AnywhereTypography.cardPrimary(tokens),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_error != null) ...<Widget>[
                InstrumentCallout(
                  icon: LucideIcons300.triangleAlert,
                  title: 'Import failed',
                  body: _error,
                  accentColor: tokens.signalDanger,
                ),
                const SizedBox(height: 10),
              ],
              TextFormField(
                controller: _labelCtrl,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Credential Label',
                  hintText: 'e.g. corp-id-ed25519',
                ),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'Label required' : null,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: () => _pickFileInto(_privateKeyCtrl),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(LucideIcons300.folderOpen, size: 15),
                    label: const Text('Pick Key File'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _pasteClipboardInto(_privateKeyCtrl),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(LucideIcons300.copy, size: 15),
                    label: const Text('Paste Clipboard'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _privateKeyCtrl,
                maxLines: 4,
                style: AnywhereTypography.terminalMono(
                  color: tokens.fgPrimary,
                  fontSize: 11.5,
                ),
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Private Key PEM / QR Payload',
                  hintText: '-----BEGIN OPENSSH PRIVATE KEY-----',
                ),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'Private key required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _passphraseCtrl,
                obscureText: true,
                decoration: instrumentInputDecoration(
                  tokens,
                  labelText: 'Passphrase (optional)',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'OPENSSH CA CERTIFICATE (OPTIONAL)',
                      style: AnywhereTypography.sectionKicker(tokens),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _pickFileInto(_certCtrl),
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    child: const Text('Pick Cert'),
                  ),
                ],
              ),
              TextFormField(
                controller: _certCtrl,
                maxLines: 3,
                style: AnywhereTypography.terminalMono(
                  color: tokens.fgPrimary,
                  fontSize: 11.5,
                ),
                decoration: instrumentInputDecoration(
                  tokens,
                  hintText: 'ssh-ed25519-cert-v01@openssh.com ...',
                ),
              ),
              if (widget.biometricAvailable)
                SwitchListTile(
                  value: _requireBiometric,
                  onChanged: (bool v) => setState(() => _requireBiometric = v),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Require Biometric Unlock',
                    style: AnywhereTypography.cardPrimary(
                      tokens,
                    ).copyWith(fontSize: 13.5),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: tokens.signalDone,
            foregroundColor: tokens.bgCanvas,
          ),
          onPressed: _saving
              ? null
              : () async {
                  if (_formKey.currentState?.validate() != true) return;
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  try {
                    final keyPem = _privateKeyCtrl.text.trim();
                    final passphrase = _passphraseCtrl.text.isEmpty
                        ? null
                        : _passphraseCtrl.text;
                    final certPem = _certCtrl.text.trim();
                    FfiCertificateInfo? certInfo;
                    if (certPem.isNotEmpty) {
                      certInfo = await widget.controller.client
                          .verifyCertificateMatchesKey(
                        certOpenssh: certPem,
                        privateKeyPem: keyPem,
                        passphrase: passphrase,
                      );
                    }
                    final nowMs = DateTime.now().millisecondsSinceEpoch;
                    final slotId = 'cred-$nowMs';
                    await widget.controller.platform.credentialVault.writeSecret(
                      slotId,
                      CredentialSecretPayload(
                        privateKeyPem: keyPem,
                        passphrase: passphrase,
                        certificateOpenssh: certPem.isEmpty ? null : certPem,
                      ),
                      requireBiometric: _requireBiometric,
                    );
                    await widget.controller.client.upsertCredentialMeta(
                      record: FfiSshCredentialMetaRecord(
                        slotId: slotId,
                        label: _labelCtrl.text.trim(),
                        algorithm: certInfo?.algorithm ?? 'openssh',
                        fingerprintSha256:
                            certInfo?.publicKeyFingerprintSha256 ?? 'imported',
                        publicKeyOpenssh: certPem.isNotEmpty ? certPem : 'imported',
                        certKeyId: certInfo?.keyId,
                        certPrincipals:
                            certInfo?.validPrincipals ?? const <String>[],
                        certValidAfter: certInfo?.validAfter,
                        certValidBefore: certInfo?.validBefore,
                        certCaFingerprint: certInfo?.caFingerprintSha256,
                        createdMs: BigInt.from(nowMs),
                      ),
                    );
                    if (context.mounted) {
                      Navigator.of(context).pop(true);
                    }
                  } catch (err) {
                    if (!mounted) return;
                    setState(() {
                      _saving = false;
                      _error = '$err';
                    });
                  }
                },
          child: Text(_saving ? 'Importing...' : 'Save to Vault'),
        ),
      ],
    );
  }
}

class _ReplaceCertificateDialog extends StatefulWidget {
  const _ReplaceCertificateDialog({
    required this.controller,
    required this.meta,
  });

  final AnywhereController controller;
  final FfiSshCredentialMetaRecord meta;

  @override
  State<_ReplaceCertificateDialog> createState() =>
      _ReplaceCertificateDialogState();
}

class _ReplaceCertificateDialogState extends State<_ReplaceCertificateDialog> {
  final TextEditingController _certCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _certCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return AlertDialog(
      backgroundColor: tokens.bgSurface,
      title: Text(
        'Replace OpenSSH CA Certificate',
        style: AnywhereTypography.cardPrimary(tokens),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Updates only the short-lived CA certificate for "${widget.meta.label}" while keeping the existing private key untouched.',
              style: AnywhereTypography.cardSecondary(tokens),
            ),
            const SizedBox(height: 10),
            if (_error != null) ...<Widget>[
              InstrumentCallout(
                icon: LucideIcons300.triangleAlert,
                title: 'Certificate rejected',
                body: _error,
                accentColor: tokens.signalDanger,
              ),
              const SizedBox(height: 10),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: () async {
                    final doc = await widget
                        .controller.platform.mediaAndClipboard
                        .pickDocument();
                    if (doc != null) {
                      _certCtrl.text =
                          utf8.decode(doc.bytes, allowMalformed: true);
                      setState(() {});
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  icon: const Icon(LucideIcons300.folderOpen, size: 15),
                  label: const Text('Pick Cert File'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final clip = await widget
                        .controller.platform.mediaAndClipboard
                        .readClipboardText();
                    if (clip != null && clip.isNotEmpty) {
                      _certCtrl.text = clip;
                      setState(() {});
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  icon: const Icon(LucideIcons300.copy, size: 15),
                  label: const Text('Paste'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey<String>('replace-cert-pem-field'),
              controller: _certCtrl,
              maxLines: 4,
              style: AnywhereTypography.terminalMono(
                color: tokens.fgPrimary,
                fontSize: 11.5,
              ),
              decoration: instrumentInputDecoration(
                tokens,
                labelText: 'New OpenSSH CA Certificate',
                hintText: 'ssh-ed25519-cert-v01@openssh.com ...',
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('replace-cert-submit'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: tokens.signalDone,
            foregroundColor: tokens.bgCanvas,
          ),
          onPressed: _saving
              ? null
              : () async {
                  final newCert = _certCtrl.text.trim();
                  if (newCert.isEmpty) {
                    setState(() => _error = 'Paste or pick a certificate first.');
                    return;
                  }
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  try {
                    final existing = await widget
                        .controller.platform.credentialVault
                        .readSecret(
                      widget.meta.slotId,
                      biometricPromptTitle: 'Verify key for certificate update',
                    );
                    if (existing == null) {
                      throw StateError(
                        'Private key for ${widget.meta.label} was not found in CredentialVault.',
                      );
                    }
                    final info = await widget.controller.client
                        .verifyCertificateMatchesKey(
                      certOpenssh: newCert,
                      privateKeyPem: existing.privateKeyPem,
                      passphrase: existing.passphrase,
                    );
                    await widget.controller.platform.credentialVault.writeSecret(
                      widget.meta.slotId,
                      CredentialSecretPayload(
                        privateKeyPem: existing.privateKeyPem,
                        passphrase: existing.passphrase,
                        certificateOpenssh: newCert,
                      ),
                    );
                    await widget.controller.client.upsertCredentialMeta(
                      record: FfiSshCredentialMetaRecord(
                        slotId: widget.meta.slotId,
                        label: widget.meta.label,
                        algorithm: widget.meta.algorithm,
                        fingerprintSha256: widget.meta.fingerprintSha256,
                        publicKeyOpenssh: widget.meta.publicKeyOpenssh,
                        certKeyId: info.keyId,
                        certPrincipals: info.validPrincipals,
                        certValidAfter: info.validAfter,
                        certValidBefore: info.validBefore,
                        certCaFingerprint: info.caFingerprintSha256,
                        createdMs: widget.meta.createdMs,
                      ),
                    );
                    if (context.mounted) {
                      Navigator.of(context).pop(true);
                    }
                  } catch (err) {
                    if (!mounted) return;
                    setState(() {
                      _saving = false;
                      _error = '$err';
                    });
                  }
                },
          child: Text(_saving ? 'Updating...' : 'Replace Certificate'),
        ),
      ],
    );
  }
}
