#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT_DIR/bin/iterm-notify"

assert_eq() {
    local expected="$1"
    local actual="$2"
    local message="$3"

    if [[ "$expected" != "$actual" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected bytes: $(printf '%s' "$expected" | od -An -tx1 -v | tr -d '\n' | sed 's/^ *//')" >&2
        echo "  actual bytes  : $(printf '%s' "$actual" | od -An -tx1 -v | tr -d '\n' | sed 's/^ *//')" >&2
        exit 1
    fi
}

assert_contains() {
    local needle="$1"
    local text="$2"
    local message="$3"

    if ! printf '%s\n' "$text" | grep -F -- "$needle" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected to contain: $needle" >&2
        echo "  actual            : $text" >&2
        exit 1
    fi
}

assert_not_contains() {
    local needle="$1"
    local text="$2"
    local message="$3"

    if printf '%s\n' "$text" | grep -F -- "$needle" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected not to contain: $needle" >&2
        echo "  actual                : $text" >&2
        exit 1
    fi
}

assert_empty() {
    local text="$1"
    local message="$2"

    if [[ -n "$text" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected empty output" >&2
        echo "  actual         : $text" >&2
        exit 1
    fi
}

if [[ ! -x "$SCRIPT" ]]; then
    echo "ASSERTION FAILED: iterm-notify script must exist and be executable" >&2
    exit 1
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

plain_output="$(env -u TMUX "$SCRIPT" --print "build done")"
assert_eq $'\033]9;build done\007' "$plain_output" "plain notification should use iTerm2 OSC 9"

tmux_output="$(TMUX=/tmp/tmux "$SCRIPT" --print "build done")"
assert_eq $'\033Ptmux;\033\033]9;build done\007\033\\' "$tmux_output" "tmux notification should use DCS passthrough"

title_output="$(env -u TMUX "$SCRIPT" --print --title "Deploy" "finished")"
assert_eq $'\033]9;Deploy: finished\007' "$title_output" "title should prefix message body"

stdin_output="$(printf 'line1\nline2\033\007' | env -u TMUX "$SCRIPT" --print --stdin)"
assert_eq $'\033]9;line1 line2\007' "$stdin_output" "stdin body should be sanitized"

default_output="$(env -u TMUX "$SCRIPT" --print)"
assert_eq $'\033]9;done\007' "$default_output" "default message should be done"

help_output="$("$SCRIPT" --help)"
assert_contains "Usage: iterm-notify" "$help_output" "help should show usage"

fake_bin="$tmp_dir/bin"
tmux_log="$tmp_dir/tmux.log"
tty_output="$tmp_dir/tty-output"
tty_capture="$tmp_dir/tty-capture"
mkdir -p "$fake_bin"

cat >"$fake_bin/tmux" <<'FAKE_TMUX'
#!/usr/bin/env bash
set -euo pipefail

printf '%s\n' "$*" >>"$ITERM_NOTIFY_TMUX_LOG"

if [[ "${1:-}" == "display-message" ]]; then
    case "${*: -1}" in
    '#{window_flags}')
        printf '%s\n' "${ITERM_NOTIFY_FAKE_WINDOW_FLAGS:--}"
        ;;
    '#{window_id}')
        printf '%s\n' "${ITERM_NOTIFY_FAKE_WINDOW_ID:-@7}"
        ;;
    esac
fi
FAKE_TMUX
chmod +x "$fake_bin/tmux"

mkfifo "$tty_output"
cat "$tty_output" >"$tty_capture" &
tty_reader_pid="$!"
ITERM_NOTIFY_TMUX_LOG="$tmux_log" \
    ITERM_NOTIFY_TTY_PATH="$tty_output" \
    TMUX=/tmp/tmux \
    TMUX_PANE=%7 \
    PATH="$fake_bin:$PATH" \
    "$SCRIPT" "build done"
wait "$tty_reader_pid"

tmux_log_output="$(cat "$tmux_log")"
assert_contains 'set-option -w -q -t @7 @tmux_alert_notified 1' "$tmux_log_output" "background tmux window should be highlighted"
assert_eq $'\033Ptmux;\033\033]9;build done\007\033\\' "$(cat "$tty_capture")" "terminal fallback should write the tmux notification sequence"

regular_tty_path="$tmp_dir/not-a-tty"
printf 'keep\n' >"$regular_tty_path"
if ITERM_NOTIFY_TTY_PATH="$regular_tty_path" env -u TMUX "$SCRIPT" "blocked" >/dev/null 2>&1; then
    echo "ASSERTION FAILED: regular files should not be accepted as terminal paths" >&2
    exit 1
fi
assert_eq $'keep\n' "$(cat "$regular_tty_path")"$'\n' "regular terminal fallback path should not be overwritten"

missing_tty_output="$(ITERM_NOTIFY_TTY_PATH="$tmp_dir/missing/tty" env -u TMUX "$SCRIPT" "build done" 2>&1)"
assert_empty "$missing_tty_output" "missing terminal should be a quiet best-effort success"

if [[ -c /dev/full ]]; then
    full_tty_output="$(ITERM_NOTIFY_TTY_PATH=/dev/full env -u TMUX "$SCRIPT" "build done" 2>&1)"
    assert_empty "$full_tty_output" "failed terminal writes should be a quiet best-effort success"
fi

: >"$tmux_log"
ITERM_NOTIFY_TMUX_LOG="$tmux_log" \
    ITERM_NOTIFY_TTY_PATH=/dev/null \
    ITERM_NOTIFY_FAKE_WINDOW_FLAGS='*' \
    TMUX=/tmp/tmux \
    TMUX_PANE=%7 \
    PATH="$fake_bin:$PATH" \
    "$SCRIPT" "current window"

tmux_current_log_output="$(cat "$tmux_log")"
assert_not_contains '@tmux_alert_notified 1' "$tmux_current_log_output" "current tmux window should not keep a stale highlight"

echo "iterm_notify_test: ok"
