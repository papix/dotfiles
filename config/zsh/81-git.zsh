#!/usr/bin/env zsh
########################################
# Git連携
########################################

__dotfiles_git_functions="${${(%):-%x}:A:h}/functions/git.zsh"
if [[ -r "$__dotfiles_git_functions" ]]; then
    source "$__dotfiles_git_functions"
fi
unset __dotfiles_git_functions

zle -N git-root
bindkey '^p' git-root

alias ga='peco-git-add'
alias pifit='peco-difit'
