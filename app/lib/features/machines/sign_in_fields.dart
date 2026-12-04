import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';

/// `algorithm` stored in the metadata of an SSH Credential that holds a
/// saved login password instead of a key.
const String kPasswordCredentialAlgorithm = 'password';

bool isPasswordCredential(FfiSshCredentialMetaRecord meta) =>
    meta.algorithm == kPasswordCredentialAlgorithm;

/// `user@host`, plus `:port` when it is not 22.
String passwordCredentialLabel(String user, String host, int port) =>
    port == 22 ? '$user@$host' : '$user@$host:$port';

enum SignInMethod { password, key, ask }

/// How a Machine or Jump Host signs in, as edited in its form.
class SignInChoice {
  SignInChoice({
    required String? boundSlotId,
    required List<FfiSshCredentialMetaRecord> credentials,
    required bool isNew,
  }) {
    final bound = credentials.where((c) => c.slotId == boundSlotId).firstOrNull;
    if (bound == null) {
      method = isNew ? SignInMethod.password : SignInMethod.ask;
    } else if (isPasswordCredential(bound)) {
      method = SignInMethod.password;
      savedPasswordSlot = bound.slotId;
    } else {
      method = SignInMethod.key;
      keySlotId = bound.slotId;
    }
  }

  late SignInMethod method;
  String? keySlotId;

  /// The password credential already bound, kept when the field is left blank.
  String? savedPasswordSlot;
  final TextEditingController password = TextEditingController();
  bool obscure = true;

  void dispose() {
    password.clear();
    password.dispose();
  }

  /// Stores a newly typed password and returns the credential slot to bind.
  /// Call [cleanupSupersededPassword] AFTER the owning profile/jump-host record
  /// has been persisted so a failed save never destroys the previous password.
  Future<String?> save(
    AnywhereController controller, {
    required String label,
  }) async {
    switch (method) {
      case SignInMethod.ask:
        return null;
      case SignInMethod.key:
        return keySlotId;
      case SignInMethod.password:
        if (password.text.isEmpty) return savedPasswordSlot;
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final slot = savedPasswordSlot ?? 'cred-$nowMs';
        await controller.platform.credentialVault.writeSecret(
          slot,
          CredentialSecretPayload.password(password.text),
        );
        await controller.client.upsertCredentialMeta(
          record: FfiSshCredentialMetaRecord(
            slotId: slot,
            label: label,
            algorithm: kPasswordCredentialAlgorithm,
            fingerprintSha256: '',
            publicKeyOpenssh: '',
            certPrincipals: const <String>[],
            createdMs: BigInt.from(nowMs),
          ),
        );
        return slot;
    }
  }

  /// Removes a previously bound password slot once the owning profile/jump-host
  /// has been saved with a non-password sign-in method.
  Future<void> cleanupSupersededPassword(AnywhereController controller) async {
    final previous = savedPasswordSlot;
    if (method != SignInMethod.password && previous != null) {
      await controller.platform.credentialVault.deleteSecret(previous);
      await controller.client.deleteCredentialMeta(slotId: previous);
      savedPasswordSlot = null;
    }
  }
}

/// The `Sign in with  Password | Key | Ask each time` control and the field
/// for the chosen method.
class SignInFields extends StatelessWidget {
  const SignInFields({
    super.key,
    required this.choice,
    required this.credentials,
    required this.onChanged,
    this.keyPickerKey,
  });

  final SignInChoice choice;
  final List<FfiSshCredentialMetaRecord> credentials;

  /// Called after [choice] was changed in place, to rebuild the form.
  final VoidCallback onChanged;
  final Key? keyPickerKey;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final l10n = context.l10n;
    final keys = credentials.where((c) => !isPasswordCredential(c)).toList();

    final Widget field = switch (choice.method) {
      SignInMethod.password => TextFormField(
        key: const ValueKey<String>('auth-password-field'),
        controller: choice.password,
        obscureText: choice.obscure,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.visiblePassword,
        decoration: instrumentInputDecoration(
          tokens,
          labelText: l10n.signInPassword,
          hintText: choice.savedPasswordSlot != null
              ? l10n.signInPasswordSaved
              : null,
          helperText: l10n.signInPasswordHelper,
          suffixIcon: IconButton(
            tooltip: choice.obscure
                ? l10n.signInShowPassword
                : l10n.signInHidePassword,
            icon: Icon(
              choice.obscure ? LucideIcons300.eye : LucideIcons300.eyeOff,
              size: 18,
              color: tokens.fgMuted,
            ),
            onPressed: () {
              choice.obscure = !choice.obscure;
              onChanged();
            },
          ),
        ),
        validator: (String? v) =>
            (v == null || v.isEmpty) && choice.savedPasswordSlot == null
            ? l10n.signInPasswordRequired
            : null,
      ),
      SignInMethod.key when keys.isEmpty => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          l10n.signInNoKeys,
          style: AnywhereTypography.caption(tokens),
        ),
      ),
      SignInMethod.key => DropdownButtonFormField<String>(
        key: keyPickerKey,
        isExpanded: true,
        icon: Icon(
          LucideIcons300.chevronDown,
          size: 18,
          color: tokens.fgMuted,
        ),
        initialValue: keys.any((c) => c.slotId == choice.keySlotId)
            ? choice.keySlotId
            : null,
        dropdownColor: tokens.bgSurfaceRaised,
        decoration: instrumentInputDecoration(
          tokens,
          labelText: l10n.signInKey,
        ),
        items: <DropdownMenuItem<String>>[
          for (final cred in keys)
            DropdownMenuItem<String>(
              value: cred.slotId,
              child: Text(
                cred.label,
                style: AnywhereTypography.cardPrimary(tokens),
              ),
            ),
        ],
        onChanged: (String? v) {
          choice.keySlotId = v;
          onChanged();
        },
        validator: (String? v) => v == null ? l10n.signInKeyRequired : null,
      ),
      SignInMethod.ask => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          l10n.signInAskHelper,
          style: AnywhereTypography.caption(tokens),
        ),
      ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          label: l10n.signInMethod,
          child: InstrumentSegmentedControl<SignInMethod>(
            selected: choice.method,
            onChanged: (SignInMethod next) {
              choice.method = next;
              onChanged();
            },
            segments: <InstrumentSegment<SignInMethod>>[
              InstrumentSegment<SignInMethod>(
                key: const ValueKey<String>('auth-method-password'),
                value: SignInMethod.password,
                label: l10n.signInPassword,
              ),
              InstrumentSegment<SignInMethod>(
                key: const ValueKey<String>('auth-method-key'),
                value: SignInMethod.key,
                label: l10n.signInKey,
              ),
              InstrumentSegment<SignInMethod>(
                key: const ValueKey<String>('auth-method-ask'),
                value: SignInMethod.ask,
                label: l10n.signInAsk,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        field,
      ],
    );
  }
}
