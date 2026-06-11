#!/usr/bin/env zsh
########################################
# Peco連携
########################################

# Ctrl+Sでターミナルがフリーズするのを防ぐ
if [[ -t 0 ]]; then
    stty -ixon stop undef start undef
fi

function __dotfiles_bindkey_edit_keymaps() {
    local key_sequence="$1"
    local widget_name="$2"
    local keymap_name

    for keymap_name in emacs viins vicmd; do
        bindkey -M "$keymap_name" "$key_sequence" "$widget_name"
    done
}

__dotfiles_peco_functions="${${(%):-%x}:A:h}/functions/peco.zsh"
if [[ -r "$__dotfiles_peco_functions" ]]; then
    source "$__dotfiles_peco_functions"
fi
unset __dotfiles_peco_functions

zle -N peco-history
__dotfiles_bindkey_edit_keymaps '^r' peco-history

zle -N peco-file
__dotfiles_bindkey_edit_keymaps '^f' peco-file

zle -N peco-file-less
__dotfiles_bindkey_edit_keymaps '^g' peco-file-less
__dotfiles_bindkey_edit_keymaps '^[f' peco-file-less

alias ss='peco-ssh'

zle -N peco-src
__dotfiles_bindkey_edit_keymaps '^s' peco-src

unfunction __dotfiles_bindkey_edit_keymaps
