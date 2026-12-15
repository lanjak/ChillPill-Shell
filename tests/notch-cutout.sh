#!/usr/bin/env bash
# Runs tests/notch-cutout.qml under Quickshell with qml/NotchCutout.qml beside it.
set -euo pipefail
root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
test_dir="$(mktemp -d)"
trap 'rm -rf "$test_dir"' EXIT
cp "$root_dir/qml/NotchCutout.qml" "$test_dir/"
cp "$root_dir/tests/notch-cutout.qml" "$test_dir/shell.qml"
log="$test_dir/log"
status=0
QT_QPA_PLATFORM=offscreen timeout 30 qs -p "$test_dir/shell.qml" >"$log" 2>&1 || status=$?
grep -a 'RESULT' "$log" || true
grep -aq 'RESULT PASS' "$log" || { echo "FAIL: notch-cutout (qs exit $status)" >&2; cat "$log" >&2; exit 1; }
