#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SEGMENT="$ROOT_DIR/config/tmux-powerline/segments/tmux_window_name.sh"

assert_equal() {
    local expected="$1"
    local actual="$2"

    if [[ "$actual" != "$expected" ]]; then
        echo "ASSERTION FAILED: expected '$expected', got '$actual'" >&2
        return 1
    fi
}

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

mkdir -p "$tmp_dir/bin"

cat >"$tmp_dir/bin/tmux" <<'EOTMUX'
#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == "display-message" && "${2:-}" == "-p" ]]; then
    case "${3:-}" in
    '#{@tmux_window_full_name}')
        printf '%s\n' "${TMUX_WINDOW_FULL_NAME:-}"
        ;;
    '#W')
        printf '%s\n' "${TMUX_WINDOW_NAME:-fallback-window}"
        ;;
    *)
        echo "unexpected tmux format: ${3:-}" >&2
        exit 1
        ;;
    esac
    exit 0
fi

echo "unexpected tmux call: $*" >&2
exit 1
EOTMUX
chmod +x "$tmp_dir/bin/tmux"

run_window_name_segment() {
    env \
        PATH="$tmp_dir/bin:$PATH" \
        TMUX_WINDOW_FULL_NAME="${1:-}" \
        TMUX_WINDOW_NAME="${2:-fallback-window}" \
        bash -c 'unset TMUX_POWERLINE_SEG_TMUX_WINDOW_NAME_MAX_LEN TMUX_POWERLINE_SEG_TMUX_WINDOW_NAME_TRUNCATE_SYMBOL; source "$1"; run_segment' \
        bash \
        "$SEGMENT"
}

assert_equal \
    "$(printf '\uf408') papix/dotfiles" \
    "$(run_window_name_segment "$(printf '\uf408') papix/dotfiles")"

assert_equal \
    "$(printf '\uf408') dotfiles" \
    "$(run_window_name_segment "" "$(printf '\uf408') dotfiles")"

truncated_output="$(
    env \
        PATH="$tmp_dir/bin:$PATH" \
        TMUX_WINDOW_FULL_NAME="0123456789abcdef" \
        TMUX_POWERLINE_SEG_TMUX_WINDOW_NAME_MAX_LEN=8 \
        bash -c 'source "$1"; run_segment' \
        bash \
        "$SEGMENT"
)"
assert_equal "0123456…" "$truncated_output"

echo "tmux_window_name_segment_test: ok"
