#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
HOOK="$ROOT_DIR/config/git/hooks/pre-commit"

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

assert_file_contains() {
    local needle="$1"
    local file="$2"
    if ! grep -F -- "$needle" "$file" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: expected to contain '$needle' in $file" >&2
        cat "$file" >&2
        return 1
    fi
}

run_hook() {
    local output_file="$1"
    shift

    set +e
    (
        cd "$repo_dir"
        "$@" "$HOOK" --example
    ) >"$output_file" 2>&1
    hook_exit_code=$?
    set -e
    return 0
}

output_file="$tmp_dir/output"
repo_capture="$tmp_dir/repo-pre-commit"
previous_capture="$tmp_dir/previous-pre-commit"
previous_hooks="$tmp_dir/previous-hooks"

mkdir -p "$repo_dir/.git/hooks" "$previous_hooks"
cat >"$repo_dir/.git/hooks/pre-commit" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

printf 'repo:%s\n' "$*" >"$REPO_CAPTURE"
EOF
chmod +x "$repo_dir/.git/hooks/pre-commit"

cat >"$previous_hooks/pre-commit" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

printf 'previous:%s\n' "$*" >"$PREVIOUS_CAPTURE"
EOF
chmod +x "$previous_hooks/pre-commit"

git config --global dotfiles.previousHooksPath "$previous_hooks"
run_hook "$output_file" env REPO_CAPTURE="$repo_capture" PREVIOUS_CAPTURE="$previous_capture"
exit_code=$hook_exit_code
assert_success "repo-local and previous pre-commit chain" "$exit_code" "$output_file"
assert_file_contains "repo:--example" "$repo_capture"
assert_file_contains "previous:--example" "$previous_capture"

tilde_home="$tmp_dir/tilde-home"
mkdir -p "$tilde_home/previous-hooks"
cat >"$tilde_home/previous-hooks/pre-commit" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

printf 'tilde:%s\n' "$*" >"$TILDE_CAPTURE"
EOF
chmod +x "$tilde_home/previous-hooks/pre-commit"

rm -f "$repo_dir/.git/hooks/pre-commit"
# shellcheck disable=SC2088
git config --global dotfiles.previousHooksPath '~/previous-hooks'
run_hook "$output_file" env HOME="$tilde_home" TILDE_CAPTURE="$previous_capture"
exit_code=$hook_exit_code
assert_success "tilde previous pre-commit chain" "$exit_code" "$output_file"
assert_file_contains "tilde:--example" "$previous_capture"

rm -f "$repo_dir/.git/hooks/pre-commit" "$repo_capture" "$previous_capture"
git config --global dotfiles.previousHooksPath "$(dirname "$HOOK")"
run_hook "$output_file"
exit_code=$hook_exit_code
assert_success "self previous pre-commit chain skip" "$exit_code" "$output_file"

cat >"$previous_hooks/pre-commit" <<'EOF'
#!/usr/bin/env bash
exit 41
EOF
chmod +x "$previous_hooks/pre-commit"
git config --global dotfiles.previousHooksPath "$previous_hooks"
run_hook "$output_file"
exit_code=$hook_exit_code
assert_failure_code "previous pre-commit hook failure" 41 "$exit_code" "$output_file"

echo "global_pre_commit_dispatcher_test: ok"
