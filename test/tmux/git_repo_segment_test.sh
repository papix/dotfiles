#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SEGMENT="$ROOT_DIR/config/tmux-powerline/segments/git_repo.sh"

assert_equal() {
    local expected="$1"
    local actual="$2"
    local message="$3"

    if [[ "$actual" != "$expected" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected: $expected" >&2
        echo "  actual  : $actual" >&2
        return 1
    fi
}

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

home_dir="$tmp_dir/home"
lib_dir="$tmp_dir/lib"
mkdir -p "$home_dir" "$lib_dir"

cat >"$lib_dir/tmux_adapter.sh" <<'EOTMUX'
tp_get_tmux_cwd() {
    printf '%s\n' "$TMUX_TEST_CWD"
}
EOTMUX

cat >"$lib_dir/vcs_helper.sh" <<'EOVCS'
tp_get_vcs_type_and_root_path() {
    printf 'git\n%s\n' "$TMUX_TEST_CWD"
}
EOVCS

run_git_repo_segment() {
    local repo_path="$1"
    shift

    env \
        HOME="$home_dir" \
        TMUX_POWERLINE_DIR_LIB="$lib_dir" \
        TMUX_TEST_CWD="$repo_path" \
        "$@" \
        bash -c 'source "$1"; run_segment' \
        bash \
        "$SEGMENT"
}

ghq_repo="$home_dir/.ghq/github.com/papix/dotfiles"
mkdir -p "$ghq_repo"
git -C "$ghq_repo" init --quiet

assert_equal \
    "$(printf '\uf408') papix/dotfiles" \
    "$(run_git_repo_segment "$ghq_repo")" \
    "ghq GitHub repo should show icon and owner/repo"

worktree_base="$home_dir/.worktrees"
worktree_repo="$worktree_base/github.com/example-owner/example-repo/feature-foo"
mkdir -p "$worktree_repo"
git -C "$worktree_repo" init --quiet

assert_equal \
    "$(printf '\ue727') example-owner/example-repo" \
    "$(run_git_repo_segment "$worktree_repo" WORKTREE_BASE_DIR="$worktree_base")" \
    "managed worktree repo should show icon and owner/repo"

echo "git_repo_segment_test: ok"
