#!/usr/bin/env zsh
set -euo pipefail

ROOT_DIR="${0:A:h:h:h}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

function assert_eq() {
    local expected="$1"
    local actual="$2"
    local message="$3"
    if [[ "$expected" != "$actual" ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  expected: ${expected}" >&2
        echo "  actual  : ${actual}" >&2
        return 1
    fi
}

function assert_not_contains() {
    local needle="$1"
    local haystack="$2"
    local message="$3"
    if [[ "$haystack" == *"$needle"* ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  unexpected: ${needle}" >&2
        echo "  actual    : ${haystack}" >&2
        return 1
    fi
}

export HOME="$TMP_DIR/home"
export USER="test-user"
export SOLARIZED_CYAN=""
export SOLARIZED_BLUE=""
export SOLARIZED_GREEN=""
export SOLARIZED_YELLOW=""
export RESET=""

source "$ROOT_DIR/config/zsh/50-prompt.zsh"

worktree_path="$HOME/.worktrees/github.com/papix/example-repo/feature/foo"
mkdir -p "$worktree_path"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$worktree_path" init -q
printf 'hello\n' >"$worktree_path/README.md"
git -C "$worktree_path" add README.md
git -C "$worktree_path" -c user.name=test -c user.email=test@example.com commit -q -m init

cd "$worktree_path"
assert_eq "[wt:example-repo/feature/foo]" "$(__dotfiles_prompt_worktree_label)" "prompt helper should show managed worktree name"
precmd
assert_eq "[wt:example-repo/feature/foo]" "${psvar[2]}" "precmd should prefer worktree label in managed worktrees"

repo_path="$HOME/.ghq/github.com/papix/example-repo"
mkdir -p "$repo_path"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$repo_path" init -q
printf 'hello\n' >"$repo_path/README.md"
git -C "$repo_path" add README.md
git -C "$repo_path" -c user.name=test -c user.email=test@example.com commit -q -m init

cd "$repo_path"
precmd
assert_not_contains "[wt:" "${psvar[2]}" "precmd should keep the normal vcs label outside managed worktrees"

echo "prompt_worktree_label_test: ok"
