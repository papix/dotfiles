#!/usr/bin/env zsh
set -euo pipefail

ROOT_DIR="${0:A:h:h:h}"

assert_key_binding() {
    local keymap_name="$1"
    local key_sequence="$2"
    local expected_widget="$3"
    local binding

    binding="$(bindkey -M "$keymap_name" "$key_sequence")"
    if [[ "$binding" != *" ${expected_widget}" ]]; then
        echo "ASSERTION FAILED: expected ${keymap_name} ${key_sequence} to use ${expected_widget}, got: ${binding}" >&2
        return 1
    fi
}

assert_contains() {
    local needle="$1"
    local file="$2"

    if ! grep -Fq -- "$needle" "$file"; then
        echo "ASSERTION FAILED: expected ${file} to contain: ${needle}" >&2
        return 1
    fi
}

assert_not_contains() {
    local needle="$1"
    local file="$2"

    if grep -Fq -- "$needle" "$file"; then
        echo "ASSERTION FAILED: expected ${file} not to contain: ${needle}" >&2
        return 1
    fi
}

source "$ROOT_DIR/config/zsh/30-options.zsh"
source "$ROOT_DIR/config/zsh/80-peco.zsh"

assert_contains 'KEYTIMEOUT=100' "$ROOT_DIR/config/zsh/30-options.zsh"
assert_contains 'stty -ixon stop undef start undef' "$ROOT_DIR/config/zsh/80-peco.zsh"
assert_contains 'setopt zle' "$ROOT_DIR/config/zsh/99-line-editor-guard.zsh"
assert_contains 'stty -ixon stop undef start undef rprnt undef kill undef' "$ROOT_DIR/config/zsh/99-line-editor-guard.zsh"
assert_contains 'precmd_functions+=(__dotfiles_restore_line_editor_option)' "$ROOT_DIR/config/zsh/99-line-editor-guard.zsh"
assert_not_contains 'zle -N zle-line-init' "$ROOT_DIR/config/zsh/99-line-editor-guard.zsh"

for keymap_name in viins vicmd; do
    assert_key_binding "$keymap_name" "^I" expand-or-complete
    assert_key_binding "$keymap_name" $'\e[A' up-line-or-history
    assert_key_binding "$keymap_name" $'\eOA' up-line-or-history
    assert_key_binding "$keymap_name" $'\e[B' down-line-or-history
    assert_key_binding "$keymap_name" $'\eOB' down-line-or-history
    assert_key_binding "$keymap_name" "^R" peco-history
    assert_key_binding "$keymap_name" "^S" peco-src
done

for keymap_name in emacs viins vicmd; do
    assert_key_binding "$keymap_name" "^F" peco-file
    assert_key_binding "$keymap_name" "^G" peco-file-less
    assert_key_binding "$keymap_name" "^[f" peco-file-less
done

echo "line_editor_keybinding_test: ok"
