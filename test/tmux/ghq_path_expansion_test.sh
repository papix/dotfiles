#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
GIT_REPO_SEGMENT="$ROOT_DIR/config/tmux-powerline/segments/git_repo.sh"
GIT_REPO_HELPER="$ROOT_DIR/config/tmux-powerline/segments/git_repository_helper.sh"

# shellcheck disable=SC1091
source "$ROOT_DIR/test/lib/assert.sh"

assert_file_contains 'git_repository_helper.sh' "$GIT_REPO_SEGMENT" "git_repo should share repository label helper"
assert_file_contains 'tmux_git_repo_github_short_label()' "$GIT_REPO_HELPER" "helper should expose short GitHub label"
assert_file_contains 'tmux_git_repo_github_full_label()' "$GIT_REPO_HELPER" "helper should expose full GitHub label"
assert_file_contains 'tmux_git_repo_full_label_from_root()' "$GIT_REPO_HELPER" "helper should expose full label from root"
# shellcheck disable=SC2016
assert_file_contains '${trimmed_repo_path#"$HOME"/.ghq/github.com/}' "$GIT_REPO_HELPER" "helper should quote HOME in github.com expansion"
# shellcheck disable=SC2016
assert_file_contains '${trimmed_repo_path#"$HOME"/.ghq/}' "$GIT_REPO_HELPER" "helper should quote HOME in ghq expansion"
# shellcheck disable=SC2016
assert_file_not_contains '${trimmed_repo_path#$HOME/.ghq/github.com/}' "$GIT_REPO_HELPER" "helper should not use unquoted HOME github.com expansion"
# shellcheck disable=SC2016
assert_file_not_contains '${trimmed_repo_path#$HOME/.ghq/}' "$GIT_REPO_HELPER" "helper should not use unquoted HOME ghq expansion"

echo "ghq_path_expansion_test: ok"
