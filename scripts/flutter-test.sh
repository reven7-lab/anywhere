#!/usr/bin/env bash
# Runs the Flutter test suite with its temp files under app/.dart_tool.
# A parallel run copies one compiled test bundle per test file into TMPDIR; on a
# full or quota-limited /tmp that copy fails and `flutter test` hangs instead of
# exiting, so the temp dir is kept on the project's own disk.
set -euo pipefail

app_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../app" && pwd)"
export TMPDIR="$app_dir/.dart_tool/test-tmp"
mkdir -p "$TMPDIR"
cd "$app_dir"
exec flutter test "$@"
