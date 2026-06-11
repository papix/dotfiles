#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT_DIR/bin/tmux-help"

# shellcheck disable=SC1091
source "$ROOT_DIR/test/lib/assert.sh"

assert_executable "$SCRIPT" "tmux-help script must exist and be executable"

help_output="$("$SCRIPT")"

assert_contains "tmux quick help (prefix: Ctrl-q)" "$help_output" "help should show the tmux prefix"
assert_contains "Current context" "$help_output" "help should include current context"
assert_contains "Ctrl-q ?" "$help_output" "help should document itself"
assert_contains "Ctrl-Space" "$help_output" "help should document Ctrl-Space"
assert_contains "Ctrl-q s/v" "$help_output" "help should document split bindings"
assert_contains "Ctrl-q H/J/K/L" "$help_output" "help should document large pane resize bindings"
assert_contains "Copy mode" "$help_output" "help should document copy mode"
assert_contains "OSC52 fallback" "$help_output" "help should explain clipboard behavior"
assert_contains "Status and alerts" "$help_output" "help should document status and alerts"

echo "tmux_help_test: ok"
