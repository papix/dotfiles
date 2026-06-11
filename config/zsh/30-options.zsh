#!/usr/bin/env zsh
########################################
# シェルオプション
########################################

# ビープ音を無効化
setopt nobeep
setopt nolistbeep
setopt ignoreeof

# Viモード
bindkey -v
KEYTIMEOUT=100

function __dotfiles_bindkey_vi_keymaps() {
    local key_sequence="$1"
    local widget_name="$2"
    local keymap_name

    for keymap_name in viins vicmd; do
        bindkey -M "$keymap_name" "$key_sequence" "$widget_name"
    done
}

# tmux内外でカーソルキーと補完を安定して扱う
__dotfiles_bindkey_vi_keymaps '^I' expand-or-complete
__dotfiles_bindkey_vi_keymaps $'\e[A' up-line-or-history
__dotfiles_bindkey_vi_keymaps $'\eOA' up-line-or-history
__dotfiles_bindkey_vi_keymaps $'\e[B' down-line-or-history
__dotfiles_bindkey_vi_keymaps $'\eOB' down-line-or-history
__dotfiles_bindkey_vi_keymaps $'\e[C' vi-forward-char
__dotfiles_bindkey_vi_keymaps $'\eOC' vi-forward-char
__dotfiles_bindkey_vi_keymaps $'\e[D' vi-backward-char
__dotfiles_bindkey_vi_keymaps $'\eOD' vi-backward-char

unfunction __dotfiles_bindkey_vi_keymaps

function __dotfiles_bindkey_insert_keymaps() {
    local key_sequence="$1"
    local widget="$2"
    local keymap

    for keymap in emacs viins; do
        bindkey -M "$keymap" "$key_sequence" "$widget"
    done
}

# Tab補完は vi の両モードで明示する
bindkey -M viins '^I' expand-or-complete
bindkey -M vicmd '^I' expand-or-complete

# 履歴用のキーバインディング
bindkey '^k' up-line-or-history
bindkey '^j' down-line-or-history

# 履歴オプション
setopt extended_history
setopt hist_expand
setopt hist_ignore_all_dups
setopt hist_expire_dups_first
setopt hist_ignore_space
setopt hist_no_store
setopt hist_verify
setopt share_history
setopt hist_reduce_blanks
