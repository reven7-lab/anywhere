# Release Security, Supply-Chain, Telemetry & Backdoor Gate

Every release MUST pass this gate **before** tagging, building final release APKs, or publishing artifacts to GitHub / Gitea.

## Step 1: Run Automated Security Gate

```bash
bash scripts/verify-release-security.sh
```

Completion criterion: command exits `0` with zero errors (supply-chain invariants, `cargo audit`, `pubspec.lock`/Gradle checks, zero telemetry SDKs, EasyTier hardening, zero disallowed mobile network/exec primitives, zero tracked secrets, Android backup exclusion & fail-closed signing, parameterized SQL).

If `cargo audit` reports any new advisory, resolve or explicitly document and get user approval before releasing.

## Step 2: Manual Diff Review (`git diff <prev-tag>..HEAD`)

Inspect every commit since the previous release tag across all four axes:

### 1. Code Security
- **SSH / Auth / Crypto** (`rust/crates/anywhere-ssh/`, `anywhere-core/src/core/dial.rs`): Host key verification cannot be bypassed; certificates enforce validity/principals; secrets stay inside `Zeroizing`/`SecretText` and never appear in logs or error messages.
- **Remote Execution & Paths** (`bootstrap.rs`, `remote_ops.rs`): Every remote command uses direct `argv` or `shell_single_quote` / `powershell_quote`; Windows UNC paths and CMD metacharacters stay rejected.
- **Android Vault & Backup** (`CredentialVaultPlugin.kt`, `AndroidManifest.xml`, `data_extraction_rules.xml`): Secrets remain AES-256-GCM encrypted in Android Keystore (`noBackupFilesDir`) with `allowBackup="false"`.
- **Terminal Attack Surface** (`anywhere-vt`, `anywhere_client.dart`, `terminal_screen.dart`): Untrusted remote output cannot bypass OSC-52 focus/size guards, launch arbitrary URL intents, or trigger unbounded Kitty image allocations.
- **Unsafe & FFI** (`anywhere-vt`, `anywhere-ffi`): Every added or edited `unsafe` block has verified pointer validity, length bounds, and panic safety.

### 2. Supply Chain
- Audit every added or bumped entry in `rust/Cargo.lock`, `app/pubspec.lock`, `app/android/app/build.gradle.kts`, and `scripts/`.
- Any change under `rust/third_party/` must record upstream version/commit provenance and review the full diff.
- External build tools and native archives (`build-libghostty-vt.sh`, `gradle-wrapper.properties`) must remain pinned by commit hash or SHA-256 checksum.

### 3. Telemetry & Privacy
- Confirm zero analytics, crash reporting, metrics upload, update-check pings, or public STUN/relay defaults were introduced.
- Confirm `export_config_json` / `import_config_json` never export secrets and strip unknown fields.
- Confirm any OS-delegated service (e.g. Android `SpeechRecognizer`) respects user offline/opt-out settings.

### 4. Backdoor Review
- Review every new outbound socket (`TcpStream`, `UdpSocket`, HTTP/WS client), listening port, process spawn, native library load, or authentication branch in the release diff.
- Confirm zero hardcoded credentials, tokens, magic triggers, or undocumented endpoints exist anywhere in first-party or vendored code.

## Step 3: Release Sign-Off

Every release summary to the user MUST state:
1. Result of `scripts/verify-release-security.sh` (including `cargo audit` CVE/warning counts).
2. Confirmation that the manual diff review since `<prev-tag>` found zero unmitigated security, supply-chain, telemetry, or backdoor issues (or list every accepted risk explicitly).
