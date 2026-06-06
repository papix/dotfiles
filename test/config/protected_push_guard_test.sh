#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
HOOK="$ROOT_DIR/config/git/hooks/pre-push"
ZERO_SHA="0000000000000000000000000000000000000000"
LOCAL_SHA="1111111111111111111111111111111111111111"
REMOTE_SHA="2222222222222222222222222222222222222222"

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
export GIT_CONFIG_GLOBAL="$tmp_dir/global-gitconfig"

repo_dir="$tmp_dir/repo"
mkdir -p "$tmp_dir/empty-template"
git -c init.defaultBranch=main init --template="$tmp_dir/empty-template" "$repo_dir" >/dev/null
hook_exit_code=0

assert_success() {
    local label="$1"
    local exit_code="$2"
    local output_file="$3"

    if [[ "$exit_code" -ne 0 ]]; then
        echo "ASSERTION FAILED: expected success: $label" >&2
        cat "$output_file" >&2
        return 1
    fi
}

assert_failure() {
    local label="$1"
    local exit_code="$2"
    local output_file="$3"

    if [[ "$exit_code" -eq 0 ]]; then
        echo "ASSERTION FAILED: expected failure: $label" >&2
        cat "$output_file" >&2
        return 1
    fi
}

assert_file_contains() {
    local needle="$1"
    local file="$2"
    if ! grep -F -- "$needle" "$file" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: expected to contain '$needle' in $file" >&2
        cat "$file" >&2
        return 1
    fi
}

assert_file_not_exists() {
    local path="$1"
    if [[ -e "$path" ]]; then
        echo "ASSERTION FAILED: expected file not to exist: $path" >&2
        return 1
    fi
}

assert_failure_code() {
    local label="$1"
    local expected="$2"
    local actual="$3"
    local output_file="$4"

    if [[ "$actual" -ne "$expected" ]]; then
        echo "ASSERTION FAILED: expected $label to exit $expected, got $actual" >&2
        cat "$output_file" >&2
        return 1
    fi
}

run_hook() {
    local input="$1"
    local output_file="$2"
    shift 2

    set +e
    (
        cd "$repo_dir"
        printf '%s\n' "$input" | "$@" "$HOOK" origin git@example.com:papix/repo.git
    ) >"$output_file" 2>&1
    hook_exit_code=$?
    set -e
    return 0
}

protected_input="refs/heads/main ${LOCAL_SHA} refs/heads/main ${REMOTE_SHA}"
feature_input="refs/heads/feature/example ${LOCAL_SHA} refs/heads/feature/example ${REMOTE_SHA}"
delete_input="(delete) ${ZERO_SHA} refs/heads/main ${REMOTE_SHA}"

output_file="$tmp_dir/output"

run_hook "$protected_input" "$output_file"
exit_code=$hook_exit_code
assert_failure "protected branch push" "$exit_code" "$output_file"
assert_file_contains "Protected branch push blocked: refs/heads/main" "$output_file"

run_hook "$feature_input" "$output_file"
exit_code=$hook_exit_code
assert_success "feature branch push" "$exit_code" "$output_file"

run_hook "$delete_input" "$output_file"
exit_code=$hook_exit_code
assert_success "delete push" "$exit_code" "$output_file"

run_hook "$protected_input" "$output_file" env VIBE_ALLOW_PROTECTED_PUSH=1
exit_code=$hook_exit_code
assert_success "explicitly allowed protected branch push" "$exit_code" "$output_file"

chain_capture="$tmp_dir/chain-stdin"
chain_args="$tmp_dir/chain-args"
mkdir -p "$repo_dir/.git/hooks"
rm -f "$repo_dir/.git/hooks/pre-push"
cat >"$repo_dir/.git/hooks/pre-push" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

cat >"$CHAIN_CAPTURE"
printf '%s\n' "$*" >"$CHAIN_ARGS"
EOF
chmod +x "$repo_dir/.git/hooks/pre-push"

run_hook "$feature_input" "$output_file" env CHAIN_CAPTURE="$chain_capture" CHAIN_ARGS="$chain_args"
exit_code=$hook_exit_code
assert_success "repo-local hook chain" "$exit_code" "$output_file"
assert_file_contains "$feature_input" "$chain_capture"
assert_file_contains "origin git@example.com:papix/repo.git" "$chain_args"

rm -f "$repo_dir/.git/hooks/pre-push"

previous_hooks="$tmp_dir/previous-hooks"
previous_capture="$tmp_dir/previous-stdin"
previous_args="$tmp_dir/previous-args"
mkdir -p "$previous_hooks"
cat >"$previous_hooks/pre-push" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

cat >"$PREVIOUS_CAPTURE"
printf '%s\n' "$*" >"$PREVIOUS_ARGS"
EOF
chmod +x "$previous_hooks/pre-push"

git config --global dotfiles.previousHooksPath "$previous_hooks"
run_hook "$feature_input" "$output_file" env PREVIOUS_CAPTURE="$previous_capture" PREVIOUS_ARGS="$previous_args"
exit_code=$hook_exit_code
assert_success "previous hooksPath pre-push chain" "$exit_code" "$output_file"
assert_file_contains "$feature_input" "$previous_capture"
assert_file_contains "origin git@example.com:papix/repo.git" "$previous_args"

tilde_home="$tmp_dir/tilde-home"
mkdir -p "$tilde_home/previous-hooks"
cat >"$tilde_home/previous-hooks/pre-push" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

cat >"$TILDE_CAPTURE"
EOF
chmod +x "$tilde_home/previous-hooks/pre-push"

# shellcheck disable=SC2088
git config --global dotfiles.previousHooksPath '~/previous-hooks'
run_hook "$feature_input" "$output_file" env HOME="$tilde_home" TILDE_CAPTURE="$previous_capture"
exit_code=$hook_exit_code
assert_success "tilde previous pre-push chain" "$exit_code" "$output_file"
assert_file_contains "$feature_input" "$previous_capture"

rm -f "$previous_capture" "$previous_args"
run_hook "$protected_input" "$output_file" env PREVIOUS_CAPTURE="$previous_capture" PREVIOUS_ARGS="$previous_args"
exit_code=$hook_exit_code
assert_failure "protected branch blocks before previous hook" "$exit_code" "$output_file"
assert_file_not_exists "$previous_capture"
assert_file_not_exists "$previous_args"

git config --global dotfiles.previousHooksPath "$(dirname "$HOOK")"
run_hook "$feature_input" "$output_file"
exit_code=$hook_exit_code
assert_success "self previous pre-push chain skip" "$exit_code" "$output_file"

cat >"$previous_hooks/pre-push" <<'EOF'
#!/usr/bin/env bash
exit 33
EOF
chmod +x "$previous_hooks/pre-push"

git config --global dotfiles.previousHooksPath "$previous_hooks"
run_hook "$feature_input" "$output_file"
exit_code=$hook_exit_code
assert_failure_code "previous pre-push hook failure" 33 "$exit_code" "$output_file"

echo "protected_push_guard_test: ok"
