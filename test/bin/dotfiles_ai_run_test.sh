#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
RUNNER="$ROOT_DIR/bin/dotfiles-ai-run"

assert_eq() {
    local expected="$1"
    local actual="$2"
    local message="$3"
    if [[ "$expected" != "$actual" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected: $expected" >&2
        echo "  actual  : $actual" >&2
        exit 1
    fi
}

assert_contains() {
    local needle="$1"
    local haystack="$2"
    local message="$3"
    if [[ "$haystack" != *"$needle"* ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected: $needle" >&2
        echo "  actual  : $haystack" >&2
        exit 1
    fi
}

assert_file_not_exists() {
    local path="$1"
    local message="$2"
    if [[ -e "$path" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  unexpected: $path" >&2
        exit 1
    fi
}

assert_line_eq() {
    local expected="$1"
    local line_number="$2"
    local file="$3"
    local message="$4"
    local actual
    actual="$(sed -n "${line_number}p" "$file")"
    assert_eq "$expected" "$actual" "$message"
}

if [[ ! -x "$RUNNER" ]]; then
    echo "ASSERTION FAILED: dotfiles-ai-run script must exist and be executable" >&2
    exit 1
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

mock_bin="$tmp_dir/bin"
args_file="$tmp_dir/args.txt"
pwn_file="$tmp_dir/pwned"
mkdir -p "$mock_bin"

cat >"$mock_bin/codex" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail

for arg in "$@"; do
    printf '%s\n' "$arg"
done >"${MOCK_ARGS_OUT:?}"
MOCK
chmod +x "$mock_bin/codex"

PATH="$mock_bin:$PATH" MOCK_ARGS_OUT="$args_file" \
    "$RUNNER" codex "--flag \"two words\" ; touch $pwn_file"

assert_file_not_exists "$pwn_file" "dotfiles-ai-run should not evaluate metacharacters from local args"
assert_eq "5" "$(wc -l <"$args_file" | tr -d '[:space:]')" "dotfiles-ai-run should pass parsed args to the target command"
assert_line_eq "--flag" 1 "$args_file" "dotfiles-ai-run should preserve the first option"
assert_line_eq "two words" 2 "$args_file" "dotfiles-ai-run should preserve quoted whitespace"
assert_line_eq ";" 3 "$args_file" "dotfiles-ai-run should pass semicolon as data"
assert_line_eq "touch" 4 "$args_file" "dotfiles-ai-run should pass following words as data"
assert_line_eq "$pwn_file" 5 "$args_file" "dotfiles-ai-run should pass the final token as data"

set +e
error_output="$("$RUNNER" sh "" 2>&1)"
exit_code=$?
set -e
assert_eq "2" "$exit_code" "dotfiles-ai-run should reject unsupported commands"
assert_contains "unsupported AI command" "$error_output" "dotfiles-ai-run should explain unsupported commands"

echo "dotfiles_ai_run_test: ok"
