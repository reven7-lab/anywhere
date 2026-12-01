#!/usr/bin/env bash
set -euo pipefail

# Build libghostty-vt static libraries and headers inside a pinned Zig Docker
# container and store verified outputs in a shared local cache directory.

GHOSTTY_REPO="https://github.com/ghostty-org/ghostty.git"
GHOSTTY_TAG="vt-1.0.2"
GHOSTTY_COMMIT="573c4a21e02311ae87844af26b6a7a179f82858e"
GHOSTTY_VERSION="1.0.2"

ZIG_VERSION="0.17.0"
ZIG_URL="https://ziglang.org/download/${ZIG_VERSION}/zig-x86_64-linux-${ZIG_VERSION}.tar.xz"
ZIG_SHA256="1cbe9df9f27e6b78d14ccbca43b6703a404ef79ef1c463de901d7f088d4e2026"

BASE_IMAGE="debian:bookworm-slim"
BUILDER_IMAGE="anywhere-zig-builder:${ZIG_VERSION}"
ANDROID_API_LEVEL="26"
IOS_MIN_VERSION="13.0"

usage() {
  cat <<'EOF'
Usage: scripts/build-libghostty-vt.sh [options]

Options:
  --target <list>     Comma-separated target groups: host, android, ios, all
                      (default: host,android)
  --cache-dir <dir>   Output directory (overrides ANYWHERE_GHOSTTY_CACHE)
  --ndk-dir <dir>     Android NDK directory (overrides ANDROID_NDK_HOME)
  --rebuild-image     Force rebuild of the Zig Docker builder image
  -h, --help          Show this help
EOF
}

resolve_default_cache_dir() {
  if [ -n "${ANYWHERE_GHOSTTY_CACHE:-}" ]; then
    printf '%s\n' "$ANYWHERE_GHOSTTY_CACHE"
    return
  fi
  local common_dir
  if common_dir="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"; then
    printf '%s/.cache/libghostty-vt/%s\n' "$(dirname "$common_dir")" "$GHOSTTY_TAG"
  else
    local script_dir
    script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    printf '%s/.cache/libghostty-vt/%s\n' "$(dirname "$script_dir")" "$GHOSTTY_TAG"
  fi
}

find_android_ndk() {
  if [ -n "${NDK_DIR:-}" ]; then
    printf '%s\n' "$NDK_DIR"
    return
  fi
  if [ -n "${ANDROID_NDK_HOME:-}" ] && [ -d "$ANDROID_NDK_HOME" ]; then
    printf '%s\n' "$ANDROID_NDK_HOME"
    return
  fi
  local sdk_root="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}"
  if [ -d "$sdk_root/ndk" ]; then
    local latest
    latest="$(find "$sdk_root/ndk" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1)"
    if [ -n "$latest" ]; then
      printf '%s\n' "$latest"
      return
    fi
  fi
  return 1
}

TARGET_SPECS=()
CACHE_DIR=""
NDK_DIR=""
REBUILD_IMAGE=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --target)
      [ "$#" -ge 2 ] || { echo "Missing value for --target" >&2; exit 2; }
      TARGET_SPECS+=("$2")
      shift 2
      ;;
    --target=*)
      TARGET_SPECS+=("${1#*=}")
      shift
      ;;
    --cache-dir)
      [ "$#" -ge 2 ] || { echo "Missing value for --cache-dir" >&2; exit 2; }
      CACHE_DIR="$2"
      shift 2
      ;;
    --ndk-dir)
      [ "$#" -ge 2 ] || { echo "Missing value for --ndk-dir" >&2; exit 2; }
      NDK_DIR="$2"
      shift 2
      ;;
    --rebuild-image)
      REBUILD_IMAGE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ "${#TARGET_SPECS[@]}" -eq 0 ]; then
  TARGET_SPECS=("host,android")
fi

BUILD_HOST=0
BUILD_ANDROID=0
BUILD_IOS=0

for spec in "${TARGET_SPECS[@]}"; do
  IFS=',' read -r -a parts <<< "$spec"
  for part in "${parts[@]}"; do
    case "$part" in
      host) BUILD_HOST=1 ;;
      android) BUILD_ANDROID=1 ;;
      ios) BUILD_IOS=1 ;;
      all)
        BUILD_HOST=1
        BUILD_ANDROID=1
        BUILD_IOS=1
        ;;
      *)
        echo "Unsupported target group: $part (expected host, android, ios, or all)" >&2
        exit 2
        ;;
    esac
  done
done

CACHE_DIR="${CACHE_DIR:-$(resolve_default_cache_dir)}"
WORK_DIR="$(dirname "$CACHE_DIR")/.work-${GHOSTTY_TAG}"
SRC_DIR="${WORK_DIR}/ghostty"
ZIG_CACHE_DIR="${WORK_DIR}/zig-cache"

command -v docker >/dev/null 2>&1 || { echo "docker is required" >&2; exit 1; }
command -v sha256sum >/dev/null 2>&1 || { echo "sha256sum is required" >&2; exit 1; }

RESOLVED_NDK=""
if [ "$BUILD_ANDROID" -eq 1 ]; then
  if ! RESOLVED_NDK="$(find_android_ndk)"; then
    echo "Android NDK not found; set ANDROID_NDK_HOME or pass --ndk-dir" >&2
    exit 1
  fi
  echo "Using Android NDK: $RESOLVED_NDK"
fi

