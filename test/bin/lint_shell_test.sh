#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
LINT_SCRIPT="$ROOT_DIR/bin/lint-shell"

# shellcheck disable=SC1091
source "$ROOT_DIR/test/lib/assert.sh"

# 期待: shellcheck実行スクリプトを提供する
assert_executable "$LINT_SCRIPT" "lint-shell should be executable"
assert_file_contains 'git ls-files' "$LINT_SCRIPT" "lint-shell should lint tracked files"
assert_file_contains 'Linting test scripts' "$LINT_SCRIPT" "lint-shell should report test lint phase"
assert_file_contains 'shfmt -d' "$LINT_SCRIPT" "lint-shell should check formatting"
assert_file_contains 'SC1091,SC2034' "$LINT_SCRIPT" "lint-shell should keep tmux-powerline exclusions"
assert_file_contains 'SC1090,SC2016,SC2317,SC2329' "$LINT_SCRIPT" "lint-shell should keep test exclusions"

# 期待: スクリプトが正常終了する
"$LINT_SCRIPT"

echo "lint_shell_test: ok"
