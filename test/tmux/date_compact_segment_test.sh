#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SEGMENT="$ROOT_DIR/config/tmux-powerline/segments/date_compact.sh"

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

cat >"$tmp_dir/bin/date" <<'EODATE'
#!/usr/bin/env bash
set -euo pipefail

format="${1:-}"

case "${TZ:-}:${format}" in
    "Asia/Tokyo:+%m/%d %H:%M")
        printf "05/01 09:00"
        ;;
    "UTC:+%m/%d %H:%M")
        printf "05/01 00:00"
        ;;
    "UTC:+%Z")
        printf "UTC"
        ;;
    "America/Los_Angeles:+%m/%d %H:%M")
        printf "04/30 17:00"
        ;;
    "America/Los_Angeles:+%Z")
        printf "PDT"
        ;;
    *)
        echo "unexpected date call: TZ=${TZ:-} format=$format" >&2
        exit 1
        ;;
esac
EODATE
chmod +x "$tmp_dir/bin/date"

cat >"$tmp_dir/bin/tmux" <<'EOTMUX'
#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == "show-option" && "${2:-}" == "-gqv" ]]; then
    case "${3:-}" in
    @dotfiles_status_timezone)
        [[ -n "${TMUX_TEST_STATUS_TZ:-}" ]] || exit 1
        printf '%s\n' "$TMUX_TEST_STATUS_TZ"
        exit 0
        ;;
    @dotfiles_status_timezone_label)
        [[ -n "${TMUX_TEST_STATUS_LABEL:-}" ]] || exit 1
        printf '%s\n' "$TMUX_TEST_STATUS_LABEL"
        exit 0
        ;;
    esac
fi

exit 1
EOTMUX
chmod +x "$tmp_dir/bin/tmux"

run_date_segment() {
    local secondary_tz="${1:-}"
    local secondary_label="${2:-}"

    (
        export PATH="$tmp_dir/bin:$PATH"
        unset TMUX_POWERLINE_SEG_DATE_COMPACT_FORMAT
        unset TMUX_POWERLINE_SEG_DATE_COMPACT_JST_TZ
        unset TMUX_POWERLINE_SEG_DATE_COMPACT_UTC_TZ
        unset TMUX_POWERLINE_SEG_DATE_COMPACT_SECONDARY_TZ
        unset TMUX_POWERLINE_SEG_DATE_COMPACT_SECONDARY_LABEL
        if [[ -n "$secondary_tz" ]]; then
            export TMUX_POWERLINE_SEG_DATE_COMPACT_SECONDARY_TZ="$secondary_tz"
        fi
        if [[ -n "$secondary_label" ]]; then
            export TMUX_POWERLINE_SEG_DATE_COMPACT_SECONDARY_LABEL="$secondary_label"
        fi

        source "$SEGMENT"
        run_segment
    )
}

assert_equal \
    "JST 05/01 09:00 / UTC 05/01 00:00" \
    "$(run_date_segment)"

assert_equal \
    "JST 05/01 09:00 / PDT 04/30 17:00" \
    "$(run_date_segment "America/Los_Angeles")"

assert_equal \
    "JST 05/01 09:00 / PT 04/30 17:00" \
    "$(run_date_segment "America/Los_Angeles" "PT")"

assert_equal \
    "JST 05/01 09:00 / PT 04/30 17:00" \
    "$(
        TMUX_TEST_STATUS_TZ="America/Los_Angeles" \
            TMUX_TEST_STATUS_LABEL="PT" \
            run_date_segment
    )"

echo "date_compact_segment_test: ok"
