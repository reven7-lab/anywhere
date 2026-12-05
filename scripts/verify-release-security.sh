#!/usr/bin/env bash
set -euo pipefail

# Release Security Gate for anywhere:
# Verifies supply-chain invariants, RustSec advisories, zero telemetry SDKs,
# zero backdoor/secret patterns, and core Android/Rust security invariants.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

echo "=== [1/4] Supply-Chain Verification ==="
bash "${SCRIPT_DIR}/verify-rust-supply-chain.sh"

if ! command -v cargo-audit >/dev/null 2>&1; then
  echo "ERROR: cargo-audit is required for release security verification (cargo install cargo-audit)" >&2
  exit 1
fi
echo "Running cargo audit..."
(cd "${REPO_ROOT}/rust" && cargo audit)

python3 - "${REPO_ROOT}" <<'PY'
import pathlib
import re
import subprocess
import sys

root = pathlib.Path(sys.argv[1])
errors: list[str] = []

# 1. Flutter pubspec.lock: strictly pub.dev hosted or SDK (no git/path external deps)
pubspec_lock = (root / "app" / "pubspec.lock").read_text(encoding="utf-8")
if re.search(r"^\s*source:\s*(git|path)\b", pubspec_lock, re.M):
    errors.append("app/pubspec.lock contains disallowed git or path dependency")
for url in re.findall(r'^\s*url:\s*"([^"]+)"', pubspec_lock, re.M):
    if url != "https://pub.dev":
        errors.append(f"app/pubspec.lock contains non-pub.dev registry URL: {url}")

# 2. Gradle wrapper SHA-256 pinning & HTTPS-only Gradle repos
wrapper = (root / "app" / "android" / "gradle" / "wrapper" / "gradle-wrapper.properties").read_text(encoding="utf-8")
if "distributionUrl=https\\://" not in wrapper and "distributionUrl=https://" not in wrapper:
    errors.append("gradle-wrapper.properties distributionUrl must use HTTPS")
if not re.search(r"^distributionSha256Sum=[0-9a-fA-F]{64}\s*$", wrapper, re.M):
    errors.append("gradle-wrapper.properties missing pinned 64-hex distributionSha256Sum")

for gradle_file in (
    root / "app" / "android" / "build.gradle.kts",
    root / "app" / "android" / "settings.gradle.kts",
    root / "app" / "android" / "app" / "build.gradle.kts",
):
    txt = gradle_file.read_text(encoding="utf-8")
    if "http://" in txt:
        errors.append(f"Cleartext http:// URL found in {gradle_file.relative_to(root)}")

# 3. Telemetry / Analytics / Crash-reporting SDK check across lockfiles & Android manifests
telemetry_pat = re.compile(
    r"\b(firebase|crashlytics|sentry|posthog|mixpanel|amplitude|google[-_]?analytics|"
    r"opentelemetry|umeng|bugly|datadog|appsflyer|flurry|segment[-_]?analytics)\b",
    re.I,
)
for target in (
    root / "rust" / "Cargo.lock",
    root / "app" / "pubspec.lock",
    root / "app" / "android" / "app" / "build.gradle.kts",
    root / "app" / "android" / "app" / "src" / "main" / "AndroidManifest.xml",
):
    text = target.read_text(encoding="utf-8")
    for idx, line in enumerate(text.splitlines(), 1):
        m = telemetry_pat.search(line)
        if m:
            errors.append(
                f"Disallowed telemetry/analytics token '{m.group(0)}' in {target.relative_to(root)}:{idx}"
            )

# 4. EasyTier vendored STUN defaults & hardened runtime invariants
et_cfg = (
    root / "rust" / "third_party" / "easytier" / "easytier-core" / "src" / "config" / "mod.rs"
).read_text(encoding="utf-8")
for const_name in ("DEFAULT_UDP_STUN_SERVERS", "DEFAULT_TCP_STUN_SERVERS", "DEFAULT_UDP_V6_STUN_SERVERS"):
    if f"const {const_name}: &[&str] = &[];" not in et_cfg:
        errors.append(f"Vendored EasyTier {const_name} must remain empty (&[])")

et_rt = (root / "rust" / "crates" / "anywhere-core" / "src" / "easytier.rs").read_text(encoding="utf-8")
for required in (
    "cfg.set_listeners(Vec::new());",
    "flags.no_tun = true;",
    "flags.disable_upnp = true;",
    "flags.accept_dns = false;",
    "flags.disable_relay_data = true;",
):
    if required not in et_rt:
        errors.append(f"Missing EasyTier hardening invariant in easytier.rs: {required}")

