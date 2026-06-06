#!/usr/bin/env zsh
########################################
# 環境と外部ツール
########################################
# 依存: 00-init.zsh (COMMAND_CACHEのため)

# mise (ツールバージョン管理)
if [[ -n "$COMMAND_CACHE[mise]" ]]; then
    eval "$(mise activate zsh)"
fi

# direnv
if [[ -n "$COMMAND_CACHE[direnv]" ]]; then
    function __dotfiles_direnv_export() {
        local direnv_exports=""

        # ネストしたシェル起動時に出る unloading ノイズだけを抑制し、
        # それ以外の direnv メッセージはそのまま表示する
        direnv_exports="$(direnv export zsh 2> >(grep -Fvx 'direnv: unloading' >&2))" || return 1
        eval "$direnv_exports"
    }

    function __dotfiles_direnv_hook() {
        trap -- '' SIGINT
        __dotfiles_direnv_export || true
        trap - SIGINT
    }

    typeset -ag precmd_functions
    if (( ! ${precmd_functions[(I)__dotfiles_direnv_hook]} )); then
        precmd_functions=(__dotfiles_direnv_hook $precmd_functions)
    fi

    typeset -ag chpwd_functions
    if (( ! ${chpwd_functions[(I)__dotfiles_direnv_hook]} )); then
        chpwd_functions=(__dotfiles_direnv_hook $chpwd_functions)
    fi
fi

# Homebrew補完
function __dotfiles_prepend_completion_fpath() {
    local zsh_completion_dir
    zsh_completion_dir="${${(%):-%x}:A:h}/completions"
    typeset -gx -U fpath
    fpath=(
        ${zsh_completion_dir}(N-/)
        ${fpath}
    )

    if [[ -n "$COMMAND_CACHE[brew]" ]]; then
        local brew_prefix
        brew_prefix="$(brew --prefix 2>/dev/null || true)"
        if [[ -n "$brew_prefix" ]]; then
            fpath=(
                ${brew_prefix}/share/zsh/site-functions(N-/)
                ${brew_prefix}/share/zsh-completions(N-/)
                ${fpath}
            )
        fi
    fi
}

__dotfiles_prepend_completion_fpath
unfunction __dotfiles_prepend_completion_fpath

# BASH_ENV 設定（非インタラクティブ bash 用）
if [[ -z "$BASH_ENV" && -f "${XDG_CONFIG_HOME:-$HOME/.config}/bash_env.sh" ]]; then
    export BASH_ENV="${XDG_CONFIG_HOME:-$HOME/.config}/bash_env.sh"
fi

function __dotfiles_npm_token_cache_path() {
    print -r -- "${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/npm-token"
}

function __dotfiles_npm_token_from_gh_enabled() {
    case "${DOTFILES_ENABLE_NPM_TOKEN_FROM_GH:-}" in
        1 | true | TRUE | yes | YES | on | ON)
            return 0
            ;;
    esac

    return 1
}

function __dotfiles_file_age_seconds() {
    local target_file="$1"
    local now_epoch mtime

    now_epoch="$(date +%s)"
    mtime="$(stat -c %Y "$target_file" 2>/dev/null || stat -f %m "$target_file" 2>/dev/null || print -r -- 0)"
    [[ "$mtime" -gt 0 ]] 2>/dev/null || return 1
    print -r -- "$((now_epoch - mtime))"
}

function __dotfiles_write_secret_cache() {
    local cache_file="$1"
    local secret_value="$2"
    local temp_file=""
    local old_umask

    mkdir -p "${cache_file:h}"
    old_umask="$(umask)"
    umask 077
    temp_file="$(mktemp "${cache_file}.XXXXXX")" || {
        umask "$old_umask"
        return 1
    }
    if ! print -n -- "$secret_value" >"$temp_file"; then
        rm -f "$temp_file"
        umask "$old_umask"
        return 1
    fi
    chmod 600 "$temp_file" 2>/dev/null || true
    if ! mv -f "$temp_file" "$cache_file"; then
        rm -f "$temp_file"
        umask "$old_umask"
        return 1
    fi
    chmod 600 "$cache_file" 2>/dev/null || true
    umask "$old_umask"
}

function __dotfiles_load_npm_token_from_cache() {
    local token_cache=""

    token_cache="$(__dotfiles_npm_token_cache_path)"
    [[ -f "$token_cache" ]] || return 1

    export NPM_TOKEN="$(<"$token_cache")"
}

function __dotfiles_refresh_npm_token_cache_from_gh() {
    local token_cache=""
    local need_refresh=0
    local token=""
    local cache_age_seconds=""

    [[ -n "${COMMAND_CACHE[gh]:-}" ]] || return 1

    token_cache="$(__dotfiles_npm_token_cache_path)"
    if [[ ! -f "$token_cache" ]]; then
        need_refresh=1
    else
        cache_age_seconds="$(__dotfiles_file_age_seconds "$token_cache" 2>/dev/null || print -r -- 999999999)"
        if [[ "$cache_age_seconds" -gt 86400 ]]; then
            need_refresh=1
        fi
    fi

    ((need_refresh)) || return 1

    token="$(gh auth token 2>/dev/null)" || return 1
    [[ -n "$token" ]] || return 1

    __dotfiles_write_secret_cache "$token_cache" "$token"
    return 0
}

# NPM_TOKEN はローカル環境変数を優先し、gh token 利用は明示 opt-in のみ有効化する
if [[ -z "${NPM_TOKEN:-}" ]] && __dotfiles_npm_token_from_gh_enabled; then
    __dotfiles_refresh_npm_token_cache_from_gh ||
        __dotfiles_load_npm_token_from_cache ||
        true
    [[ -n "${NPM_TOKEN:-}" ]] || __dotfiles_load_npm_token_from_cache || true
fi
