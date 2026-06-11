#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
TMUX_OPTIONS_CONF="$ROOT_DIR/config/tmux/options.conf"

assert_contains() {
    local needle="$1"
    local file="$2"

    if ! grep -F -- "$needle" "$file" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: expected to contain '$needle' in $file" >&2
        return 1
    fi
}

assert_not_contains() {
    local needle="$1"
    local file="$2"

    if grep -F -- "$needle" "$file" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: expected not to contain '$needle' in $file" >&2
        return 1
    fi
}

# 期待: bell通知は current/other を問わず扱い、activity/silenceは通知しない
assert_contains "set -gq allow-passthrough all" "$TMUX_OPTIONS_CONF"
assert_contains "set -g bell-action any" "$TMUX_OPTIONS_CONF"
assert_contains "set -gq activity-action none" "$TMUX_OPTIONS_CONF"
assert_contains "set -gq silence-action none" "$TMUX_OPTIONS_CONF"
assert_contains "setw -g monitor-bell on" "$TMUX_OPTIONS_CONF"

# 期待: 視覚通知は抑制して端末側のbellへ寄せる
assert_contains "set -g visual-bell off" "$TMUX_OPTIONS_CONF"
assert_contains "set -g visual-activity off" "$TMUX_OPTIONS_CONF"
assert_contains "set -gq visual-silence off" "$TMUX_OPTIONS_CONF"

# 期待: activity/silence の監視は無効化する
assert_contains "setw -g monitor-activity off" "$TMUX_OPTIONS_CONF"
assert_contains "setw -g monitor-silence 0" "$TMUX_OPTIONS_CONF"

# 期待: bell は端末へ通し、補助通知スクリプトは使わない
assert_not_contains "set-hook -g alert-bell" "$TMUX_OPTIONS_CONF"

echo "alert_notifications_test: ok"
