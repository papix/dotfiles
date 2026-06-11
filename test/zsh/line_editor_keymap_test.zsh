#!/usr/bin/env zsh
set -euo pipefail

ROOT_DIR="${0:A:h:h:h}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

export HOME="$TMP_DIR/home"
export XDG_CACHE_HOME="$TMP_DIR/cache"
mkdir -p "$HOME" "$XDG_CACHE_HOME"

function stty() { :; }
function zle() { :; }
function inside-git-repository() { return 0; }
function ag() { :; }
function peco() { :; }
function ghq() { :; }
function roots() { :; }

assert_keymap_binding() {
    local keymap="$1"
    local key_sequence="$2"
    local expected_widget="$3"
    local binding

    binding="$(bindkey -M "$keymap" "$key_sequence")"
    if [[ "$binding" != "\"${key_sequence}\" ${expected_widget}" ]]; then
        echo "ASSERTION FAILED: expected ${keymap} ${key_sequence} to use ${expected_widget}, got: ${binding}" >&2
        return 1
    fi
}

assert_keymap_not_dotfiles_widget() {
    local keymap="$1"
    local key_sequence="$2"
    local unexpected_widget="$3"
    local binding

    binding="$(bindkey -M "$keymap" "$key_sequence" 2>/dev/null || true)"
    if [[ "$binding" == *" ${unexpected_widget}" ]]; then
        echo "ASSERTION FAILED: expected ${keymap} ${key_sequence} to not use ${unexpected_widget}, got: ${binding}" >&2
        return 1
    fi
}

source "$ROOT_DIR/config/zsh/20-colors.zsh"
source "$ROOT_DIR/config/zsh/30-options.zsh"
source "$ROOT_DIR/config/zsh/40-completion.zsh"
source "$ROOT_DIR/config/zsh/70-functions.zsh"
source "$ROOT_DIR/config/zsh/80-peco.zsh"

if [[ "$(bindkey -lL main)" != "bindkey -A viins main" ]]; then
    echo "ASSERTION FAILED: expected main keymap to use vi insert mode" >&2
    bindkey -lL main >&2
    return 1
fi

assert_keymap_binding "viins" "^I" "expand-or-complete"
assert_keymap_binding "vicmd" "^I" "expand-or-complete"
assert_keymap_binding "viins" "^S" "peco-src"
assert_keymap_binding "viins" "^U" "cdup"
assert_keymap_binding "emacs" "^S" "peco-src"
assert_keymap_binding "emacs" "^U" "cdup"
assert_keymap_binding "vicmd" "^S" "peco-src"
assert_keymap_not_dotfiles_widget "vicmd" "^U" "cdup"

echo "line_editor_keymap_test: ok"
