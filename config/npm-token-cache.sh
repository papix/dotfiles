#!/bin/sh
########################################
# NPM token cache helper
########################################
# POSIX sh 互換。env-common.sh と zsh/10-env.zsh から source される。

dotfiles_npm_token_cache_path() {
    printf '%s\n' "${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/npm-token"
}

dotfiles_npm_token_from_gh_enabled() {
    case "${DOTFILES_ENABLE_NPM_TOKEN_FROM_GH:-}" in
    1 | true | TRUE | yes | YES | on | ON) return 0 ;;
    *) return 1 ;;
    esac
}

dotfiles_file_age_seconds() {
    dotfiles_target_file="$1"
    dotfiles_now_epoch="$(date +%s)"
    dotfiles_mtime="$(stat -c %Y "$dotfiles_target_file" 2>/dev/null || stat -f %m "$dotfiles_target_file" 2>/dev/null || printf '0')"

    [ "$dotfiles_mtime" -gt 0 ] 2>/dev/null || return 1
    printf '%s\n' "$((dotfiles_now_epoch - dotfiles_mtime))"
}

dotfiles_write_secret_cache() {
    dotfiles_cache_file="$1"
    dotfiles_secret_value="$2"
    dotfiles_cache_dir="$(dirname "$dotfiles_cache_file")"
    dotfiles_temp_file=""
    dotfiles_old_umask="$(umask)"

    mkdir -p "$dotfiles_cache_dir"
    umask 077
    dotfiles_temp_file="$(mktemp "${dotfiles_cache_file}.XXXXXX")" || {
        umask "$dotfiles_old_umask"
        return 1
    }
    if ! printf '%s' "$dotfiles_secret_value" >"$dotfiles_temp_file"; then
        rm -f "$dotfiles_temp_file"
        umask "$dotfiles_old_umask"
        return 1
    fi
    chmod 600 "$dotfiles_temp_file" || {
        rm -f "$dotfiles_temp_file"
        umask "$dotfiles_old_umask"
        return 1
    }
    if ! mv -f "$dotfiles_temp_file" "$dotfiles_cache_file"; then
        rm -f "$dotfiles_temp_file"
        umask "$dotfiles_old_umask"
        return 1
    fi
    chmod 600 "$dotfiles_cache_file" || {
        umask "$dotfiles_old_umask"
        return 1
    }
    umask "$dotfiles_old_umask"
}

dotfiles_load_npm_token_from_cache() {
    dotfiles_cache_file="$(dotfiles_npm_token_cache_path)"
    [ -f "$dotfiles_cache_file" ] || return 1
    [ ! -L "$dotfiles_cache_file" ] || return 1
    chmod 600 "$dotfiles_cache_file" || return 1
    NPM_TOKEN="$(cat "$dotfiles_cache_file")"
    export NPM_TOKEN
}

dotfiles_refresh_npm_token_cache_from_gh() {
    dotfiles_cache_age_seconds=""

    if ! command -v gh >/dev/null 2>&1; then
        return 1
    fi

    dotfiles_cache_file="$(dotfiles_npm_token_cache_path)"
    dotfiles_need_refresh=0
    if [ ! -f "$dotfiles_cache_file" ]; then
        dotfiles_need_refresh=1
    else
        dotfiles_cache_age_seconds="$(dotfiles_file_age_seconds "$dotfiles_cache_file" 2>/dev/null || printf '999999999')"
        if [ "$dotfiles_cache_age_seconds" -gt 86400 ]; then
            dotfiles_need_refresh=1
        fi
    fi
    if [ "$dotfiles_need_refresh" -ne 1 ]; then
        return 1
    fi

    dotfiles_token="$(gh auth token 2>/dev/null)" || return 1
    [ -n "$dotfiles_token" ] || return 1
    dotfiles_write_secret_cache "$dotfiles_cache_file" "$dotfiles_token"
}

dotfiles_setup_npm_token() {
    # NPM_TOKEN はローカル環境変数を優先し、gh token 利用は明示 opt-in のみ有効化する
    if [ -z "${NPM_TOKEN:-}" ] && dotfiles_npm_token_from_gh_enabled; then
        dotfiles_refresh_npm_token_cache_from_gh ||
            dotfiles_load_npm_token_from_cache ||
            true
        [ -n "${NPM_TOKEN:-}" ] || dotfiles_load_npm_token_from_cache || true
    fi
}
