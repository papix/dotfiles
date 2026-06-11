#!/usr/bin/env bash
set -euo pipefail

function setup_config_home() {
    printf '%s\n' "${XDG_CONFIG_HOME:-${HOME}/.config}"
}

function setup_cache_home() {
    printf '%s\n' "${XDG_CACHE_HOME:-${HOME}/.cache}"
}

function setup_state_home() {
    printf '%s\n' "${XDG_STATE_HOME:-${HOME}/.local/state}"
}
