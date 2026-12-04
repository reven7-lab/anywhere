#!/usr/bin/env bash
set -euo pipefail

# Verifies Rust supply-chain invariants:
# 1. Zero Git dependencies in any Cargo.toml under rust/ (all non-crates.io code is vendored
#    in-tree under rust/third_party/ and referenced by path).
# 2. Zero git+ sources in rust/Cargo.lock (only crates.io registry packages and local path crates).
# 3. Trimmed/banned crates (hickory-*, reed-solomon-erasure, lru, instant, clap*,
#    rust-i18n, rcgen, shellexpand, machine-uid, encoding, paste, moka, quinn,
#    openssl, boringtun, zip, thunk-rs, windivert*, service-manager, tun-easytier,
#    kcp-sys, git-version) are completely absent from rust/Cargo.lock.
# 4. Zero precompiled binary blobs (.dll, .sys, .lib, .so, .a, .exe, .dylib, .wasm)
#    under rust/third_party/.
# 5. Cargo.lock is strictly in sync with Cargo.toml (cargo metadata --locked).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
RUST_DIR="${REPO_ROOT}/rust"
LOCK_FILE="${RUST_DIR}/Cargo.lock"

python3 - "${RUST_DIR}" "${LOCK_FILE}" <<'PY'
import pathlib
import sys
import tomllib

rust_dir = pathlib.Path(sys.argv[1])
lock_path = pathlib.Path(sys.argv[2])

errors = []

# 1. Forbid any git dependency declarations in any Cargo.toml under rust/
#    (including [target.*.dependencies] and [patch.*]).
def scan_dep_table(manifest_path, table_label, table):
    if not isinstance(table, dict):
        return
    for dep_name, spec in table.items():
        if isinstance(spec, dict) and "git" in spec:
            errors.append(
                f"DISALLOWED git dependency in {manifest_path} [{table_label}]: "
                f"{dep_name} -> {spec['git']}"
            )

for manifest_path in sorted(rust_dir.glob("**/Cargo.toml")):
    data = tomllib.loads(manifest_path.read_text(encoding="utf-8"))
    for section in ("dependencies", "dev-dependencies", "build-dependencies"):
        scan_dep_table(manifest_path, section, data.get(section))
    scan_dep_table(
        manifest_path,
        "workspace.dependencies",
        data.get("workspace", {}).get("dependencies"),
    )
    targets = data.get("target", {})
    if isinstance(targets, dict):
        for cfg_expr, cfg_tbl in targets.items():
            if not isinstance(cfg_tbl, dict):
                continue
            for section in ("dependencies", "dev-dependencies", "build-dependencies"):
                scan_dep_table(manifest_path, f"target.{cfg_expr}.{section}", cfg_tbl.get(section))
    patches = data.get("patch", {})
    if isinstance(patches, dict):
        for source_name, patch_tbl in patches.items():
            scan_dep_table(manifest_path, f"patch.{source_name}", patch_tbl)

# 2. Forbid any non-crates.io external source (git+, custom registries) in Cargo.lock.
lock_raw = tomllib.loads(lock_path.read_text(encoding="utf-8"))
allowed_registry = "registry+https://github.com/rust-lang/crates.io-index"
all_names = set()
local_crates = []

for pkg in lock_raw.get("package", []):
    name = pkg["name"]
    all_names.add(name)
    src = pkg.get("source")
    if src is None:
        local_crates.append(f"{name} {pkg['version']}")
    elif src != allowed_registry:
        errors.append(
            f"DISALLOWED external source in Cargo.lock: {name} {pkg['version']} ({src})"
        )

# 3. Verify trimmed/banned crates are completely absent from Cargo.lock.
banned = {
    "zip",
    "thunk-rs",
    "windivert",
    "windivert-sys",
    "service-manager",
    "tun-easytier",
    "kcp-sys",
    "hickory-proto",
    "hickory-resolver",
    "hickory-client",
    "hickory-server",
    "reed-solomon-erasure",
    "lru",
    "instant",
    "clap",
    "clap_complete",
    "clap_complete_nushell",
    "rust-i18n",
    "sys-locale",
    "rcgen",
    "forwarded-header-value",
    "shellexpand",
    "machine-uid",
    "encoding",
    "paste",
    "moka",
    "quinn",
    "quinn-proto",
    "openssl",
    "boringtun",
    "boringtun-easytier",
    "git-version",
    "webpki-roots",
}
present_banned = sorted(all_names & banned)
if present_banned:
    errors.append(f"BANNED trimmed crates found in Cargo.lock: {', '.join(present_banned)}")

# 4. Forbid precompiled binary blobs under rust/third_party/.
third_party_dir = rust_dir / "third_party"
binary_exts = {".dll", ".sys", ".lib", ".so", ".a", ".exe", ".dylib", ".wasm"}
for p in sorted(third_party_dir.rglob("*")):
    if p.is_file() and p.suffix.lower() in binary_exts:
        errors.append(f"DISALLOWED binary blob in rust/third_party: {p}")

# 5. Prevent duplicate AEAD crypto stacks (single version of aes-gcm / chacha20poly1305)
#    and forbid chrono / ring in vendored EasyTier manifests.
for single_ver_crate in ("aes-gcm", "chacha20poly1305"):
    versions = sorted({p["version"] for p in lock_raw.get("package", []) if p["name"] == single_ver_crate})
    if len(versions) > 1:
        errors.append(f"DUPLICATE crypto crate versions in Cargo.lock: {single_ver_crate} -> {versions}")

for et_manifest in sorted((third_party_dir / "easytier").glob("**/Cargo.toml")):
    data = tomllib.loads(et_manifest.read_text(encoding="utf-8"))
    for section in ("dependencies", "workspace"):
        tbl = data.get(section, {})
        if section == "workspace":
            tbl = tbl.get("dependencies", {}) if isinstance(tbl, dict) else {}
        if isinstance(tbl, dict):
            for forbidden_et_dep in ("chrono", "ring"):
                if forbidden_et_dep in tbl:
                    errors.append(
                        f"DISALLOWED vendored EasyTier dependency in {et_manifest}: {forbidden_et_dep}"
                    )

if errors:
    for e in errors:
        print(f"ERROR: {e}", file=sys.stderr)
    sys.exit(1)

print(
    f"OK: 0 Git dependencies in Cargo.lock ({len(all_names)} crates total: "
    f"{len(local_crates)} local/vendored path crates, rest strictly crates.io); "
    f"0 banned crates; 0 binary blobs in rust/third_party; single unified crypto stack."
)
PY

echo "Checking Cargo.lock consistency (--locked)..."
(cd "${RUST_DIR}" && cargo metadata --locked --format-version 1 >/dev/null)
echo "OK: cargo metadata --locked succeeded."
