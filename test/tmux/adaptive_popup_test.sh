#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT_DIR/config/zsh/functions/tmux-adaptive-popup"

assert_contains() {
    local needle="$1"
    local file="$2"

    if ! grep -F -- "$needle" "$file" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: expected to contain '$needle' in $file" >&2
        echo "  actual:" >&2
        cat "$file" >&2
        exit 1
    fi
}

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

mkdir -p "$tmp_dir/bin"
tmux_calls="$tmp_dir/tmux.calls"

cat >"$tmp_dir/bin/tmux" <<'EOTMUX'
#!/usr/bin/env bash
set -euo pipefail

if [[ -n "${TMUX_ADAPTIVE_POPUP_FAIL_DISPLAY_POPUP:-}" && "${1:-}" == "display-popup" ]]; then
    exit 7
fi

case "${1:-}" in
display-message)
    case "${3:-}" in
    '#{client_width}')
        printf '80\n'
        ;;
    '#{client_height}')
        printf '24\n'
        ;;
    *)
        exit 1
        ;;
    esac
    ;;
display-popup)
    printf '%s\n' "$*" >>"${TMUX_ADAPTIVE_POPUP_TEST_LOG:?}"
    ;;
*)
    exit 1
    ;;
esac
EOTMUX
chmod +x "$tmp_dir/bin/tmux"

PATH="$tmp_dir/bin:$PATH" \
    TMUX=1 \
    TMUX_ADAPTIVE_POPUP_TEST_LOG="$tmux_calls" \
    "$SCRIPT" --title "Short" -- printf '%s\n%s\n' "one" "1234567890"

assert_contains "display-popup -E -w 40 -h 6 -T Short" "$tmux_calls"

: >"$tmux_calls"
long_line="12345678901234567890123456789012345678901234567890123456789012345678901234567890"
PATH="$tmp_dir/bin:$PATH" \
    TMUX=1 \
    TMUX_ADAPTIVE_POPUP_TEST_LOG="$tmux_calls" \
    "$SCRIPT" --title "Long" -- printf '%s\n' "$long_line"

assert_contains "display-popup -E -w 76 -h 6 -T Long" "$tmux_calls"

: >"$tmux_calls"
PATH="$tmp_dir/bin:$PATH" \
    TMUX=1 \
    TMUX_ADAPTIVE_POPUP_TEST_LOG="$tmux_calls" \
    "$SCRIPT" --title "Client" --client "client-1" -- printf '%s\n' "client target"

assert_contains "display-popup -E -w 40 -h 6 -T Client -c client-1" "$tmux_calls"

before_files="$tmp_dir/before-files.txt"
after_files="$tmp_dir/after-files.txt"
find "${TMPDIR:-/tmp}" -maxdepth 1 -type f -name 'tmux-adaptive-popup.*' -print | sort >"$before_files"
set +e
PATH="$tmp_dir/bin:$PATH" \
    TMUX=1 \
    TMUX_ADAPTIVE_POPUP_TEST_LOG="$tmux_calls" \
    TMUX_ADAPTIVE_POPUP_FAIL_DISPLAY_POPUP=1 \
    "$SCRIPT" --title "Fail" -- printf '%s\n' "cleanup check"
popup_exit_code=$?
set -e
if [[ "$popup_exit_code" -ne 7 ]]; then
    echo "ASSERTION FAILED: expected display-popup failure exit 7, got $popup_exit_code" >&2
    exit 1
fi
find "${TMPDIR:-/tmp}" -maxdepth 1 -type f -name 'tmux-adaptive-popup.*' -print | sort >"$after_files"
if ! cmp -s "$before_files" "$after_files"; then
    echo "ASSERTION FAILED: expected failed display-popup to clean up temp file" >&2
    echo "before:" >&2
    cat "$before_files" >&2
    echo "after:" >&2
    cat "$after_files" >&2
    exit 1
fi

echo "adaptive_popup_test: ok"
