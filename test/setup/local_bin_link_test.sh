#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
COMMON_LIB="$ROOT_DIR/setup/lib/common.sh"

# shellcheck disable=SC1091
source "$ROOT_DIR/test/lib/assert.sh"

TMP_HOME="$(test_make_temp_dir)"
test_register_temp_cleanup

# shellcheck disable=SC2034
DOTFILES_DIR="$ROOT_DIR"
HOME="$TMP_HOME"

log_info() { :; }
log_action() { :; }
log_warn() { :; }
log_error() { :; }

# shellcheck disable=SC1090
source "$COMMON_LIB"

mkdir -p "$TMP_HOME/.local/bin"
printf 'legacy-binary\n' >"$TMP_HOME/.local/bin/copy-to-clipboard"
for legacy_name in tmux-alert-notify wt-new wt-open wt-list wt-remove wt-prune wt-doctor; do
    ln -s "$ROOT_DIR/bin/$legacy_name" "$TMP_HOME/.local/bin/$legacy_name"
done

setup_bin_links
setup_bin_links

assert_symlink_target "$TMP_HOME/.local/bin/lint-shell" "$ROOT_DIR/bin/lint-shell" "lint-shell should be linked"
assert_symlink_target "$TMP_HOME/.local/bin/copy-to-clipboard" "$ROOT_DIR/bin/copy-to-clipboard" "copy-to-clipboard should be linked"
assert_symlink_target "$TMP_HOME/.local/bin/backup-local-files" "$ROOT_DIR/bin/backup-local-files" "backup-local-files should be linked"
assert_symlink_target "$TMP_HOME/.local/bin/dotfiles-ai-run" "$ROOT_DIR/bin/dotfiles-ai-run" "dotfiles-ai-run should be linked"
assert_symlink_target "$TMP_HOME/.local/bin/gitleaks-local" "$ROOT_DIR/bin/gitleaks-local" "gitleaks-local should be linked"
assert_symlink_target "$TMP_HOME/.local/bin/iterm-notify" "$ROOT_DIR/bin/iterm-notify" "iterm-notify should be linked"
assert_symlink_target "$TMP_HOME/.local/bin/tmux-help" "$ROOT_DIR/bin/tmux-help" "tmux-help should be linked"
assert_symlink_target "$TMP_HOME/.local/bin/work" "$ROOT_DIR/bin/work" "work should be linked"
assert_symlink_target "$TMP_HOME/.local/bin/wt" "$ROOT_DIR/bin/wt" "wt should be linked"
assert_symlink_target "$TMP_HOME/.local/bin/git-switch-worktree" "$ROOT_DIR/bin/git-switch-worktree" "git-switch-worktree should be linked"
assert_no_path "$TMP_HOME/.local/bin/lib" "setup_bin_links should not link the internal bin/lib directory"
for legacy_name in tmux-alert-notify wt-new wt-open wt-list wt-remove wt-prune wt-doctor; do
    assert_no_path "$TMP_HOME/.local/bin/$legacy_name" "legacy $legacy_name symlink should be removed"
done

wt_help_output="$("$TMP_HOME/.local/bin/wt" --help)"
assert_contains "wt new [options] [branch]" "$wt_help_output" "linked wt should resolve internal libraries from the repository"

smoke_repo="$TMP_HOME/smoke-repo"
mkdir -p "$smoke_repo"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$smoke_repo" init -q
printf 'smoke\n' >"$smoke_repo/README.md"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$smoke_repo" add README.md
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$smoke_repo" \
    -c user.name=test \
    -c user.email=test@example.com \
    commit -q -m init

smoke_path="$(
    cd "$smoke_repo"
    HOME="$TMP_HOME" "$TMP_HOME/.local/bin/wt" new symlink-smoke 2>/dev/null
)"
assert_contains "$TMP_HOME/.worktrees/local/smoke-repo-" "$smoke_path" "linked wt new should use the managed worktree root"
assert_file_exists "$smoke_path/.git" "linked wt new should create a worktree"

backup_matches=("$TMP_HOME"/.local/bin/copy-to-clipboard.backup.*)
if [[ ${#backup_matches[@]} -ne 1 ]]; then
    echo "ASSERTION FAILED: expected one backup for pre-existing local bin file" >&2
    exit 1
fi

if [[ "$(cat "${backup_matches[0]}")" != 'legacy-binary' ]]; then
    echo "ASSERTION FAILED: expected backup to preserve original local bin contents" >&2
    exit 1
fi

echo "local_bin_link_test: ok"
