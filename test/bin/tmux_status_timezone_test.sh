#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT_DIR/bin/tmux-status-timezone"

assert_contains() {
    local needle="$1"
    local file="$2"

    if ! grep -F -- "$needle" "$file" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: expected to contain '$needle' in $file" >&2
        echo "  actual:" >&2
        cat "$file" >&2
        exit 1
    fi
}

assert_not_contains() {
    local needle="$1"
    local file="$2"

    if grep -F -- "$needle" "$file" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: expected not to contain '$needle' in $file" >&2
        echo "  actual:" >&2
        cat "$file" >&2
        exit 1
    fi
}

assert_executable() {
    local file="$1"

    if [[ ! -x "$file" ]]; then
        echo "ASSERTION FAILED: expected executable file $file" >&2
        exit 1
    fi
}

assert_executable "$SCRIPT"

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

mkdir -p "$tmp_dir/bin"
mkdir -p "$tmp_dir/zoneinfo/Example"
touch "$tmp_dir/zoneinfo/Example/Only"
tmux_calls="$tmp_dir/tmux.calls"

cat >"$tmp_dir/bin/tmux" <<'EOTMUX'
#!/usr/bin/env bash
set -euo pipefail

printf '%s\n' "$*" >>"${TMUX_STATUS_TIMEZONE_TEST_LOG:?}"

case "${1:-}" in
show-option)
    exit 1
    ;;
*)
    exit 0
    ;;
esac
EOTMUX
chmod +x "$tmp_dir/bin/tmux"

cat >"$tmp_dir/bin/date" <<'EODATE'
#!/usr/bin/env bash
set -euo pipefail

if [[ "${TZ:-}" == "Example/Only" && "${1:-}" == "+%Z" ]]; then
    printf 'XST\n'
    exit 0
fi

if [[ "${TZ:-}" == "Example/Another" && "${1:-}" == "+%Z" ]]; then
    printf 'XST\n'
    exit 0
fi

exec /usr/bin/date "$@"
EODATE
chmod +x "$tmp_dir/bin/date"

PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    "$SCRIPT" set America/Los_Angeles >/dev/null

assert_contains "set-option -gq @dotfiles_status_timezone America/Los_Angeles" "$tmux_calls"
assert_contains "set-option -guq @dotfiles_status_timezone_label" "$tmux_calls"
assert_contains "refresh-client -S" "$tmux_calls"
assert_not_contains "set-environment" "$tmux_calls"
assert_not_contains "set-environment -g TZ" "$tmux_calls"

: >"$tmux_calls"
PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    "$SCRIPT" cst >/dev/null

assert_contains "set-option -gq @dotfiles_status_timezone Asia/Taipei" "$tmux_calls"
assert_contains "set-option -gq @dotfiles_status_timezone_label CST" "$tmux_calls"
assert_not_contains "set-environment" "$tmux_calls"
assert_not_contains "set-environment -g TZ" "$tmux_calls"

: >"$tmux_calls"
PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    "$SCRIPT" Taiwan Standard Time >/dev/null

assert_contains "set-option -gq @dotfiles_status_timezone Asia/Taipei" "$tmux_calls"
assert_contains "set-option -gq @dotfiles_status_timezone_label CST" "$tmux_calls"
assert_not_contains "set-environment" "$tmux_calls"
assert_not_contains "set-environment -g TZ" "$tmux_calls"

: >"$tmux_calls"
PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    "$SCRIPT" Central Standard Time >/dev/null

assert_contains "set-option -gq @dotfiles_status_timezone America/Chicago" "$tmux_calls"
assert_contains "set-option -gq @dotfiles_status_timezone_label CT" "$tmux_calls"
assert_not_contains "set-environment" "$tmux_calls"
assert_not_contains "set-environment -g TZ" "$tmux_calls"

: >"$tmux_calls"
PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    TMUX_STATUS_TIMEZONE_ZONEINFO_DIRS="$tmp_dir/zoneinfo" \
    "$SCRIPT" xst >/dev/null

assert_contains "set-option -gq @dotfiles_status_timezone Example/Only" "$tmux_calls"
assert_contains "set-option -gq @dotfiles_status_timezone_label XST" "$tmux_calls"
assert_not_contains "set-environment" "$tmux_calls"
assert_not_contains "set-environment -g TZ" "$tmux_calls"

touch "$tmp_dir/zoneinfo/Example/Another"
: >"$tmux_calls"
set +e
PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    TMUX_STATUS_TIMEZONE_ZONEINFO_DIRS="$tmp_dir/zoneinfo" \
    "$SCRIPT" xst >"$tmp_dir/ambiguous.out" 2>"$tmp_dir/ambiguous.err"
ambiguous_exit_code=$?
set -e

if [[ "$ambiguous_exit_code" -eq 0 ]]; then
    echo "ASSERTION FAILED: expected ambiguous timezone abbreviation to fail" >&2
    exit 1
fi
assert_contains "ambiguous timezone abbreviation" "$tmp_dir/ambiguous.err"
assert_not_contains "set-option -gq @dotfiles_status_timezone" "$tmux_calls"

: >"$tmux_calls"
PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    "$SCRIPT" Asia/Tokyo JST >/dev/null

assert_contains "set-option -gq @dotfiles_status_timezone Asia/Tokyo" "$tmux_calls"
assert_contains "set-option -gq @dotfiles_status_timezone_label JST" "$tmux_calls"
assert_not_contains "set-environment" "$tmux_calls"
assert_not_contains "set-environment -g TZ" "$tmux_calls"

: >"$tmux_calls"
PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    "$SCRIPT" PT >/dev/null

assert_contains "set-option -gq @dotfiles_status_timezone America/Los_Angeles" "$tmux_calls"
assert_contains "set-option -gq @dotfiles_status_timezone_label PT" "$tmux_calls"
assert_not_contains "set-environment" "$tmux_calls"
assert_not_contains "set-environment -g TZ" "$tmux_calls"

: >"$tmux_calls"
PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    "$SCRIPT" unset >/dev/null

assert_contains "set-option -guq @dotfiles_status_timezone" "$tmux_calls"
assert_contains "set-option -guq @dotfiles_status_timezone_label" "$tmux_calls"
assert_not_contains "set-environment" "$tmux_calls"
assert_not_contains "set-environment -g TZ" "$tmux_calls"

echo "tmux_status_timezone_test: ok"
