#!/bin/sh
########################################
# 共通環境設定ロジック
########################################
# bash_env.sh と claude_env.sh から source される共有コード。
# POSIX sh 互換で記述する。

dotfiles_env_paths="${DOTFILES_ENV_COMMON_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}}/env-paths.sh"
if [ -r "$dotfiles_env_paths" ]; then
    # shellcheck disable=SC1090
    . "$dotfiles_env_paths"
else
    if [ -z "${XDG_CONFIG_HOME:-}" ]; then
        export XDG_CONFIG_HOME="$HOME/.config"
    fi
    if [ -z "${XDG_CACHE_HOME:-}" ]; then
        export XDG_CACHE_HOME="$HOME/.cache"
    fi
fi
unset dotfiles_env_paths

dotfiles_npm_token_helper="${DOTFILES_ENV_COMMON_DIR:-$XDG_CONFIG_HOME}/npm-token-cache.sh"
if [ -r "$dotfiles_npm_token_helper" ]; then
    # shellcheck disable=SC1090
    . "$dotfiles_npm_token_helper"
    dotfiles_setup_npm_token
fi
unset dotfiles_npm_token_helper
