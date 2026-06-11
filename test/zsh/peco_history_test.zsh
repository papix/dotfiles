#!/usr/bin/env zsh
set -euo pipefail

ROOT_DIR="${0:A:h:h:h}"

source "$ROOT_DIR/test/lib/assert.zsh"

function stty() { :; }
function zle() { :; }
function bindkey() {
    printf '%s\n' "${(j:\t:)@}" >> "${BINDKEY_MOCK_LOG}"
}
function fc() {
    printf '%s\n' "git status" "git commit -m test"
}
function peco() {
    cat >/dev/null || true
    printf '%s\n' "git commit -m test"
}

BUFFER=""
CURSOR=0
BINDKEY_MOCK_LOG="$(mktemp)"
trap 'rm -f "$BINDKEY_MOCK_LOG"' EXIT

source "$ROOT_DIR/config/zsh/80-peco.zsh"
peco-history

assert_contains "-M\\temacs\\t^r\\tpeco-history" "$(cat "$BINDKEY_MOCK_LOG")" "peco-history should bind Ctrl+R in emacs keymap"
assert_contains "-M\\tviins\\t^r\\tpeco-history" "$(cat "$BINDKEY_MOCK_LOG")" "peco-history should bind Ctrl+R in viins keymap"
assert_eq "git commit -m test" "$BUFFER" "peco-history should restore the selected command into BUFFER"
assert_eq "${#BUFFER}" "$CURSOR" "peco-history should move the cursor to the end of BUFFER"

echo "peco_history_test: ok"
