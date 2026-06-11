#!/usr/bin/env bash
set -euo pipefail

function setup_shell_env_config() {
    local config_home
    config_home="$(setup_config_home)"

    set_config_file "/config/zshrc" "/.zshrc"
    set_config_file "/config/zshenv" "/.zshenv"
    set_config_file_target "/config/npm-token-cache.sh" "${config_home}/npm-token-cache.sh"
    set_config_file_target "/config/env-paths.sh" "${config_home}/env-paths.sh"
    set_config_file_target "/config/env-common.sh" "${config_home}/env-common.sh"
    set_config_file_target "/config/bash_env.sh" "${config_home}/bash_env.sh"
    set_config_file_target "/config/claude_env.sh" "${config_home}/claude_env.sh"
}

function setup_tmux_config() {
    local config_home
    config_home="$(setup_config_home)"

    set_config_file "/config/tmux.conf" "/.tmux.conf"
    set_config_file_target "/config/tmux" "${config_home}/tmux"

    # Setup tmux-powerline configuration
    mkdir -p "${config_home}/tmux-powerline/themes"
    mkdir -p "${config_home}/tmux-powerline/segments"
    set_config_file_target "/config/tmux-powerline/themes/custom.sh" "${config_home}/tmux-powerline/themes/custom.sh"
    set_config_file_target "/config/tmux-powerline-config.sh" "${config_home}/tmux-powerline/config.sh"

    # Link custom tmux-powerline segments directory
    if [[ -d "${HOME}/.tmux/plugins/tmux-powerline/segments" ]]; then
        log_action "tmux-powerline: Linking custom segments..."
        # Create a symbolic link for each custom segment
        for segment in "${DOTFILES_DIR}"/config/tmux-powerline/segments/*.sh; do
            if [[ -f "$segment" ]]; then
                segment_name=$(basename "$segment")
                ln -sf "$segment" "${HOME}/.tmux/plugins/tmux-powerline/segments/${segment_name}"
            fi
        done
    fi

    # Install TPM if not installed
    if [[ ! -d "${HOME}/.tmux/plugins/tpm" ]]; then
        log_action "TPM: Installing Tmux Plugin Manager..."
        git clone https://github.com/tmux-plugins/tpm "${HOME}/.tmux/plugins/tpm"
        log_info "TPM: Installation completed. Run prefix + I in tmux to install plugins."
    fi
}

function setup_vim_config() {
    # Setup vim configuration
    set_config_file "/config/vim/vimrc" "/.vimrc"

    # Create .vim directory structure and link only necessary directories
    mkdir -p "${HOME}/.vim"

    # Link vim configuration directories (only colors for custom themes)
    if [[ -d "${DOTFILES_DIR}/config/vim/vim/colors" ]]; then
        set_config_file "/config/vim/vim/colors" "/.vim/colors"
    fi

    # Create vim backup/swap/undo directories (in home directory, not in repo)
    mkdir -p "${HOME}/.vim/backup"
    mkdir -p "${HOME}/.vim/swap"
    mkdir -p "${HOME}/.vim/undo"
}

function setup_neovim_config() {
    local config_home
    config_home="$(setup_config_home)"

    # Setup Neovim configuration
    mkdir -p "${config_home}/nvim"
    set_config_file_target "/config/nvim/init.lua" "${config_home}/nvim/init.lua"
    set_config_file_target "/config/nvim/lua" "${config_home}/nvim/lua"
}

function setup_zsh_config() {
    local config_home
    config_home="$(setup_config_home)"

    # Setup zsh modules
    mkdir -p "${config_home}"
    if [[ -d "${DOTFILES_DIR}/config/zsh" ]]; then
        # Backup existing directory if not a symlink
        if [[ -e "${config_home}/zsh" ]] && [[ ! -L "${config_home}/zsh" ]]; then
            mv "${config_home}/zsh" "${config_home}/zsh.backup.$(date +%Y%m%d%H%M%S)"
            log_info "zsh modules: Backed up existing config"
        elif [[ -L "${config_home}/zsh" ]]; then
            rm "${config_home}/zsh"
        fi
        # Create symlink instead of copying
        ln -s "${DOTFILES_DIR}/config/zsh" "${config_home}/zsh"
        log_info "zsh modules: ${DOTFILES_DIR}/config/zsh => ${config_home}/zsh (symlink)"
    fi
}

function setup_terminal_tool_config() {
    local config_home
    config_home="$(setup_config_home)"

    mkdir -p "${config_home}/ghostty"
    set_config_file_target "/config/ghostty/config" "${config_home}/ghostty/config"

    mkdir -p "${config_home}/peco"
    set_config_file_target "/config/peco/config.json" "${config_home}/peco/config.json"
    set_config_file "/config/tigrc" "/.tigrc"
}
