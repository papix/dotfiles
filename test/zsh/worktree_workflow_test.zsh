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

function assert_file_exists() {
    local path="$1"
    local message="$2"
    if [[ ! -e "$path" ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  missing: ${path}" >&2
        return 1
    fi
}

function assert_file_not_exists() {
    local path="$1"
    local message="$2"
    if [[ -e "$path" ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  unexpected: ${path}" >&2
        return 1
    fi
}

function assert_symlink_exists() {
    local path="$1"
    local message="$2"
    if [[ ! -L "$path" ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  missing symlink: ${path}" >&2
        return 1
    fi
}

function assert_executable() {
    local path="$1"
    local message="$2"
    if [[ ! -x "$path" ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  not executable: ${path}" >&2
        return 1
    fi
}

function real_path() {
    local path="$1"
    (
        builtin cd -- "$path" >/dev/null 2>&1 && pwd -P
    )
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

function assert_contains() {
    local needle="$1"
    local haystack="$2"
    local message="$3"
    if [[ "$haystack" != *"$needle"* ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  expected: ${needle}" >&2
        echo "  actual  : ${haystack}" >&2
        return 1
    fi
}

function zle() { return 0 }
function bindkey() {
    printf '%s\n' "${(j:\t:)@}" >> "$BINDKEY_MOCK_LOG"
}
function peco() { cat }

export HOME="$TMP_DIR/home"
export XDG_CONFIG_HOME="$HOME/.config"
mkdir -p "$HOME/.ghq/github.com/papix/example-repo"
BINDKEY_MOCK_LOG="$TMP_DIR/bindkey.log"
: > "$BINDKEY_MOCK_LOG"

repo_path="$HOME/.ghq/github.com/papix/example-repo"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$repo_path" init -q
printf 'hello\n' >"$repo_path/README.md"
printf '.env*.local\nconfig/*.local\napps/*/.env.local\nglobal-secrets/*.local\nbad-qualifier/*.local\n' >"$repo_path/.gitignore"
git -C "$repo_path" add README.md .gitignore
git -C "$repo_path" -c user.name=test -c user.email=test@example.com commit -q -m init
initial_branch="$(git -C "$repo_path" symbolic-ref --short HEAD)"
remote_path="$TMP_DIR/origin.git"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git init --bare -q "$remote_path"
git -C "$repo_path" remote add origin "$remote_path"
git -C "$repo_path" push -q -u origin "$initial_branch"
git -C "$repo_path" branch merged-cleanup
git -C "$repo_path" branch develop
git -C "$repo_path" branch gone-cleanup
git -C "$repo_path" push -q origin gone-cleanup
git -C "$repo_path" branch --set-upstream-to origin/gone-cleanup gone-cleanup >/dev/null
git -C "$repo_path" push -q origin :gone-cleanup
git -C "$repo_path" fetch -q --prune origin

unset TMUX
unset SSH_CONNECTION
unset TERM_PROGRAM
unset VSCODE_INJECTION
unset DISABLE_AUTO_TMUX
unset CMUX_WORKSPACE_ID
unset CMUX_SURFACE_ID
export PS1=""
typeset -gA COMMAND_CACHE

function tmux() { return 1 }
function ghq() {
    if [[ "${1:-}" == "root" ]]; then
        print -r -- "$HOME/.ghq"
        return 0
    fi
    if [[ "${1:-}" == "list" && "${2:-}" == "--full-path" ]]; then
        print -r -- "$repo_path"
        return 0
    fi
    return 1
}

source "$ROOT_DIR/config/zsh/81-git.zsh"
source "$ROOT_DIR/config/zsh/82-tmux.zsh"

for fn in work wt __wt_new __wt_open __wt_where __wt_done __wt_remove __wt_prune __wt_doctor __wt_worktree_root_path git-switch-worktree git-peco-switch; do
    if ! typeset -f "$fn" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: expected function ${fn} to be defined" >&2
        exit 1
    fi
done

if typeset -f work-new >/dev/null 2>&1 || typeset -f work-prune >/dev/null 2>&1; then
    echo "ASSERTION FAILED: work should not expose worktree subcommands" >&2
    exit 1
fi
for fn in wt-new wt-open wt-list wt-remove wt-prune wt-doctor wt-help wt-worktree-root-path; do
    if typeset -f "$fn" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: wt should expose subcommands only through 'wt <subcommand>': ${fn}" >&2
        exit 1
    fi
done

for script in work wt git-switch-worktree; do
    assert_executable "$ROOT_DIR/bin/$script" "expected $script to be installed as a script"
done
assert_executable "$ROOT_DIR/bin/dotfiles-ai-run" "expected dotfiles-ai-run to be installed as a script"

ai_command="$(__dotfiles_ai_command_line codex '--flag "two words" ; touch /tmp/pwn')"
assert_contains "$ROOT_DIR/bin/dotfiles-ai-run codex" "$ai_command" "AI command should use the safe launcher"
assert_not_contains "; touch" "$ai_command" "AI command should quote local args before sending them to a shell"

resolved_wt="$(PATH="$ROOT_DIR/bin:$PATH" zsh -df -c 'command -v wt')"
assert_eq "$ROOT_DIR/bin/wt" "$resolved_wt" "wt should be discoverable from PATH as a script"

bindkey_invocations="$(cat "$BINDKEY_MOCK_LOG")"
assert_contains "^b\\tgit-peco-switch" "$bindkey_invocations" "Ctrl+B should be bound to git-peco-switch"

cd "$repo_path"
target_path="$(__wt_worktree_root_path feature-foo)"
expected_path="$HOME/.worktrees/github.com/papix/example-repo/feature-foo"
assert_eq "$expected_path" "$target_path" "__wt_worktree_root_path should use WORKTREE_BASE_DIR fallback with ghq path"

set +e
unsafe_branch_output="$(__wt_worktree_root_path '../outside' 2>/dev/null)"
unsafe_branch_exit_code=$?
set -e
assert_eq "1" "$unsafe_branch_exit_code" "__wt_worktree_root_path should reject branch names that escape the worktree root"
assert_eq "" "$unsafe_branch_output" "__wt_worktree_root_path should not print a path for unsafe branch names"

malicious_repo_path="$TMP_DIR/remote-path-repo"
mkdir -p "$malicious_repo_path"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$malicious_repo_path" init -q
printf 'malicious\n' >"$malicious_repo_path/README.md"
git -C "$malicious_repo_path" add README.md
git -C "$malicious_repo_path" -c user.name=test -c user.email=test@example.com commit -q -m init
git -C "$malicious_repo_path" remote add origin 'https://example.com/a/../../../../outside/repo.git'
(
    cd "$malicious_repo_path"
    function ghq() { return 1 }
    set +e
    malicious_output="$(__wt_worktree_root_path safe-branch 2>/dev/null)"
    malicious_exit_code=$?
    set -e
    assert_eq "1" "$malicious_exit_code" "__wt_worktree_root_path should reject traversal in remote-derived repository paths"
    assert_eq "" "$malicious_output" "__wt_worktree_root_path should not print a path for unsafe remote-derived paths"
)

wt new feature-foo >/dev/null 2>&1
assert_file_exists "$expected_path/.git" "wt new should create a linked worktree"
expected_real_path="$(real_path "$expected_path")"
assert_eq "$expected_real_path" "$PWD" "wt new should cd into the created worktree outside tmux/cmux"
current_branch="$(git symbolic-ref --short HEAD 2>/dev/null || true)"
assert_eq "feature-foo" "$current_branch" "wt new should check out the requested branch inside the new worktree"
where_output="$(wt where)"
assert_contains "linked clean feature-foo" "$where_output" "wt where should show linked worktree state"
assert_contains "$expected_real_path" "$where_output" "wt where should show the current worktree path"
assert_contains "label: github.com/papix/example-repo/feature-foo" "$where_output" "wt where should show a full managed label"
where_porcelain="$(wt where --porcelain)"
assert_contains $'kind\tlinked' "$where_porcelain" "wt where --porcelain should include kind"
assert_contains $'branch\tfeature-foo' "$where_porcelain" "wt where --porcelain should include branch"

cd "$repo_path"
wt new done-delete >/dev/null 2>&1
done_delete_path="$HOME/.worktrees/github.com/papix/example-repo/done-delete"
done_delete_real_path="$(real_path "$done_delete_path")"
done_log="$TMP_DIR/wt-done-delete.log"
wt done >"$done_log"
done_output="$(cat "$done_log")"
assert_contains "Removed worktree: $done_delete_real_path" "$done_output" "wt done should remove the current linked worktree"
assert_contains "Deleted branch done-delete" "$done_output" "wt done should delete a safely merged branch"
assert_eq "$repo_path" "$PWD" "wt done should move an interactive shell back to the main worktree"
assert_not_contains "$done_delete_path" "$(git -C "$repo_path" worktree list --porcelain)" "wt done should remove worktree metadata"
if git -C "$repo_path" show-ref --verify --quiet refs/heads/done-delete; then
    echo "ASSERTION FAILED: wt done should delete the done branch" >&2
    exit 1
fi

wt new done-keep >/dev/null 2>&1
done_keep_path="$HOME/.worktrees/github.com/papix/example-repo/done-keep"
done_keep_real_path="$(real_path "$done_keep_path")"
done_keep_log="$TMP_DIR/wt-done-keep.log"
wt done --keep-branch >"$done_keep_log"
done_keep_output="$(cat "$done_keep_log")"
assert_contains "Removed worktree: $done_keep_real_path" "$done_keep_output" "wt done --keep-branch should still remove the worktree"
assert_contains "Kept branch: done-keep" "$done_keep_output" "wt done --keep-branch should keep the branch"
if ! git -C "$repo_path" show-ref --verify --quiet refs/heads/done-keep; then
    echo "ASSERTION FAILED: wt done --keep-branch should keep the branch" >&2
    exit 1
fi

cd "$repo_path"
git-switch-worktree feature-foo >/dev/null 2>&1
assert_eq "$expected_real_path" "$PWD" "git-switch-worktree should open the selected worktree"

cd "$repo_path"
function date() {
    if [[ "${1:-}" == "+%Y%m%d-%H%M%S" ]]; then
        print -r -- "20260102-030405"
        return 0
    fi

    command date "$@"
}

wt new >/dev/null 2>&1
auto_branch="$(git symbolic-ref --short HEAD 2>/dev/null || true)"
auto_path="$HOME/.worktrees/github.com/papix/example-repo/worktree-20260102-030405"
auto_real_path="$(real_path "$auto_path")"
assert_eq "worktree-20260102-030405" "$auto_branch" "wt new without args should generate a worktree name"
assert_file_exists "$auto_path/.git" "wt new without args should create a linked worktree"
assert_eq "$auto_real_path" "$PWD" "wt new without args should cd into the generated worktree"

cd "$repo_path"
wt new >/dev/null 2>&1
auto_branch="$(git symbolic-ref --short HEAD 2>/dev/null || true)"
auto_path="$HOME/.worktrees/github.com/papix/example-repo/worktree-20260102-030405-2"
auto_real_path="$(real_path "$auto_path")"
assert_eq "worktree-20260102-030405-2" "$auto_branch" "wt new without args should avoid generated name conflicts"
assert_file_exists "$auto_path/.git" "wt new without args should create a uniquely named worktree"
assert_eq "$auto_real_path" "$PWD" "wt new without args should cd into the uniquely named worktree"

unfunction date

cd "$repo_path"
printf 'SECRET=source\n' >"$repo_path/.env.local"
printf 'MODE=development\n' >"$repo_path/.env.development.local"
printf 'PROD=source\n' >"$repo_path/.env.production"
mkdir -p "$repo_path/config" "$repo_path/apps/api" "$repo_path/global-secrets" "$repo_path/bad-qualifier" "$HOME/.config/wt"
printf 'CONFIG_SECRET=source\n' >"$repo_path/config/app.local"
printf 'APP_SECRET=source\n' >"$repo_path/apps/api/.env.local"
printf 'GLOBAL_SECRET=source\n' >"$repo_path/global-secrets/tool.local"
printf 'QUALIFIER_SECRET=source\n' >"$repo_path/bad-qualifier/hidden.local"
printf 'VISIBLE=source\n' >"$repo_path/not-ignored.local"
printf 'config/*.local\napps/*/.env.local\nnot-ignored.local\n../outside.local\n[\nbad-qualifier/*(N)\n' >"$repo_path/.worktreeinclude"
printf 'global-secrets/*.local\n' >"$HOME/.config/wt/include"
printf 'OUTSIDE_SECRET=source\n' >"$TMP_DIR/outside-secret"
ln -s "$TMP_DIR/outside-secret" "$repo_path/config/symlink.local"

wt new feature-no-env >/dev/null 2>&1
no_env_path="$HOME/.worktrees/github.com/papix/example-repo/feature-no-env"
assert_file_exists "$no_env_path/.git" "wt new without --copy-local-env should create a linked worktree"
assert_file_not_exists "$no_env_path/.env.local" "wt new should not copy .env.local by default"
assert_file_not_exists "$no_env_path/.env.development.local" "wt new should not copy .env.*.local by default"
assert_file_not_exists "$no_env_path/config/app.local" "wt new should not copy allowlisted local files by default"

cd "$repo_path"
wt new --copy-local-env feature-env >/dev/null 2>&1
copy_env_path="$HOME/.worktrees/github.com/papix/example-repo/feature-env"
assert_file_exists "$copy_env_path/.env.local" "wt new --copy-local-env should copy .env.local"
assert_file_exists "$copy_env_path/.env.development.local" "wt new --copy-local-env should copy .env.*.local"
assert_file_exists "$copy_env_path/config/app.local" "wt new --copy-local-env should copy repo allowlisted local files"
assert_file_exists "$copy_env_path/apps/api/.env.local" "wt new --copy-local-env should copy repo allowlisted nested files"
assert_file_exists "$copy_env_path/global-secrets/tool.local" "wt new --copy-local-env should copy user allowlisted local files"
assert_file_not_exists "$copy_env_path/config/symlink.local" "wt new --copy-local-env should not copy symlinked local files"
assert_file_not_exists "$copy_env_path/.env.production" "wt new --copy-local-env should not copy non-local env files"
assert_file_not_exists "$copy_env_path/not-ignored.local" "wt new --copy-local-env should skip allowlisted files that are not ignored"
assert_file_not_exists "$copy_env_path/bad-qualifier/hidden.local" "wt new --copy-local-env should not evaluate zsh glob qualifiers from allowlists"
assert_eq "SECRET=source" "$(cat "$copy_env_path/.env.local")" "copied .env.local should keep source content"
assert_eq "MODE=development" "$(cat "$copy_env_path/.env.development.local")" "copied .env.*.local should keep source content"
assert_eq "CONFIG_SECRET=source" "$(cat "$copy_env_path/config/app.local")" "copied repo allowlisted file should keep source content"
assert_eq "APP_SECRET=source" "$(cat "$copy_env_path/apps/api/.env.local")" "copied repo allowlisted nested file should keep source content"
assert_eq "GLOBAL_SECRET=source" "$(cat "$copy_env_path/global-secrets/tool.local")" "copied user allowlisted file should keep source content"

cd "$repo_path"
wt new feature-env-existing >/dev/null 2>&1
existing_env_path="$HOME/.worktrees/github.com/papix/example-repo/feature-env-existing"
printf 'KEEP=target\n' >"$existing_env_path/.env.local"
ln -s "$TMP_DIR/dangling-target" "$existing_env_path/.env.development.local"
__wt_copy_local_env_files "$repo_path" "$existing_env_path" >/dev/null 2>&1
assert_eq "KEEP=target" "$(cat "$existing_env_path/.env.local")" "local env copy should not overwrite existing target files"
assert_file_not_exists "$TMP_DIR/dangling-target" "local env copy should not write through dangling target symlinks"
assert_symlink_exists "$existing_env_path/.env.development.local" "local env copy should preserve existing target symlinks"

printf 'SECRET=changed\n' >"$repo_path/.env.local"
cd "$repo_path"
wt new --copy-local-env feature-no-env >/dev/null 2>&1
assert_file_not_exists "$no_env_path/.env.local" "wt new --copy-local-env should not copy into a reused worktree"

tracked_env_repo_path="$HOME/.ghq/github.com/papix/tracked-env-repo"
mkdir -p "$tracked_env_repo_path"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$tracked_env_repo_path" init -q
printf '.env*.local\n' >"$tracked_env_repo_path/.gitignore"
printf 'tracked\n' >"$tracked_env_repo_path/.env.local"
git -C "$tracked_env_repo_path" add .gitignore
git -C "$tracked_env_repo_path" add -f .env.local
git -C "$tracked_env_repo_path" -c user.name=test -c user.email=test@example.com commit -q -m init
(
    cd "$tracked_env_repo_path"
    wt new tracked-env-target >/dev/null 2>&1
)
tracked_env_target_path="$HOME/.worktrees/github.com/papix/tracked-env-repo/tracked-env-target"
rm "$tracked_env_target_path/.env.local"
printf 'modified\n' >"$tracked_env_repo_path/.env.local"
__wt_copy_local_env_files "$tracked_env_repo_path" "$tracked_env_target_path" >/dev/null 2>&1
assert_file_not_exists "$tracked_env_target_path/.env.local" "local env copy should skip tracked source files"

cd "$repo_path"
script_bin="$TMP_DIR/script-bin"
mkdir -p "$script_bin"
cat >"$script_bin/ghq" <<EOF
#!/usr/bin/env sh
if [ "\${1:-}" = "root" ]; then
    printf '%s\n' "$HOME/.ghq"
    exit 0
fi
exit 1
EOF
chmod +x "$script_bin/ghq"

script_path="$(PATH="$script_bin:$PATH" "$ROOT_DIR/bin/wt" new feature-script 2>/dev/null)"
expected_script_path="$HOME/.worktrees/github.com/papix/example-repo/feature-script"
expected_script_real_path="$(real_path "$expected_script_path")"
assert_eq "$expected_script_real_path" "$script_path" "bin/wt new should print the worktree path for non-interactive callers"
assert_file_exists "$expected_script_path/.git" "bin/wt new should create a linked worktree"
assert_eq "$repo_path" "$PWD" "bin/wt new should not rely on changing the parent shell cwd"

script_copy_path="$(PATH="$script_bin:$PATH" "$ROOT_DIR/bin/wt" new --copy-local-env feature-script-env 2>/dev/null)"
expected_script_copy_path="$HOME/.worktrees/github.com/papix/example-repo/feature-script-env"
expected_script_copy_real_path="$(real_path "$expected_script_copy_path")"
assert_eq "$expected_script_copy_real_path" "$script_copy_path" "bin/wt new --copy-local-env should print the worktree path for non-interactive callers"
assert_file_exists "$expected_script_copy_path/.env.local" "bin/wt new --copy-local-env should copy .env.local"
assert_eq "SECRET=changed" "$(cat "$expected_script_copy_path/.env.local")" "bin/wt new --copy-local-env should copy the current source env file"

switch_script_path="$(PATH="$script_bin:$PATH" "$ROOT_DIR/bin/git-switch-worktree" feature-script 2>/dev/null)"
assert_eq "$expected_script_real_path" "$switch_script_path" "bin/git-switch-worktree should print the selected worktree path"

other_repo_path="$HOME/.ghq/github.com/papix/other-repo"
mkdir -p "$other_repo_path"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$other_repo_path" init -q
printf 'other\n' >"$other_repo_path/README.md"
git -C "$other_repo_path" add README.md
git -C "$other_repo_path" -c user.name=test -c user.email=test@example.com commit -q -m init
(
    cd "$other_repo_path"
    wt new unrelated-worktree >/dev/null 2>&1
)
unrelated_worktree_path="$HOME/.worktrees/github.com/papix/other-repo/unrelated-worktree"
assert_file_exists "$unrelated_worktree_path/.git" "test fixture should create another repository worktree"

cd "$repo_path"
peco_switch_log="$TMP_DIR/peco-switch.log"
: >"$peco_switch_log"
function peco() {
    local candidate=""
    local selected_candidate=""
    while IFS= read -r candidate; do
        print -r -- "$candidate" >> "$peco_switch_log"
        if [[ -z "$selected_candidate" && "$candidate" == $'[branch]\tdevelop' ]]; then
            selected_candidate="$candidate"
        fi
    done
    if [[ -n "$selected_candidate" ]]; then
        print -r -- "$selected_candidate"
    fi
    return 0
}

BUFFER=""
CURSOR=0
git-peco-switch >/dev/null 2>&1
assert_eq "develop" "$(git -C "$repo_path" symbolic-ref --short HEAD 2>/dev/null || true)" "git-peco-switch should switch to a selected branch"
peco_switch_candidates="$(cat "$peco_switch_log")"
assert_contains $'[branch]\t'"$initial_branch" "$peco_switch_candidates" "git-peco-switch should label the current checkout branch as a branch"
assert_not_contains $'[worktree]\t'"$initial_branch" "$peco_switch_candidates" "git-peco-switch should not label the current checkout branch as a worktree"
assert_contains $'[branch]\tdevelop' "$peco_switch_candidates" "git-peco-switch should label branch candidates"
assert_contains $'[worktree]\tfeature-script' "$peco_switch_candidates" "git-peco-switch should label worktree candidates"
assert_not_contains $'[worktree]\tunrelated-worktree' "$peco_switch_candidates" "git-peco-switch should hide worktrees from other repositories"
assert_not_contains "$expected_script_real_path" "$peco_switch_candidates" "git-peco-switch should not show worktree paths in peco candidates"
git -C "$repo_path" checkout -q "$initial_branch"

unfunction peco
function peco() { cat }

cd "$repo_path"

tmp_bin="$TMP_DIR/bin"
mkdir -p "$tmp_bin"
cat >"$tmp_bin/cmux" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

printf '%s\n' "$*" >> "$CMUX_LOG"
printf 'OK workspace:7\n'
EOF
chmod +x "$tmp_bin/cmux"

old_path="$PATH"
export PATH="$tmp_bin:$PATH"
export CMUX_LOG="$TMP_DIR/cmux.log"
export CMUX_WORKSPACE_ID="workspace:1"
export CMUX_SURFACE_ID="surface:1"
: >"$CMUX_LOG"

wt open feature-foo >/dev/null 2>&1
cmux_invocations="$(cat "$CMUX_LOG")"
assert_contains "new-workspace --name feature-foo --cwd $expected_real_path" "$cmux_invocations" "wt open should create a plain cmux workspace for the worktree"
assert_not_contains "claude" "$cmux_invocations" "wt open should not launch AI tools implicitly"
assert_not_contains "codex" "$cmux_invocations" "wt open should not launch AI tools implicitly"

function peco() {
    local candidate=""
    while IFS= read -r candidate; do
        if [[ "$candidate" == "$expected_path" ]]; then
            print -r -- "$candidate"
            return 0
        fi
    done
    return 0
}

: >"$CMUX_LOG"
wt open >/dev/null 2>&1
cmux_invocations="$(cat "$CMUX_LOG")"
assert_contains "new-workspace --name feature-foo --cwd $expected_real_path" "$cmux_invocations" "wt open without args should select a worktree with peco"

BUFFER=""
CURSOR=0
: >"$CMUX_LOG"
function peco() {
    local candidate=""
    while IFS= read -r candidate; do
        if [[ "$candidate" == $'[worktree]\tfeature-foo' ]]; then
            print -r -- "$candidate"
            return 0
        fi
    done
    return 0
}

git-peco-switch >/dev/null 2>&1
cmux_invocations="$(cat "$CMUX_LOG")"
assert_eq "" "$cmux_invocations" "git-peco-switch should not open a new cmux workspace for a selected worktree"
assert_eq "$expected_real_path" "$PWD" "git-peco-switch should cd to the selected worktree"

unfunction peco
function peco() { cat }

export PATH="$old_path"
unset CMUX_LOG
unset CMUX_WORKSPACE_ID
unset CMUX_SURFACE_ID

cd "$repo_path"
rm -rf "$expected_path"
before_prune="$(git -C "$repo_path" worktree list --porcelain)"
if [[ "$before_prune" != *"$expected_path"* ]]; then
    echo "ASSERTION FAILED: expected stale worktree metadata before prune" >&2
    exit 1
fi

printf 'dirty\n' >"$expected_script_path/dirty.txt"

doctor_output="$(wt doctor)"
assert_contains "Worktree doctor" "$doctor_output" "wt doctor should print a summary header"
assert_contains "Scope: current repository" "$doctor_output" "wt doctor should default to the current repository scope"
assert_contains "Fetch: skipped (use --fetch)" "$doctor_output" "wt doctor should not fetch by default"
assert_contains "Merged local branches:" "$doctor_output" "wt doctor should include merged branch candidates"
assert_contains "  merged-cleanup" "$doctor_output" "wt doctor should include merged local branches"
assert_not_contains "  develop" "$doctor_output" "wt doctor should protect develop"
assert_contains "Gone upstream branches:" "$doctor_output" "wt doctor should include gone upstream candidates"
assert_contains "  gone-cleanup" "$doctor_output" "wt doctor should include gone upstream branches"
assert_contains "Stale worktree metadata (dry-run):" "$doctor_output" "wt doctor should include dry-run prune metadata"
assert_contains "worktrees/feature-foo" "$doctor_output" "wt doctor should show stale worktree metadata without pruning it"
assert_contains "Current repository worktrees:" "$doctor_output" "wt doctor should include current repository worktrees"
assert_contains "main   dirty $initial_branch" "$doctor_output" "wt doctor should identify the main worktree"
assert_contains "dirty feature-script" "$doctor_output" "wt doctor should mark dirty worktrees without treating them as clean"
assert_not_contains "unrelated-worktree" "$doctor_output" "wt doctor should hide other repositories by default"

doctor_all_output="$(wt doctor --all-repos)"
assert_contains "Scope: all managed worktrees" "$doctor_all_output" "wt doctor --all-repos should report all managed worktrees"
assert_contains "Managed worktrees:" "$doctor_all_output" "wt doctor --all-repos should include managed worktrees"
assert_contains "unrelated-worktree" "$doctor_all_output" "wt doctor --all-repos should include other repositories"

cd "$expected_script_path"
set +e
dirty_done_output="$(wt done 2>&1)"
dirty_done_exit_code=$?
set -e
assert_eq "1" "$dirty_done_exit_code" "wt done should fail on dirty worktrees"
assert_contains "refuses to remove a dirty worktree" "$dirty_done_output" "wt done should explain dirty worktree refusal"
assert_file_exists "$expected_script_path/.git" "wt done should keep a dirty worktree"
cd "$repo_path"

after_doctor="$(git -C "$repo_path" worktree list --porcelain)"
assert_contains "$expected_path" "$after_doctor" "wt doctor should not prune stale worktree metadata"

real_git="$(command -v git)"
fetch_bin="$TMP_DIR/fetch-bin"
mkdir -p "$fetch_bin"
cat >"$fetch_bin/git" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == "fetch" ]]; then
    printf '%s\n' "$*" >> "$WT_FETCH_LOG"
fi

exec "$REAL_GIT" "$@"
EOF
chmod +x "$fetch_bin/git"
export REAL_GIT="$real_git"
export WT_FETCH_LOG="$TMP_DIR/wt-fetch.log"
: >"$WT_FETCH_LOG"

PATH="$fetch_bin:$PATH" wt doctor >/dev/null
assert_eq "" "$(cat "$WT_FETCH_LOG")" "wt doctor should not fetch unless --fetch is passed"

PATH="$fetch_bin:$PATH" wt doctor --fetch >/dev/null
assert_contains "fetch --prune --prune-tags" "$(cat "$WT_FETCH_LOG")" "wt doctor --fetch should prune remote refs before reporting"

cat >"$fetch_bin/git" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == "fetch" ]]; then
    printf '%s\n' "$*" >> "$WT_FETCH_LOG"
    exit 42
fi

exec "$REAL_GIT" "$@"
EOF
chmod +x "$fetch_bin/git"

set +e
PATH="$fetch_bin:$PATH" wt doctor --fetch >/dev/null
fetch_failure_exit_code=$?
set -e
assert_eq "42" "$fetch_failure_exit_code" "wt doctor --fetch should fail when fetch fails"

wt prune stale >/dev/null 2>&1

after_prune="$(git -C "$repo_path" worktree list --porcelain)"
assert_not_contains "$expected_path" "$after_prune" "wt prune stale should remove metadata for deleted linked worktrees"

echo "worktree_workflow_test: ok"
