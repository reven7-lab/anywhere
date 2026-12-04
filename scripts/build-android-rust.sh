#!/usr/bin/env bash
set -euo pipefail

# Builds anywhere-ffi shared libraries (.so) for Android x86_64 and arm64-v8a (API 26)
# and installs them into app/android/app/src/main/jniLibs/.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
RUST_DIR="${REPO_ROOT}/rust"
OUT_DIR="${REPO_ROOT}/app/android/app/src/main/jniLibs"

PROFILE="${ANYWHERE_RUST_PROFILE:-release}"
PLATFORM_API="${ANDROID_PLATFORM_API:-26}"

if [[ -z "${ANDROID_NDK_HOME:-}" ]]; then
  echo "error: ANDROID_NDK_HOME is not set. Source env-anywhere.sh before running this script." >&2
  exit 1
fi

if [[ -z "${ANYWHERE_GHOSTTY_CACHE:-}" ]]; then
  DEFAULT_CACHE="${REPO_ROOT}/.cache/libghostty-vt/vt-1.0.2"
  if [[ -d "${DEFAULT_CACHE}" ]]; then
    export ANYWHERE_GHOSTTY_CACHE="${DEFAULT_CACHE}"
  fi
fi

if [[ -z "${ANYWHERE_GHOSTTY_CACHE:-}" || ! -d "${ANYWHERE_GHOSTTY_CACHE}/lib" ]]; then
  echo "error: ANYWHERE_GHOSTTY_CACHE is not set or missing prebuilt libghostty-vt archives." >&2
  exit 1
fi

for target_dir in x86_64-linux-android aarch64-linux-android; do
  archive="${ANYWHERE_GHOSTTY_CACHE}/lib/${target_dir}/libghostty-vt.a"
  if [[ ! -f "${archive}" ]]; then
    echo "error: missing ${archive}" >&2
    exit 1
  fi
done

if [[ ! -f "${ANYWHERE_GHOSTTY_CACHE}/SHA256SUMS" ]]; then
  echo "error: missing ${ANYWHERE_GHOSTTY_CACHE}/SHA256SUMS; refusing to link unverified libghostty-vt archives." >&2
  exit 1
fi
echo "Verifying prebuilt libghostty-vt checksums..."
(cd "${ANYWHERE_GHOSTTY_CACHE}" && sha256sum -c SHA256SUMS >/dev/null)
echo "OK: libghostty-vt SHA256SUMS verified."

mkdir -p "${OUT_DIR}"
# Remove stale shared libraries from previous builds (e.g. removed cdylib targets)
# so only freshly built artifacts are packaged into APKs.
rm -rf "${OUT_DIR}/arm64-v8a" "${OUT_DIR}/x86_64"

"${SCRIPT_DIR}/verify-rust-supply-chain.sh"

# Keep build-machine paths (home directory, checkout location) out of panic
# locations and other strings embedded in the shipped libraries.
export RUSTFLAGS="${RUSTFLAGS:-} --remap-path-prefix=${CARGO_HOME:-$HOME/.cargo}=/cargo --remap-path-prefix=${REPO_ROOT}=/anywhere"

BUILD_FLAGS=()
if [[ "${PROFILE}" == "release" ]]; then
  BUILD_FLAGS+=(--release)
fi

echo "Building anywhere-ffi for Android (arm64-v8a, x86_64; API ${PLATFORM_API}; profile=${PROFILE})..."
(
  cd "${RUST_DIR}"
  cargo ndk \
    -t arm64-v8a \
    -t x86_64 \
    -P "${PLATFORM_API}" \
    -o "${OUT_DIR}" \
    build --locked -p anywhere-ffi "${BUILD_FLAGS[@]}"
)

for abi in arm64-v8a x86_64; do
  so_path="${OUT_DIR}/${abi}/libanywhere_ffi.so"
  if [[ ! -f "${so_path}" ]]; then
    echo "error: expected artifact missing: ${so_path}" >&2
    exit 1
  fi
  ls -lh "${so_path}"
done

echo "Done: Android Rust shared libraries written to ${OUT_DIR}."
