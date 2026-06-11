#!/usr/bin/env bash

DOTFILES_HOOK_PREVIOUS_CONFIG_KEY="${DOTFILES_HOOK_PREVIOUS_CONFIG_KEY:-dotfiles.previousHooksPath}"

dotfiles_hook_canonical_path() {
    local path="$1"

    if command -v realpath >/dev/null 2>&1; then
        realpath "$path" 2>/dev/null && return 0
    fi

    if command -v python3 >/dev/null 2>&1; then
        python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$path" 2>/dev/null && return 0
    fi

    (
        cd -P "$(dirname "$path")" >/dev/null 2>&1 || return 1
        printf '%s/%s\n' "$PWD" "$(basename "$path")"
    )
}

dotfiles_hook_repo_hook_path() {
    local hook_name="$1"
    local common_dir

    common_dir="$(git rev-parse --git-common-dir 2>/dev/null || true)"
    if [[ -n "$common_dir" ]]; then
        common_dir="$(dotfiles_hook_canonical_path "$common_dir")"
        printf '%s/hooks/%s\n' "$common_dir" "$hook_name"
        return 0
    fi

    if [[ -n "${GIT_DIR:-}" ]]; then
        printf '%s/hooks/%s\n' "${GIT_DIR%/}" "$hook_name"
    fi
}

dotfiles_hook_previous_hook_path() {
    local hook_name="$1"
    local hooks_path

    hooks_path="$(git config --global --type=path --get "$DOTFILES_HOOK_PREVIOUS_CONFIG_KEY" 2>/dev/null || true)"
    [[ -n "$hooks_path" ]] || return 0
    printf '%s/%s\n' "${hooks_path%/}" "$hook_name"
}

dotfiles_hook_run_path() {
    local self_path="$1"
    local hook_path="$2"
    local hook_label="$3"
    shift 3

    local canonical_self_path target_path

    [[ -n "$hook_path" ]] || return 0

    if [[ "$hook_label" == "previous" && ! -e "$hook_path" ]]; then
        echo "[WARNING] Previous hooksPath hook not found. Skipping: $hook_path" >&2
        return 0
    fi

    if [[ ! -x "$hook_path" ]]; then
        if [[ "$hook_label" == "previous" ]]; then
            echo "[WARNING] Previous hooksPath hook is not executable. Skipping: $hook_path" >&2
        fi
        return 0
    fi

    canonical_self_path="$(dotfiles_hook_canonical_path "$self_path")"
    target_path="$(dotfiles_hook_canonical_path "$hook_path")"
    [[ "$target_path" != "$canonical_self_path" ]] || return 0

    "$hook_path" "$@"
}
