#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
TMP_HOME="$(mktemp -d)"
trap 'rm -rf "$TMP_HOME"' EXIT

assert_line_equals() {
    local haystack="$1"
    local expected_line="$2"
    local message="$3"

    if ! printf '%s\n' "$haystack" | grep -Fx -- "$expected_line" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: $message" >&2
        echo "expected line: $expected_line" >&2
        echo "actual output:" >&2
        printf '%s\n' "$haystack" >&2
        return 1
    fi
}

run_zshenv() {
    env -i HOME="$TMP_HOME" PATH="/usr/bin:/bin" "$@" zsh -df -c '
        source "$1/config/zshenv"
        printf "MOSH_PREDICTION_DISPLAY=%s\n" "${MOSH_PREDICTION_DISPLAY:-}"
    ' zsh "$ROOT_DIR"
}

unset_output="$(run_zshenv)"
assert_line_equals "$unset_output" 'MOSH_PREDICTION_DISPLAY=never' 'zshenv should default mosh prediction display to never'

adaptive_output="$(run_zshenv MOSH_PREDICTION_DISPLAY=adaptive)"
assert_line_equals "$adaptive_output" 'MOSH_PREDICTION_DISPLAY=adaptive' 'zshenv should preserve existing mosh prediction display'

printf '%s\n' 'export MOSH_PREDICTION_DISPLAY=always' >"$TMP_HOME/.zshenv.local"
local_output="$(run_zshenv)"
assert_line_equals "$local_output" 'MOSH_PREDICTION_DISPLAY=always' 'zshenv should allow local config to override mosh prediction display'

echo "mosh_prediction_env_test: ok"
