#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
COPY_SCRIPT="$ROOT_DIR/bin/copy-to-clipboard"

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

assert_file_eq() {
    local expected_file="$1"
    local actual_file="$2"
    local message="$3"
    if ! cmp -s "$expected_file" "$actual_file"; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected bytes: $(od -An -tx1 -v "$expected_file" | tr -d '\n' | sed 's/^ *//')" >&2
        echo "  actual bytes  : $(od -An -tx1 -v "$actual_file" | tr -d '\n' | sed 's/^ *//')" >&2
        exit 1
    fi
}

assert_file_contains() {
    local needle="$1"
    local actual_file="$2"
    local message="$3"
    if ! grep -Fq -- "$needle" "$actual_file"; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected to contain: $needle" >&2
        echo "  actual bytes: $(od -An -tx1 -v "$actual_file" | tr -d '\n' | sed 's/^ *//')" >&2
        exit 1
    fi
}

if [[ ! -x "$COPY_SCRIPT" ]]; then
    echo "ASSERTION FAILED: copy-to-clipboard script must exist and be executable" >&2
    exit 1
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

mock_bin="$tmp_dir/mock_bin"
out_file="$tmp_dir/copied.txt"
mkdir -p "$mock_bin"

cat >"$mock_bin/pbcopy" <<'MOCK'
#!/usr/bin/env bash
cat > "$MOCK_COPY_OUT"
MOCK
chmod +x "$mock_bin/pbcopy"

base_path="$PATH"

# 期待: 引数が指定された場合は標準入力ではなく引数をコピーする
: >"$out_file"
DISABLE_OSC52=1 MOCK_COPY_OUT="$out_file" PATH="$mock_bin:$base_path" "$COPY_SCRIPT" "from-arg"
assert_eq "from-arg" "$(cat "$out_file")" "copy-to-clipboard should copy CLI argument when provided"

# 期待: 引数なしの場合は標準入力をコピーする
: >"$out_file"
printf 'from-stdin' | DISABLE_OSC52=1 MOCK_COPY_OUT="$out_file" PATH="$mock_bin:$base_path" "$COPY_SCRIPT"
assert_eq "from-stdin" "$(cat "$out_file")" "copy-to-clipboard should copy stdin when no argument is provided"

# 期待: 標準入力の末尾改行を保持する
expected_file="$tmp_dir/expected-stdin.txt"
printf 'from-stdin\n' >"$expected_file"
: >"$out_file"
printf 'from-stdin\n' | DISABLE_OSC52=1 MOCK_COPY_OUT="$out_file" PATH="$mock_bin:$base_path" "$COPY_SCRIPT"
assert_file_eq "$expected_file" "$out_file" "copy-to-clipboard should preserve trailing newline from stdin"

osc_bin="$tmp_dir/osc_bin"
mkdir -p "$osc_bin"
cat >"$osc_bin/tmux" <<'MOCK'
#!/usr/bin/env bash
if [[ "${1:-}" == "display-message" ]]; then
    printf '%s\n' "${MOCK_TMUX_PANE_TTY:?}"
    exit 0
fi
exit 1
MOCK
chmod +x "$osc_bin/tmux"

pane_tty_file="$tmp_dir/pane.tty"
expected_osc_file="$tmp_dir/expected-osc52.txt"
: >"$pane_tty_file"
printf 'from-tmux' | env -i \
    HOME="$tmp_dir" \
    PATH="$osc_bin:/usr/bin:/bin" \
    TERM="xterm-256color" \
    TMUX="/tmp/tmux-1000/default,1,0" \
    TMUX_PANE="%1" \
    MOCK_TMUX_PANE_TTY="$pane_tty_file" \
    "$COPY_SCRIPT" >/dev/null
printf '%b' "\033Ptmux;\033\033]52;c;ZnJvbS10bXV4\007\033\\" >"$expected_osc_file"
assert_file_eq "$expected_osc_file" "$pane_tty_file" "copy-to-clipboard should write a BEL-terminated OSC52 sequence for tmux"
assert_file_contains 'tmux;' "$pane_tty_file" "copy-to-clipboard should wrap OSC52 for tmux passthrough"
assert_file_contains 'ZnJvbS10bXV4' "$pane_tty_file" "copy-to-clipboard should write OSC52 data to the tmux pane tty when stdout is not a tty"

# 期待: OSC52の書き込みに失敗してもstdinを失わずフォールバックへ渡す
expected_file="$tmp_dir/expected-fallback.txt"
stderr_file="$tmp_dir/stderr.txt"
printf 'stream-after-osc52-failure\n' >"$expected_file"
: >"$out_file"
set +e
printf 'stream-after-osc52-failure\n' | env -i \
    HOME="$tmp_dir" \
    PATH="$mock_bin:$osc_bin:$base_path" \
    TERM="xterm-256color" \
    TMUX="/tmp/tmux-1000/default,1,0" \
    TMUX_PANE="%1" \
    MOCK_TMUX_PANE_TTY="$tmp_dir" \
    MOCK_COPY_OUT="$out_file" \
    "$COPY_SCRIPT" >/dev/null 2>"$stderr_file"
copy_exit_code=$?
set -e
assert_eq "0" "$copy_exit_code" "copy-to-clipboard should fall back after OSC52 write failure"
assert_file_eq "$expected_file" "$out_file" "copy-to-clipboard fallback should receive the original stdin"
assert_eq "" "$(cat "$stderr_file")" "copy-to-clipboard should suppress OSC52 write errors before fallback"

# 期待: コピー手段がなく失敗した場合もstdin退避ファイルを残さない
cleanup_tmp="$tmp_dir/cleanup-tmp"
mkdir -p "$cleanup_tmp"
set +e
printf 'sensitive clipboard data\n' | env -i \
    HOME="$tmp_dir" \
    PATH="/usr/bin:/bin" \
    TMPDIR="$cleanup_tmp" \
    TERM="dumb" \
    "$COPY_SCRIPT" >/dev/null 2>/dev/null
cleanup_exit_code=$?
set -e
assert_eq "1" "$cleanup_exit_code" "copy-to-clipboard should fail when no copy backend is available"
leftover_count="$(find "$cleanup_tmp" -type f -name 'copy-to-clipboard.*' -print | wc -l | tr -d '[:space:]')"
assert_eq "0" "$leftover_count" "copy-to-clipboard should clean replay temp files after failure"

echo "copy_to_clipboard_test: ok"
