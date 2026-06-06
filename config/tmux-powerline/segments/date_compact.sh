#!/usr/bin/env bash
# shellcheck shell=bash
# JST/任意タイムゾーンの月日+時刻セグメント。

TMUX_POWERLINE_SEG_DATE_COMPACT_FORMAT="${TMUX_POWERLINE_SEG_DATE_COMPACT_FORMAT:-%m/%d %H:%M}"
TMUX_POWERLINE_SEG_DATE_COMPACT_JST_TZ="${TMUX_POWERLINE_SEG_DATE_COMPACT_JST_TZ:-Asia/Tokyo}"
TMUX_POWERLINE_SEG_DATE_COMPACT_UTC_TZ="${TMUX_POWERLINE_SEG_DATE_COMPACT_UTC_TZ:-UTC}"
TMUX_POWERLINE_SEG_DATE_COMPACT_SECONDARY_TZ="${TMUX_POWERLINE_SEG_DATE_COMPACT_SECONDARY_TZ:-$TMUX_POWERLINE_SEG_DATE_COMPACT_UTC_TZ}"
TMUX_POWERLINE_SEG_DATE_COMPACT_SECONDARY_LABEL="${TMUX_POWERLINE_SEG_DATE_COMPACT_SECONDARY_LABEL:-}"
TMUX_POWERLINE_SEG_DATE_COMPACT_TMUX_TZ_OPTION="${TMUX_POWERLINE_SEG_DATE_COMPACT_TMUX_TZ_OPTION:-@dotfiles_status_timezone}"
TMUX_POWERLINE_SEG_DATE_COMPACT_TMUX_LABEL_OPTION="${TMUX_POWERLINE_SEG_DATE_COMPACT_TMUX_LABEL_OPTION:-@dotfiles_status_timezone_label}"

generate_segmentrc() {
    read -r -d '' rccontents <<EORC
# date(1) に渡す月日+時刻フォーマット。
export TMUX_POWERLINE_SEG_DATE_COMPACT_FORMAT="${TMUX_POWERLINE_SEG_DATE_COMPACT_FORMAT}"
export TMUX_POWERLINE_SEG_DATE_COMPACT_JST_TZ="${TMUX_POWERLINE_SEG_DATE_COMPACT_JST_TZ}"
export TMUX_POWERLINE_SEG_DATE_COMPACT_UTC_TZ="${TMUX_POWERLINE_SEG_DATE_COMPACT_UTC_TZ}"
export TMUX_POWERLINE_SEG_DATE_COMPACT_SECONDARY_TZ="${TMUX_POWERLINE_SEG_DATE_COMPACT_SECONDARY_TZ}"
export TMUX_POWERLINE_SEG_DATE_COMPACT_SECONDARY_LABEL="${TMUX_POWERLINE_SEG_DATE_COMPACT_SECONDARY_LABEL}"
export TMUX_POWERLINE_SEG_DATE_COMPACT_TMUX_TZ_OPTION="${TMUX_POWERLINE_SEG_DATE_COMPACT_TMUX_TZ_OPTION}"
export TMUX_POWERLINE_SEG_DATE_COMPACT_TMUX_LABEL_OPTION="${TMUX_POWERLINE_SEG_DATE_COMPACT_TMUX_LABEL_OPTION}"
EORC
    echo "$rccontents"
}

__date_compact_render_timezone() {
    local timezone="$1"
    local label="$2"
    local value=""

    value="$(TZ="$timezone" date +"$TMUX_POWERLINE_SEG_DATE_COMPACT_FORMAT" 2>/dev/null)" || return 1

    printf "%s %s" "$label" "$value"
}

__date_compact_render_secondary_timezone() {
    local timezone="$1"
    local label="$2"

    if [[ -z "$label" ]]; then
        label="$(TZ="$timezone" date +"%Z" 2>/dev/null)" || return 1
    fi

    __date_compact_render_timezone "$timezone" "$label"
}

__date_compact_tmux_option_value() {
    local option_name="$1"

    command -v tmux >/dev/null 2>&1 || return 1
    tmux show-option -gqv "$option_name" 2>/dev/null || return 1
}

__date_compact_secondary_timezone() {
    local timezone=""

    timezone="$(__date_compact_tmux_option_value "$TMUX_POWERLINE_SEG_DATE_COMPACT_TMUX_TZ_OPTION" || true)"
    if [[ -n "$timezone" ]]; then
        printf '%s\n' "$timezone"
        return 0
    fi

    printf '%s\n' "$TMUX_POWERLINE_SEG_DATE_COMPACT_SECONDARY_TZ"
}

__date_compact_secondary_label() {
    local label=""

    label="$(__date_compact_tmux_option_value "$TMUX_POWERLINE_SEG_DATE_COMPACT_TMUX_LABEL_OPTION" || true)"
    if [[ -n "$label" ]]; then
        printf '%s\n' "$label"
        return 0
    fi

    printf '%s\n' "$TMUX_POWERLINE_SEG_DATE_COMPACT_SECONDARY_LABEL"
}

run_segment() {
    local jst_segment=""
    local secondary_segment=""
    local secondary_timezone=""
    local secondary_label=""

    jst_segment="$(__date_compact_render_timezone "$TMUX_POWERLINE_SEG_DATE_COMPACT_JST_TZ" "JST")" || return 1
    secondary_timezone="$(__date_compact_secondary_timezone)" || return 1
    secondary_label="$(__date_compact_secondary_label)" || return 1
    secondary_segment="$(__date_compact_render_secondary_timezone "$secondary_timezone" "$secondary_label")" || return 1

    printf "%s / %s" "$jst_segment" "$secondary_segment"

    return 0
}