ensure_builder_image() {
  if [ "$REBUILD_IMAGE" -eq 0 ] && docker image inspect "$BUILDER_IMAGE" >/dev/null 2>&1; then
    return
  fi
  echo "Building Docker image $BUILDER_IMAGE (Zig $ZIG_VERSION)..."
  docker build -t "$BUILDER_IMAGE" - <<EOF
FROM ${BASE_IMAGE}
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl git xz-utils \
    && rm -rf /var/lib/apt/lists/*
RUN curl -4 -fsSL --retry 5 -o /tmp/zig.tar.xz "${ZIG_URL}" \
    && echo "${ZIG_SHA256}  /tmp/zig.tar.xz" | sha256sum -c - \
    && mkdir -p /opt/zig \
    && tar -xJf /tmp/zig.tar.xz -C /opt/zig --strip-components=1 \
    && rm -f /tmp/zig.tar.xz \
    && ln -s /opt/zig/zig /usr/local/bin/zig \
    && zig version
EOF
}

ensure_ghostty_source() {
  mkdir -p "$WORK_DIR" "$ZIG_CACHE_DIR" "$CACHE_DIR/include" "$CACHE_DIR/lib"
  if [ -d "$SRC_DIR/.git" ]; then
    local head_commit
    head_commit="$(git -C "$SRC_DIR" rev-parse HEAD 2>/dev/null || true)"
    if [ "$head_commit" = "$GHOSTTY_COMMIT" ]; then
      return
    fi
    rm -rf "$SRC_DIR"
  fi
  echo "Cloning ghostty (${GHOSTTY_TAG})..."
  git clone --depth 1 --branch "$GHOSTTY_TAG" "$GHOSTTY_REPO" "$SRC_DIR"
  local actual_commit
  actual_commit="$(git -C "$SRC_DIR" rev-parse HEAD)"
  if [ "$actual_commit" != "$GHOSTTY_COMMIT" ]; then
    echo "Unexpected commit for tag ${GHOSTTY_TAG}: got ${actual_commit}, expected ${GHOSTTY_COMMIT}" >&2
    exit 1
  fi
}

build_target() {
  local out_triple="$1"
  local zig_target="$2"
  local extra_flags="${3:-}"

  echo "Building libghostty-vt ${GHOSTTY_VERSION} for ${out_triple} (zig target: ${zig_target})..."
  local stage_dir="${WORK_DIR}/out/${out_triple}"
  rm -rf "$stage_dir"
  mkdir -p "$stage_dir"

  local docker_args=(
    --rm
    --user "$(id -u):$(id -g)"
    -e "HOME=/tmp"
    -e "ZIG_GLOBAL_CACHE_DIR=/zig-cache"
    -v "${SRC_DIR}:/src"
    -v "${ZIG_CACHE_DIR}:/zig-cache"
    -v "${stage_dir}:/out"
    -w /src
  )
  if [ -n "$RESOLVED_NDK" ]; then
    docker_args+=(-v "${RESOLVED_NDK}:/opt/android-ndk:ro" -e "ANDROID_NDK_HOME=/opt/android-ndk")
  fi

  # shellcheck disable=SC2086
  docker run "${docker_args[@]}" "$BUILDER_IMAGE" \
    zig build \
      -Demit-lib-vt=true \
      -Doptimize=ReleaseFast \
      -Dlib-version-string="${GHOSTTY_VERSION}" \
      -Dtarget="${zig_target}" \
      ${extra_flags} \
      --prefix /out

  if [ ! -f "${stage_dir}/lib/libghostty-vt.a" ]; then
    echo "Expected static archive missing: ${stage_dir}/lib/libghostty-vt.a" >&2
    exit 1
  fi

  mkdir -p "${CACHE_DIR}/lib/${out_triple}"
  cp -f "${stage_dir}/lib/libghostty-vt.a" "${CACHE_DIR}/lib/${out_triple}/libghostty-vt.a"

  if [ -d "${stage_dir}/include/ghostty" ]; then
    rm -rf "${CACHE_DIR}/include/ghostty"
    cp -a "${stage_dir}/include/ghostty" "${CACHE_DIR}/include/ghostty"
  fi
}

write_checksums() {
  echo "Generating SHA256SUMS in ${CACHE_DIR}..."
  (
    cd "$CACHE_DIR"
    find include lib -type f | LC_ALL=C sort | xargs sha256sum > SHA256SUMS
    sha256sum -c SHA256SUMS >/dev/null
  )
  echo "Verified SHA256SUMS ($(wc -l < "${CACHE_DIR}/SHA256SUMS") files)."
}

ensure_builder_image
ensure_ghostty_source

if [ "$BUILD_HOST" -eq 1 ]; then
  build_target "x86_64-linux-gnu" "x86_64-linux-gnu"
fi

if [ "$BUILD_ANDROID" -eq 1 ]; then
  build_target "x86_64-linux-android" "x86_64-linux-android.${ANDROID_API_LEVEL}"
  build_target "aarch64-linux-android" "aarch64-linux-android.${ANDROID_API_LEVEL}"
fi

if [ "$BUILD_IOS" -eq 1 ]; then
  build_target "aarch64-ios" "aarch64-ios.${IOS_MIN_VERSION}" "-Dsimd=false"
  build_target "aarch64-ios-simulator" "aarch64-ios.${IOS_MIN_VERSION}-simulator" "-Dsimd=false"
  build_target "x86_64-ios-simulator" "x86_64-ios.${IOS_MIN_VERSION}-simulator" "-Dsimd=false"
fi

write_checksums
echo "Artifacts ready in ${CACHE_DIR}"
