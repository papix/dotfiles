#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT_DIR/bin/gitleaks-local"

assert_contains() {
    local needle="$1"
    local file="$2"
    local message="$3"

    if ! grep -F -- "$needle" "$file" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: $message" >&2
        echo "Expected to find: $needle" >&2
        return 1
    fi
}

assert_not_contains() {
    local needle="$1"
    local file="$2"
    local message="$3"

    if grep -F -- "$needle" "$file" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: $message" >&2
        echo "Unexpected content: $needle" >&2
        return 1
    fi
}

setup_mock_gitleaks() {
    local mock_bin="$1"

    mkdir -p "$mock_bin"
    cat >"$mock_bin/gitleaks" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail

printf '%s\n' "$*" >"$GITLEAKS_ARGS_FILE"

while [[ $# -gt 0 ]]; do
    case "$1" in
    --config | -c)
        shift
        cp "$1" "$GITLEAKS_CAPTURED_CONFIG"
        ;;
    esac
    shift || break
done
MOCK
    chmod +x "$mock_bin/gitleaks"
}

setup_git_repo() {
    local repo_dir="$1"

    mkdir -p "$repo_dir"
    git -C "$repo_dir" init -q
}

run_with_mock() {
    local xdg_config_home="$1"
    local args_file="$2"
    local captured_config="$3"
    local mock_bin="$4"
    local scope_roots="$5"

    GITLEAKS_ARGS_FILE="$args_file" \
        GITLEAKS_CAPTURED_CONFIG="$captured_config" \
        GITLEAKS_LOCAL_SCOPE_ROOTS="$scope_roots" \
        HOME="$(dirname "$xdg_config_home")" \
        XDG_CONFIG_HOME="$xdg_config_home" \
        PATH="$mock_bin:$PATH" \
        "$SCRIPT" detect --verbose
}

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

mock_bin="$tmp_dir/bin"
setup_mock_gitleaks "$mock_bin"

repo_without_local="$tmp_dir/repo-without-local"
setup_git_repo "$repo_without_local"
args_without_local="$tmp_dir/args-without-local.txt"
captured_without_local="$tmp_dir/config-without-local.toml"
(
    cd "$repo_without_local"
    run_with_mock "$tmp_dir/xdg-without-local" "$args_without_local" "$captured_without_local" "$mock_bin" "$repo_without_local"
)

assert_not_contains "--config" "$args_without_local" "gitleaks should run without generated config when local rules are absent"
if [[ -e "$captured_without_local" ]]; then
    echo "ASSERTION FAILED: generated config should not exist without local rules" >&2
    exit 1
fi

repo_with_local="$tmp_dir/repo-with-local"
setup_git_repo "$repo_with_local"
xdg_with_local="$tmp_dir/xdg-with-local"
mkdir -p "$xdg_with_local/gitleaks"
cat >"$xdg_with_local/gitleaks/gitleaks.local.toml" <<'LOCAL'
[[rules]]
id = "local-test-rule"
description = "Local test rule"
regex = '''local-test-secret'''
tags = ["local"]
LOCAL

args_with_local="$tmp_dir/args-with-local.txt"
captured_with_local="$tmp_dir/config-with-local.toml"
(
    cd "$repo_with_local"
    run_with_mock "$xdg_with_local" "$args_with_local" "$captured_with_local" "$mock_bin" "$repo_with_local"
)

assert_contains "--config" "$args_with_local" "gitleaks should receive generated config when local rules exist"
assert_contains "[extend]" "$captured_with_local" "generated config should include extend block"
assert_contains "useDefault = true" "$captured_with_local" "generated config should extend default rules when repo config is absent"
assert_contains 'id = "local-test-rule"' "$captured_with_local" "generated config should append local rule fragment"

repo_outside_scope="$tmp_dir/repo-outside-scope"
setup_git_repo "$repo_outside_scope"
args_outside_scope="$tmp_dir/args-outside-scope.txt"
captured_outside_scope="$tmp_dir/config-outside-scope.toml"
(
    cd "$repo_outside_scope"
    run_with_mock "$xdg_with_local" "$args_outside_scope" "$captured_outside_scope" "$mock_bin" "$tmp_dir/other-scope"
)

assert_not_contains "--config" "$args_outside_scope" "gitleaks should not receive generated config outside local scope"
if [[ -e "$captured_outside_scope" ]]; then
    echo "ASSERTION FAILED: generated config should not exist outside local scope" >&2
    exit 1
fi

repo_with_repo_config="$tmp_dir/repo-with-repo-config"
setup_git_repo "$repo_with_repo_config"
cat >"$repo_with_repo_config/.gitleaks.toml" <<'REPO'
title = "repo config"
REPO

args_with_repo_config="$tmp_dir/args-with-repo-config.txt"
captured_with_repo_config="$tmp_dir/config-with-repo-config.toml"
(
    cd "$repo_with_repo_config"
    run_with_mock "$xdg_with_local" "$args_with_repo_config" "$captured_with_repo_config" "$mock_bin" "$repo_with_repo_config"
)

assert_contains "path = \"$repo_with_repo_config/.gitleaks.toml\"" "$captured_with_repo_config" "generated config should extend repository config when present"
assert_not_contains "useDefault = true" "$captured_with_repo_config" "generated config should not extend defaults directly when repository config exists"

repo_with_invalid_local="$tmp_dir/repo-with-invalid-local"
setup_git_repo "$repo_with_invalid_local"
xdg_with_invalid_local="$tmp_dir/xdg-with-invalid-local"
mkdir -p "$xdg_with_invalid_local/gitleaks"
cat >"$xdg_with_invalid_local/gitleaks/gitleaks.local.toml" <<'INVALID'
[extend]
useDefault = true
INVALID

args_invalid="$tmp_dir/args-invalid.txt"
captured_invalid="$tmp_dir/config-invalid.toml"
set +e
(
    cd "$repo_with_invalid_local"
    run_with_mock "$xdg_with_invalid_local" "$args_invalid" "$captured_invalid" "$mock_bin" "$repo_with_invalid_local"
) >/dev/null 2>&1
exit_code=$?
set -e

if [[ "$exit_code" -eq 0 ]]; then
    echo "ASSERTION FAILED: local fragment with [extend] should fail" >&2
    exit 1
fi

if [[ -e "$args_invalid" ]]; then
    echo "ASSERTION FAILED: gitleaks should not run when local fragment contains [extend]" >&2
    exit 1
fi

echo "gitleaks_local_test: ok"
