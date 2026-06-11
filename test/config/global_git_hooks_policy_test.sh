#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
GIT_CONFIG_LIB="$ROOT_DIR/setup/lib/git-config.sh"
GLOBAL_PRE_COMMIT="$ROOT_DIR/config/git/hooks/pre-commit"
GLOBAL_PRE_PUSH="$ROOT_DIR/config/git/hooks/pre-push"
GLOBAL_DISPATCHER="$ROOT_DIR/config/git/hooks/lib/dispatcher.sh"

assert_file_exists() {
    local path="$1"
    if [[ ! -f "$path" ]]; then
        echo "ASSERTION FAILED: expected file $path" >&2
        return 1
    fi
}

assert_executable() {
    local path="$1"
    if [[ ! -x "$path" ]]; then
        echo "ASSERTION FAILED: expected executable file $path" >&2
        return 1
    fi
}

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

assert_text_contains() {
    local needle="$1"
    local text="$2"
    if ! printf '%s' "$text" | grep -F -- "$needle" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: expected to contain '$needle'" >&2
        echo "actual: $text" >&2
        return 1
    fi
}

# 期待: global hooksPath 用 dispatcher を dotfiles 管理する
assert_file_exists "$GLOBAL_PRE_COMMIT"
assert_file_exists "$GLOBAL_PRE_PUSH"
assert_file_exists "$GLOBAL_DISPATCHER"
assert_executable "$GLOBAL_PRE_COMMIT"
assert_executable "$GLOBAL_PRE_PUSH"
assert_contains 'set_config_file_target "/config/git/hooks/pre-commit" "${target_hooks}/pre-commit"' "$GIT_CONFIG_LIB"
assert_contains 'set_config_file_target "/config/git/hooks/pre-push" "${target_hooks}/pre-push"' "$GIT_CONFIG_LIB"
assert_contains 'set_config_file_target "/config/git/hooks/lib/dispatcher.sh" "${target_hooks}/lib/dispatcher.sh"' "$GIT_CONFIG_LIB"
assert_contains 'git config --global --type=path --get core.hooksPath' "$GIT_CONFIG_LIB"
assert_contains 'git config --global core.hooksPath "$target_hooks"' "$GIT_CONFIG_LIB"
assert_contains 'git config --global push.default nothing' "$GIT_CONFIG_LIB"
assert_contains 'git config --global dotfiles.previousHooksPath "$existing_hooks_path"' "$GIT_CONFIG_LIB"
assert_contains 'git hooks: Scanning existing repos for legacy post-checkout hooks' "$GIT_CONFIG_LIB"

# 期待: repo-local hook を chain し、--no-verify に依存しない
assert_contains 'DISPATCHER_PATH="${SCRIPT_DIR}/lib/dispatcher.sh"' "$GLOBAL_PRE_COMMIT"
assert_contains 'DISPATCHER_PATH="${SCRIPT_DIR}/lib/dispatcher.sh"' "$GLOBAL_PRE_PUSH"
assert_contains 'source "$DISPATCHER_PATH"' "$GLOBAL_PRE_COMMIT"
assert_contains 'source "$DISPATCHER_PATH"' "$GLOBAL_PRE_PUSH"
assert_contains 'dotfiles_hook_repo_hook_path()' "$GLOBAL_DISPATCHER"
assert_contains 'git rev-parse --git-common-dir' "$GLOBAL_DISPATCHER"
assert_contains 'dotfiles_hook_previous_hook_path()' "$GLOBAL_DISPATCHER"
assert_contains 'git config --global --type=path --get "$DOTFILES_HOOK_PREVIOUS_CONFIG_KEY"' "$GLOBAL_DISPATCHER"
assert_contains 'dotfiles_hook_canonical_path' "$GLOBAL_DISPATCHER"
assert_not_contains '--no-verify' "$GLOBAL_PRE_COMMIT"
assert_not_contains '--no-verify' "$GLOBAL_PRE_PUSH"
assert_not_contains '--no-verify' "$GLOBAL_DISPATCHER"

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
existing_hooks="$tmp_dir/existing-hooks"
mkdir -p "$existing_hooks"

setup_output="$(
    HOME="$tmp_dir/home" \
        XDG_CONFIG_HOME="$tmp_dir/config" \
        GIT_CONFIG_GLOBAL="$tmp_dir/global-gitconfig" \
        SETUP_SH="$ROOT_DIR/setup.sh" \
        EXISTING_HOOKS="$existing_hooks" \
        bash <<'EOF'
set -euo pipefail
source "$SETUP_SH"
git config --global core.hooksPath "$EXISTING_HOOKS"
setup_git_config
printf 'CORE_HOOKS=%s\n' "$(git config --global --get core.hooksPath)"
printf 'PREVIOUS_HOOKS=%s\n' "$(git config --global --get dotfiles.previousHooksPath)"
EOF
)"

assert_text_contains "CORE_HOOKS=$tmp_dir/config/git/hooks" "$setup_output"
assert_text_contains "PREVIOUS_HOOKS=$existing_hooks" "$setup_output"

tilde_home="$tmp_dir/tilde-home"
mkdir -p "$tilde_home/old-hooks"
tilde_output="$(
    HOME="$tilde_home" \
        XDG_CONFIG_HOME="$tmp_dir/tilde-config" \
        GIT_CONFIG_GLOBAL="$tmp_dir/tilde-global-gitconfig" \
        SETUP_SH="$ROOT_DIR/setup.sh" \
        bash <<'EOF'
set -euo pipefail
source "$SETUP_SH"
git config --global core.hooksPath '~/old-hooks'
setup_git_config
printf 'PREVIOUS_HOOKS=%s\n' "$(git config --global --get dotfiles.previousHooksPath)"
EOF
)"

assert_text_contains "PREVIOUS_HOOKS=$tilde_home/old-hooks" "$tilde_output"

echo "global_git_hooks_policy_test: ok"
