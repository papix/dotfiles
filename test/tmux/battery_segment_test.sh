#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SEGMENT="$ROOT_DIR/config/tmux-powerline/segments/battery.sh"

assert_eq() {
    local expected="$1"
    local actual="$2"
    local message="$3"
    if [[ "$expected" != "$actual" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected: $expected" >&2
        echo "  actual  : $actual" >&2
        exit 1
    fi
}

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

cache_file="$tmp_dir/battery.cache"
printf 'cached-battery\n' >"$cache_file"

output="$(
    SEGMENT="$SEGMENT" CACHE_FILE_PATH="$cache_file" bash <<'EOF'
set -euo pipefail
source "$SEGMENT"
CACHE_FILE="$CACHE_FILE_PATH"
CACHE_DURATION=60
run_segment
EOF
)"

assert_eq "cached-battery" "$output" "battery segment should return fresh cached output on GNU stat systems"

empty_power_supply="$tmp_dir/power_supply"
stderr_file="$tmp_dir/battery.stderr"
mkdir -p "$empty_power_supply"

linux_output="$(
    SEGMENT="$SEGMENT" POWER_SUPPLY_DIR="$empty_power_supply" bash <<'EOF' 2>"$stderr_file"
set -euo pipefail
source "$SEGMENT"
TMUX_POWERLINE_SEG_BATTERY_POWER_SUPPLY_DIR="$POWER_SUPPLY_DIR"
__linux_get_bat
EOF
)"

assert_eq "" "$linux_output" "battery segment should return empty output when Linux has no battery"
assert_eq "" "$(cat "$stderr_file")" "battery segment should not print grep errors when Linux has no battery"

echo "battery_segment_test: ok"