# 5. Backdoor / unexpected outbound network & dynamic execution scan in Flutter + Android
disallowed_mobile_pat = re.compile(
    r"\b(HttpClient|HttpURLConnection|OkHttpClient|WebView|DexClassLoader|"
    r"PathClassLoader|Runtime\.getRuntime|ProcessBuilder|url_launcher)\b"
)
for base in (root / "app" / "lib", root / "app" / "android" / "app" / "src" / "main"):
    for path in sorted(base.rglob("*")):
        if not path.is_file() or path.suffix not in {".dart", ".kt", ".java"}:
            continue
        for idx, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            stripped = line.strip()
            if stripped.startswith("//") or stripped.startswith("*"):
                continue
            m = disallowed_mobile_pat.search(line)
            if m:
                errors.append(
                    f"Disallowed mobile network/exec primitive '{m.group(0)}' in {path.relative_to(root)}:{idx}"
                )

# 6. Tracked secrets / keystores check
tracked = subprocess.check_output(["git", "ls-files"], cwd=root, text=True).splitlines()
secret_file_pat = re.compile(
    r"(\.(jks|keystore|p12|pem|key|env)$|(^|/)key\.properties$|(^|/)local\.properties$|"
    r"(^|/)google-services\.json$|(^|/)id_(ed25519|rsa|ecdsa)$)",
    re.I,
)
for rel in tracked:
    if secret_file_pat.search(rel):
        errors.append(f"Sensitive/secret file tracked in git: {rel}")

# 7. Android backup exclusion & fail-closed signing invariants
manifest = (root / "app" / "android" / "app" / "src" / "main" / "AndroidManifest.xml").read_text(encoding="utf-8")
if 'android:allowBackup="false"' not in manifest:
    errors.append('AndroidManifest.xml must declare android:allowBackup="false"')
if 'android:dataExtractionRules="@xml/data_extraction_rules"' not in manifest:
    errors.append("AndroidManifest.xml must reference @xml/data_extraction_rules")

rules_xml = (root / "app" / "android" / "app" / "src" / "main" / "res" / "xml" / "data_extraction_rules.xml").read_text(encoding="utf-8")
for tag in ("<cloud-backup>", "<device-transfer>", '<exclude domain="database" path="." />'):
    if tag not in rules_xml:
        errors.append(f"data_extraction_rules.xml missing required exclusion: {tag}")

app_gradle = (root / "app" / "android" / "app" / "build.gradle.kts").read_text(encoding="utf-8")
if "Missing android/key.properties for release signing" not in app_gradle:
    errors.append("app/android/app/build.gradle.kts missing fail-closed release signing guard")

# 8. Parameterized SQL check in LocalStore
store_rs = (root / "rust" / "crates" / "anywhere-core" / "src" / "store.rs").read_text(encoding="utf-8")
for idx, line in enumerate(store_rs.splitlines(), 1):
    if re.search(r"format!\s*\(.*\b(SELECT|INSERT|UPDATE|DELETE)\b", line, re.I):
        errors.append(f"Dynamic SQL formatting detected in store.rs:{idx}")

if errors:
    print("FAIL: Release security gate found violations:", file=sys.stderr)
    for err in errors:
        print(f"  - {err}", file=sys.stderr)
    sys.exit(1)

print("OK: Supply-chain (pubspec/Gradle), zero telemetry SDKs, EasyTier hardening, zero backdoor primitives, zero tracked secrets, and Android/SQLite invariants passed.")
PY

echo "=== [2/4] Native libghostty-vt Checksums (if cached) ==="
GHOSTTY_CACHE="${ANYWHERE_GHOSTTY_CACHE:-${REPO_ROOT}/.cache/libghostty-vt/vt-1.0.2}"
if [[ -f "${GHOSTTY_CACHE}/SHA256SUMS" ]]; then
  (cd "${GHOSTTY_CACHE}" && sha256sum -c SHA256SUMS >/dev/null)
  echo "OK: libghostty-vt SHA256SUMS verified (${GHOSTTY_CACHE})."
else
  echo "INFO: No local libghostty-vt cache at ${GHOSTTY_CACHE} (required during Android build)."
fi

echo "=== [3/4] Automated Security Gate Summary ==="
echo "PASS: All automated release security, supply-chain, telemetry, and backdoor checks succeeded."
echo "=== [4/4] Next: Complete manual diff review checklist in docs/release-security.md ==="
