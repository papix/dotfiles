#!/usr/bin/env zsh
########################################
# 行編集の復旧ガード
########################################

# 対話入力の最後にZLEとTTY制御文字を復旧する
[[ -o interactive ]] || return 0

function __dotfiles_restore_line_editor_option() {
    setopt zle
}

function __dotfiles_restore_line_editor_tty() {
    if [[ -t 0 ]]; then
        stty -ixon stop undef start undef rprnt undef kill undef 2>/dev/null || true
    fi
}

__dotfiles_restore_line_editor_option
__dotfiles_restore_line_editor_tty

typeset -ga precmd_functions
if (( ${precmd_functions[(Ie)__dotfiles_restore_line_editor_option]} == 0 )); then
    precmd_functions+=(__dotfiles_restore_line_editor_option)
fi
