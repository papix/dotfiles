#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
HOOK="$ROOT_DIR/config/git/template/hooks/pre-push"
GIT_CONFIG_LIB="$ROOT_DIR/setup/lib/git-config.sh"

assert_file_exists() {
    local path="$1"
    if [[ ! -f "$path" ]]; then
        echo "ASSERTION FAILED: expected file $path" >&2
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

# 期待: pre-push フックが存在し、gitleaks を実行する
assert_file_exists "$HOOK"
assert_contains 'SKIP:-' "$HOOK"
assert_contains 'gitleaks' "$HOOK"
assert_contains 'gitleaks-local' "$HOOK"
assert_contains '--log-opts' "$HOOK"
assert_contains 'while read -r local_ref local_sha remote_ref remote_sha' "$HOOK"
assert_contains '--hook-type=pre-push' "$HOOK"
assert_contains '--skip-on-missing-config' "$HOOK"
assert_contains 'mise exec prek -- prek' "$HOOK"
assert_contains 'skip_enabled gitleaks' "$HOOK"
assert_contains 'strip_prek_skip_gitleaks' "$HOOK"
assert_not_contains '--no-verify' "$HOOK"

# 期待: setup_git_config で pre-push も template 配置される
assert_contains 'set_config_file_target "/config/git/template/hooks/pre-push" "${config_home}/git/template/hooks/pre-push"' "$GIT_CONFIG_LIB"
assert_contains 'chmod +x "${config_home}/git/template/hooks/pre-push"' "$GIT_CONFIG_LIB"

tmp_dir="${TMPDIR:-/tmp}/pre-push-hook-policy-test.$$"
rm -rf "$tmp_dir"
mkdir -p "$tmp_dir/bin" "$tmp_dir/home" "$tmp_dir/xdg" "$tmp_dir/repo"
trap 'rm -rf "$tmp_dir"' EXIT

log_file="$tmp_dir/hook.log"
refs_file="$tmp_dir/refs"
repo_dir="$tmp_dir/repo"

cat >"$refs_file" <<'EOF'
refs/heads/feature 1111111111111111111111111111111111111111 refs/heads/feature 2222222222222222222222222222222222222222
EOF

cat >"$tmp_dir/bin/gitleaks-local" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

printf 'gitleaks:%s\n' "$*" >>"$PRE_PUSH_LOG"
EOF
chmod +x "$tmp_dir/bin/gitleaks-local"

cat >"$tmp_dir/bin/prek" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == "--version" ]]; then
    echo "prek 0.0.0"
    exit 0
fi

printf 'prek:%s\n' "$*" >>"$PRE_PUSH_LOG"
printf 'prek-skip:%s\n' "${SKIP-<unset>}" >>"$PRE_PUSH_LOG"
while IFS= read -r line; do
    printf 'prek-stdin:%s\n' "$line" >>"$PRE_PUSH_LOG"
done
EOF
chmod +x "$tmp_dir/bin/prek"

git -C "$repo_dir" init -q
touch "$repo_dir/.pre-commit-config.yaml"

run_pre_push_hook_case() {
    local skip_value="$1"

    : >"$log_file"
    if [[ -n "$skip_value" ]]; then
        (
            cd "$repo_dir"
            PRE_PUSH_LOG="$log_file" HOME="$tmp_dir/home" XDG_CONFIG_HOME="$tmp_dir/xdg" PATH="$tmp_dir/bin:$PATH" SKIP="$skip_value" "$HOOK" origin git@example.com:papix/example.git <"$refs_file"
        )
    else
        (
            cd "$repo_dir"
            PRE_PUSH_LOG="$log_file" HOME="$tmp_dir/home" XDG_CONFIG_HOME="$tmp_dir/xdg" PATH="$tmp_dir/bin:$PATH" "$HOOK" origin git@example.com:papix/example.git <"$refs_file"
        )
    fi
}

run_pre_push_hook_case ""
assert_contains 'gitleaks:detect --log-opts=2222222222222222222222222222222222222222..1111111111111111111111111111111111111111 --verbose --redact' "$log_file"
assert_contains 'prek:hook-impl' "$log_file"
assert_contains '--hook-type=pre-push' "$log_file"
assert_contains 'origin git@example.com:papix/example.git' "$log_file"
assert_contains 'prek-stdin:refs/heads/feature 1111111111111111111111111111111111111111 refs/heads/feature 2222222222222222222222222222222222222222' "$log_file"

run_pre_push_hook_case "gitleaks"
assert_not_contains 'gitleaks:detect' "$log_file"
assert_contains 'prek:hook-impl' "$log_file"
assert_contains 'prek-skip:<unset>' "$log_file"
assert_contains 'prek-stdin:refs/heads/feature 1111111111111111111111111111111111111111 refs/heads/feature 2222222222222222222222222222222222222222' "$log_file"

run_pre_push_hook_case "gitleaks-working-tree,gitleaks-history"
assert_contains 'gitleaks:detect --log-opts=2222222222222222222222222222222222222222..1111111111111111111111111111111111111111 --verbose --redact' "$log_file"
assert_contains 'prek:hook-impl' "$log_file"
assert_contains 'prek-skip:gitleaks-working-tree,gitleaks-history' "$log_file"

run_pre_push_hook_case "gitleaks,test-run"
assert_not_contains 'gitleaks:detect' "$log_file"
assert_contains 'prek:hook-impl' "$log_file"
assert_contains 'prek-skip:test-run' "$log_file"

echo "pre_push_hook_policy_test: ok"
