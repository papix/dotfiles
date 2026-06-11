#!/usr/bin/env sh
# Husky Git hooks 用の初期化スクリプト
#
# 注意: このファイルは Husky によって source されるため、
# set -eu は使用しない（他のフックに影響を与えるため）

dotfiles_env_paths="${XDG_CONFIG_HOME:-$HOME/.config}/env-paths.sh"
if [ -r "$dotfiles_env_paths" ]; then
    # shellcheck disable=SC1090
    . "$dotfiles_env_paths"
fi
unset dotfiles_env_paths
