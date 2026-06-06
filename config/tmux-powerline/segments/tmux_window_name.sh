#!/usr/bin/env bash
# shellcheck shell=bash
# Current tmux window name segment

TMUX_POWERLINE_SEG_TMUX_WINDOW_NAME_MAX_LEN="${TMUX_POWERLINE_SEG_TMUX_WINDOW_NAME_MAX_LEN:-60}"
TMUX_POWERLINE_SEG_TMUX_WINDOW_NAME_TRUNCATE_SYMBOL="${TMUX_POWERLINE_SEG_TMUX_WINDOW_NAME_TRUNCATE_SYMBOL:-…}"

generate_segmentrc() {
    read -r -d '' rccontents <<EORC
# Max window name length
# export TMUX_POWERLINE_SEG_TMUX_WINDOW_NAME_MAX_LEN="${TMUX_POWERLINE_SEG_TMUX_WINDOW_NAME_MAX_LEN}"
# Window name truncate symbol
# export TMUX_POWERLINE_SEG_TMUX_WINDOW_NAME_TRUNCATE_SYMBOL="${TMUX_POWERLINE_SEG_TMUX_WINDOW_NAME_TRUNCATE_SYMBOL}"
EORC
    echo "$rccontents"
}

__truncate_window_name() {
    local window_name="$1"
    local max_len="$TMUX_POWERLINE_SEG_TMUX_WINDOW_NAME_MAX_LEN"
    local trunc_symbol="$TMUX_POWERLINE_SEG_TMUX_WINDOW_NAME_TRUNCATE_SYMBOL"

    if [[ "$max_len" =~ ^[0-9]+$ ]] && ((max_len > 0)) && ((${#window_name} > max_len)); then
        window_name=${window_name:0:$((max_len - ${#trunc_symbol}))}
        window_name="${window_name}${trunc_symbol}"
    fi

    echo -n "$window_name"
}

run_segment() {
    local window_name

    window_name="$(tmux display-message -p '#{@tmux_window_full_name}' 2>/dev/null || true)"

    if [[ -z "$window_name" ]]; then
        window_name="$(tmux display-message -p '#W' 2>/dev/null || true)"
    fi

    [[ -n "$window_name" ]] || return

    __truncate_window_name "$window_name"
}
