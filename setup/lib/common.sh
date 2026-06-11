#!/usr/bin/env bash
set -euo pipefail

__setup_common_lib_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for __setup_common_lib in paths.sh linking.sh git-config.sh config-links.sh bin-links.sh; do
    # setup.sh は先に分割ファイルを読む。common.sh 単体source利用だけここで補完する。
    # shellcheck disable=SC1090
    source "${__setup_common_lib_dir}/${__setup_common_lib}"
done
unset __setup_common_lib __setup_common_lib_dir

function common() {
    local cache_home state_home
    cache_home="$(setup_cache_home)"
    state_home="$(setup_state_home)"

    mkdir -p "${state_home}/zsh"
    mkdir -p "${cache_home}/dotfiles"

    setup_shell_env_config
    setup_tmux_config
    setup_terminal_tool_config
    setup_git_config
    setup_vim_config
    setup_neovim_config
    setup_zsh_config
    setup_bin_links
}
