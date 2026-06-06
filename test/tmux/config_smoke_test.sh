#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
TMUX_CONF="$ROOT_DIR/config/tmux.conf"

if ! command -v tmux >/dev/null 2>&1; then
    echo "ASSERTION FAILED: tmux not found" >&2
    exit 1
fi

tmp_config="$(mktemp)"
socket_name="dotfiles-smoke-$$"
trap 'rm -f "$tmp_config"; tmux -L "$socket_name" kill-server >/dev/null 2>&1 || true' EXIT

# TPM未インストール環境でも設定ロード可否を検証できるよう、plugin起動行を除外した一時設定でsmoke testを行う
grep -Fv "run '~/.tmux/plugins/tpm/tpm'" "$TMUX_CONF" >"$tmp_config"

tmux -L "$socket_name" -f "$tmp_config" new-session -d -s smoke

bell_action="$(tmux -L "$socket_name" show -gv bell-action)"
if [[ "$bell_action" != "any" ]]; then
    echo "ASSERTION FAILED: expected bell-action=any, got '$bell_action'" >&2
    exit 1
fi

monitor_bell="$(tmux -L "$socket_name" show -wgv monitor-bell)"
if [[ "$monitor_bell" != "on" ]]; then
    echo "ASSERTION FAILED: expected monitor-bell=on, got '$monitor_bell'" >&2
    exit 1
fi

allow_passthrough="$(tmux -L "$socket_name" show -wgv allow-passthrough)"
if [[ "$allow_passthrough" != "all" ]]; then
    echo "ASSERTION FAILED: expected allow-passthrough=all, got '$allow_passthrough'" >&2
    exit 1
fi

base_index="$(tmux -L "$socket_name" show -gv base-index)"
if [[ "$base_index" != "1" ]]; then
    echo "ASSERTION FAILED: expected base-index=1, got '$base_index'" >&2
    exit 1
fi

renumber_windows="$(tmux -L "$socket_name" show -gv renumber-windows)"
if [[ "$renumber_windows" != "on" ]]; then
    echo "ASSERTION FAILED: expected renumber-windows=on, got '$renumber_windows'" >&2
    exit 1
fi

new_window_binding="$(tmux -L "$socket_name" list-keys -T prefix c)"
if [[ "$new_window_binding" != *'new-window -a -c "#{pane_current_path}"'* ]]; then
    echo "ASSERTION FAILED: expected prefix+c to create a window after the current window" >&2
    echo "  actual: $new_window_binding" >&2
    exit 1
fi

pane_break_binding="$(tmux -L "$socket_name" list-keys -T prefix o 2>/dev/null || true)"
if [[ "$pane_break_binding" != *"break-pane"* ]]; then
    echo "ASSERTION FAILED: expected prefix+o to run break-pane, got '$pane_break_binding'" >&2
    exit 1
fi

terminal_overrides="$(tmux -L "$socket_name" show -sgv terminal-overrides)"
if [[ "$terminal_overrides" != *'xterm*:Ms=\E]52;c;%p2%s\007'* ]]; then
    echo "ASSERTION FAILED: expected terminal-overrides to include mosh-compatible OSC52 Ms, got '$terminal_overrides'" >&2
    exit 1
fi

tmux -L "$socket_name" kill-server

echo "config_smoke_test: ok"
