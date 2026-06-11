#!/usr/bin/env zsh
set -euo pipefail

ROOT_DIR="${0:A:h:h:h}"
PECO_FILE="$ROOT_DIR/config/zsh/80-peco.zsh"

source "$ROOT_DIR/test/lib/assert.zsh"

output="$(PECO_FILE="$PECO_FILE" zsh -fc 'source "$PECO_FILE"' 2>&1)"
assert_eq "" "$output" "80-peco.zsh should not emit tty errors when sourced without a terminal"

echo "peco_non_tty_test: ok"
