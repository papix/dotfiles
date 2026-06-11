#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
TMUX_KEYS_CONF="$ROOT_DIR/config/tmux/keys.conf"
BREAK_PANE_SCRIPT="$ROOT_DIR/config/zsh/functions/tmux-break-pane-with-window-name-refresh"

assert_contains() {
    local needle="$1"
    local haystack="$2"
    local message="$3"

    if [[ "$haystack" != *"$needle"* ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  expected to contain: ${needle}" >&2
        echo "  actual            : ${haystack}" >&2
        return 1
    fi
}

if [[ ! -x "$BREAK_PANE_SCRIPT" ]]; then
    echo "ASSERTION FAILED: expected executable file $BREAK_PANE_SCRIPT" >&2
    exit 1
fi

tmux_binding="$(grep -F 'bind ! run-shell' "$TMUX_KEYS_CONF" || true)"
assert_contains 'tmux-break-pane-with-window-name-refresh \"#{pane_id}\" \"#{session_id}\" \"#{client_name}\"' "$tmux_binding" "prefix+! should refresh window names after break-pane"
tmux_o_binding="$(grep -F 'bind o run-shell' "$TMUX_KEYS_CONF" || true)"
assert_contains 'tmux-break-pane-with-window-name-refresh \"#{pane_id}\" \"#{session_id}\" \"#{client_name}\"' "$tmux_o_binding" "prefix+o should refresh window names after break-pane"

tmp_root="$(mktemp -d)"
trap 'rm -rf "$tmp_root"' EXIT

fake_bin="$tmp_root/bin"
home_dir="$tmp_root/home"
config_home="$tmp_root/config"
log_file="$tmp_root/helper.log"
mkdir -p "$fake_bin" "$home_dir" "$config_home/zsh/functions"

cat >"$fake_bin/tmux" <<'FAKE_TMUX'
#!/usr/bin/env bash
set -euo pipefail

printf 'tmux:%s\n' "$*" >>"$TMUX_HELPER_LOG"

if [[ "$1" == "display-message" && "$2" == "-p" && "$3" == "-t" && "$5" == "#{window_id}" ]]; then
    printf '@old\n'
    exit 0
fi

if [[ "$1" == "break-pane" && "$2" == "-P" && "$3" == "-F" && "$4" == "#{window_id}" && "$5" == "-s" ]]; then
    printf '@new\n'
    exit 0
fi

exit 0
FAKE_TMUX

cat >"$config_home/zsh/functions/tmux-git-window-name" <<'WINDOW_NAME'
function tmux_git_window_name_refresh_window() {
    printf 'refresh:%s\n' "$1" >>"$TMUX_HELPER_LOG"
}
WINDOW_NAME

cat >"$config_home/zsh/functions/tmux-status-line-refresh" <<'STATUS_REFRESH'
#!/usr/bin/env zsh
set -euo pipefail

printf 'status:%s:%s\n' "${1:-}" "${2:-}" >>"$TMUX_HELPER_LOG"
STATUS_REFRESH

chmod +x "$fake_bin/tmux" "$config_home/zsh/functions/tmux-status-line-refresh"

PATH="$fake_bin:$PATH" \
    HOME="$home_dir" \
    XDG_CONFIG_HOME="$config_home" \
    TMUX_HELPER_LOG="$log_file" \
    "$BREAK_PANE_SCRIPT" "%source" "@session" "/dev/pts/1"

helper_log="$(cat "$log_file")"
assert_contains 'tmux:display-message -p -t %source #{window_id}' "$helper_log" "script should resolve the old window"
assert_contains 'tmux:break-pane -P -F #{window_id} -s %source' "$helper_log" "script should create a new window from the pane"
assert_contains 'refresh:@old' "$helper_log" "script should refresh the old window name"
assert_contains 'refresh:@new' "$helper_log" "script should refresh the new window name"
assert_contains 'status:@session:/dev/pts/1' "$helper_log" "script should refresh status line after renaming"

echo "break_pane_window_name_test: ok"
