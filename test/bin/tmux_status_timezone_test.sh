#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT_DIR/bin/tmux-status-timezone"

# shellcheck disable=SC1091
source "$ROOT_DIR/test/lib/assert.sh"

assert_executable "$SCRIPT" "tmux-status-timezone should be executable"

tmp_dir="$(test_make_temp_dir)"
test_register_temp_cleanup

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

assert_file_contains "set-option -gq @dotfiles_status_timezone America/Los_Angeles" "$tmux_calls" "set should store the timezone option"
assert_file_contains "set-option -guq @dotfiles_status_timezone_label" "$tmux_calls" "set should clear custom label by default"
assert_file_contains "refresh-client -S" "$tmux_calls" "set should refresh tmux status"
assert_file_not_contains "set-environment" "$tmux_calls" "set should not mutate tmux environment"
assert_file_not_contains "set-environment -g TZ" "$tmux_calls" "set should not mutate global TZ"

: >"$tmux_calls"
PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    "$SCRIPT" cst >/dev/null

assert_file_contains "set-option -gq @dotfiles_status_timezone Asia/Taipei" "$tmux_calls" "abbreviation should resolve to timezone"
assert_file_contains "set-option -gq @dotfiles_status_timezone_label CST" "$tmux_calls" "abbreviation should keep label"
assert_file_not_contains "set-environment" "$tmux_calls" "abbreviation should not mutate tmux environment"
assert_file_not_contains "set-environment -g TZ" "$tmux_calls" "abbreviation should not mutate global TZ"

: >"$tmux_calls"
PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    "$SCRIPT" Taiwan Standard Time >/dev/null

assert_file_contains "set-option -gq @dotfiles_status_timezone Asia/Taipei" "$tmux_calls" "timezone alias should resolve to timezone"
assert_file_contains "set-option -gq @dotfiles_status_timezone_label CST" "$tmux_calls" "timezone alias should keep label"
assert_file_not_contains "set-environment" "$tmux_calls" "timezone alias should not mutate tmux environment"
assert_file_not_contains "set-environment -g TZ" "$tmux_calls" "timezone alias should not mutate global TZ"

: >"$tmux_calls"
PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    "$SCRIPT" Central Standard Time >/dev/null

assert_file_contains "set-option -gq @dotfiles_status_timezone America/Chicago" "$tmux_calls" "central alias should resolve to timezone"
assert_file_contains "set-option -gq @dotfiles_status_timezone_label CT" "$tmux_calls" "central alias should use CT label"
assert_file_not_contains "set-environment" "$tmux_calls" "central alias should not mutate tmux environment"
assert_file_not_contains "set-environment -g TZ" "$tmux_calls" "central alias should not mutate global TZ"

: >"$tmux_calls"
PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    TMUX_STATUS_TIMEZONE_ZONEINFO_DIRS="$tmp_dir/zoneinfo" \
    "$SCRIPT" xst >/dev/null

assert_file_contains "set-option -gq @dotfiles_status_timezone Example/Only" "$tmux_calls" "zoneinfo abbreviation should resolve to timezone"
assert_file_contains "set-option -gq @dotfiles_status_timezone_label XST" "$tmux_calls" "zoneinfo abbreviation should use label"
assert_file_not_contains "set-environment" "$tmux_calls" "zoneinfo abbreviation should not mutate tmux environment"
assert_file_not_contains "set-environment -g TZ" "$tmux_calls" "zoneinfo abbreviation should not mutate global TZ"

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
assert_file_contains "ambiguous timezone abbreviation" "$tmp_dir/ambiguous.err" "ambiguous abbreviation should explain failure"
assert_file_not_contains "set-option -gq @dotfiles_status_timezone" "$tmux_calls" "ambiguous abbreviation should not update timezone"

: >"$tmux_calls"
PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    "$SCRIPT" Asia/Tokyo JST >/dev/null

assert_file_contains "set-option -gq @dotfiles_status_timezone Asia/Tokyo" "$tmux_calls" "status should reuse stored timezone"
assert_file_contains "set-option -gq @dotfiles_status_timezone_label JST" "$tmux_calls" "status should derive stored label"
assert_file_not_contains "set-environment" "$tmux_calls" "status should not mutate tmux environment"
assert_file_not_contains "set-environment -g TZ" "$tmux_calls" "status should not mutate global TZ"

: >"$tmux_calls"
PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    "$SCRIPT" PT >/dev/null

assert_file_contains "set-option -gq @dotfiles_status_timezone America/Los_Angeles" "$tmux_calls" "label command should set timezone"
assert_file_contains "set-option -gq @dotfiles_status_timezone_label PT" "$tmux_calls" "label command should set custom label"
assert_file_not_contains "set-environment" "$tmux_calls" "label command should not mutate tmux environment"
assert_file_not_contains "set-environment -g TZ" "$tmux_calls" "label command should not mutate global TZ"

: >"$tmux_calls"
PATH="$tmp_dir/bin:$PATH" \
    TMUX_STATUS_TIMEZONE_TEST_LOG="$tmux_calls" \
    "$SCRIPT" unset >/dev/null

assert_file_contains "set-option -guq @dotfiles_status_timezone" "$tmux_calls" "clear should unset timezone"
assert_file_contains "set-option -guq @dotfiles_status_timezone_label" "$tmux_calls" "clear should unset label"
assert_file_not_contains "set-environment" "$tmux_calls" "clear should not mutate tmux environment"
assert_file_not_contains "set-environment -g TZ" "$tmux_calls" "clear should not mutate global TZ"

echo "tmux_status_timezone_test: ok"
