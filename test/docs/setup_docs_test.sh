#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
README_FILE="$ROOT_DIR/README.md"
SETUP_DOC="$ROOT_DIR/docs/how-to/setup-dev-env.md"

assert_contains() {
    local needle="$1"
    local file="$2"
    if ! grep -F -- "$needle" "$file" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: expected to contain '$needle' in $file" >&2
        return 1
    fi
}

assert_contains 'bash setup.sh --doctor' "$README_FILE"
assert_contains 'bash setup.sh --dry-run' "$README_FILE"
assert_contains 'local / secret ファイルを管理する' "$SETUP_DOC"
assert_contains 'gh auth token' "$SETUP_DOC"

echo "setup_docs_test: ok"
