#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
TMP_HOME="$(mktemp -d)"
TMP_BIN="$TMP_HOME/.local/bin"
trap 'rm -rf "$TMP_HOME"' EXIT
mkdir -p "$TMP_BIN"

# bash_env.sh と claude_env.sh が source する共有envをテスト用 config に配置
mkdir -p "$TMP_HOME/.config"
cp "$ROOT_DIR/config/env-paths.sh" "$TMP_HOME/.config/env-paths.sh"
cp "$ROOT_DIR/config/env-common.sh" "$TMP_HOME/.config/env-common.sh"
cp "$ROOT_DIR/config/npm-token-cache.sh" "$TMP_HOME/.config/npm-token-cache.sh"

assert_contains() {
    local haystack="$1"
    local needle="$2"
    local message="$3"

    if [[ "$haystack" != *"$needle"* ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "expected to contain: $needle" >&2
        return 1
    fi
}

assert_line_equals() {
    local haystack="$1"
    local expected_line="$2"
    local message="$3"

    if ! printf '%s\n' "$haystack" | grep -Fx -- "$expected_line" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: $message" >&2
        echo "expected line: $expected_line" >&2
        echo "actual output:" >&2
        printf '%s\n' "$haystack" >&2
        return 1
    fi
}

assert_path_starts_with() {
    local path_value="$1"
    local expected_prefix="$2"
    local message="$3"

    case "$path_value" in
    "$expected_prefix" | "$expected_prefix":*) ;;
    *)
        echo "ASSERTION FAILED: $message" >&2
        echo "actual path: $path_value" >&2
        return 1
        ;;
    esac
}

run_posix_env_file() {
    local file="$1"
    local path_value="$2"
    local enable_npm_token_from_gh="${3:-}"

    env -i HOME="$TMP_HOME" PATH="$path_value" DOTFILES_ENABLE_NPM_TOKEN_FROM_GH="$enable_npm_token_from_gh" sh -c '
        . "$1"
        printf "NPM_TOKEN=%s\n" "${NPM_TOKEN:-}"
        printf "XDG_CACHE_HOME=%s\n" "${XDG_CACHE_HOME:-}"
        printf "PATH=%s\n" "$PATH"
    ' sh "$file"
}

run_husky_init() {
    local path_value="$1"
    local enable_npm_token_from_gh="${2:-}"

    env -i HOME="$TMP_HOME" PATH="$path_value" DOTFILES_ENABLE_NPM_TOKEN_FROM_GH="$enable_npm_token_from_gh" sh -c '
        . "$1"
        printf "NPM_TOKEN=%s\n" "${NPM_TOKEN:-}"
        printf "XDG_CACHE_HOME=%s\n" "${XDG_CACHE_HOME:-}"
        printf "PATH=%s\n" "$PATH"
    ' sh "$ROOT_DIR/config/husky/init.sh"
}

set_stale_mtime() {
    local target_file="$1"
    local timestamp=""

    timestamp="$(date -d '2 days ago' '+%Y%m%d%H%M.%S' 2>/dev/null || true)"
    if [[ -z "$timestamp" ]]; then
        timestamp="$(date -v-2d '+%Y%m%d%H%M.%S' 2>/dev/null || true)"
    fi

    if [[ -z "$timestamp" ]]; then
        echo "ASSERTION FAILED: failed to compute stale timestamp" >&2
        return 1
    fi

    touch -t "$timestamp" "$target_file"
}

for file in \
    "$ROOT_DIR/config/bash_env.sh" \
    "$ROOT_DIR/config/claude_env.sh"; do
    output="$(run_posix_env_file "$file" "/usr/bin:/bin")"
    assert_line_equals "$output" 'NPM_TOKEN=' "$file should not set NPM_TOKEN when gh and cache are unavailable"
    assert_contains "$output" "XDG_CACHE_HOME=$TMP_HOME/.cache" "$file should set XDG cache home"
    assert_contains "$output" "$TMP_HOME/.local/bin" "$file should add local bin"
    path_value="$(printf '%s\n' "$output" | awk -F= '/^PATH=/{print substr($0,6)}')"
    assert_path_starts_with "$path_value" "$TMP_HOME/.local/bin" "$file should prioritize local bin"

done

husky_output="$(run_husky_init "/usr/bin:/bin" "1")"
assert_line_equals "$husky_output" 'NPM_TOKEN=' 'husky init should never export gh token even when opted in'
assert_contains "$husky_output" "XDG_CACHE_HOME=$TMP_HOME/.cache" "husky init should source env-paths"
assert_contains "$husky_output" "$TMP_HOME/.local/bin" "husky init should add local bin"

cat >"$TMP_BIN/gh" <<'EOF'
#!/usr/bin/env sh
printf 'token-from-gh'
EOF
chmod +x "$TMP_BIN/gh"

cat >"$TMP_BIN/find" <<'EOF'
#!/usr/bin/env sh
exit 1
EOF
chmod +x "$TMP_BIN/find"

for file in \
    "$ROOT_DIR/config/bash_env.sh" \
    "$ROOT_DIR/config/claude_env.sh"; do
    gh_output="$(run_posix_env_file "$file" "/usr/bin:/bin")"
    assert_line_equals "$gh_output" 'NPM_TOKEN=' "$file should not auto-export gh token without opt-in"
done
if [[ -e "$TMP_HOME/.cache/dotfiles/npm-token" ]]; then
    echo "ASSERTION FAILED: gh token cache should not be written without opt-in" >&2
    exit 1
fi

for file in \
    "$ROOT_DIR/config/bash_env.sh" \
    "$ROOT_DIR/config/claude_env.sh"; do
    gh_output="$(run_posix_env_file "$file" "/usr/bin:/bin" "1")"
    assert_line_equals "$gh_output" 'NPM_TOKEN=token-from-gh' "$file should refresh NPM_TOKEN cache via gh when opted in"
done

cache_file="$TMP_HOME/.cache/dotfiles/npm-token"
if [[ "$(cat "$cache_file")" != 'token-from-gh' ]]; then
    echo "ASSERTION FAILED: expected gh token cache to be written" >&2
    exit 1
fi
cache_mode="$(stat -c %a "$cache_file" 2>/dev/null || stat -f %Lp "$cache_file")"
if [[ "$cache_mode" != "600" ]]; then
    echo "ASSERTION FAILED: expected gh token cache mode 600, got $cache_mode" >&2
    exit 1
fi

printf 'token-from-cache' >"$cache_file"
chmod 0644 "$cache_file"
cache_output_without_opt_in="$(run_posix_env_file "$ROOT_DIR/config/bash_env.sh" "/usr/bin:/bin")"
assert_line_equals "$cache_output_without_opt_in" 'NPM_TOKEN=' 'bash_env should not load cached NPM_TOKEN without opt-in'

cache_output="$(run_posix_env_file "$ROOT_DIR/config/bash_env.sh" "/usr/bin:/bin" "1")"
assert_line_equals "$cache_output" 'NPM_TOKEN=token-from-cache' 'bash_env should fall back to cached NPM_TOKEN when opted in'
cache_mode="$(stat -c %a "$cache_file" 2>/dev/null || stat -f %Lp "$cache_file")"
if [[ "$cache_mode" != "600" ]]; then
    echo "ASSERTION FAILED: expected loaded cache mode to be corrected to 600, got $cache_mode" >&2
    exit 1
fi

rm -f "$cache_file"
printf 'token-from-symlink-target' >"$TMP_HOME/symlink-token"
ln -s "$TMP_HOME/symlink-token" "$cache_file"
symlink_output="$(run_posix_env_file "$ROOT_DIR/config/bash_env.sh" "/usr/bin:/bin" "1")"
assert_line_equals "$symlink_output" 'NPM_TOKEN=' 'bash_env should not load symlinked NPM_TOKEN cache'
rm -f "$cache_file" "$TMP_HOME/symlink-token"

printf 'stale-token' >"$cache_file"
set_stale_mtime "$cache_file"
for file in \
    "$ROOT_DIR/config/bash_env.sh" \
    "$ROOT_DIR/config/claude_env.sh"; do
    stale_output="$(run_posix_env_file "$file" "/usr/bin:/bin" "1")"
    assert_line_equals "$stale_output" 'NPM_TOKEN=token-from-gh' "$file should refresh stale cache via gh when opted in even when find is unavailable"
done
cache_mode="$(stat -c %a "$cache_file" 2>/dev/null || stat -f %Lp "$cache_file")"
if [[ "$cache_mode" != "600" ]]; then
    echo "ASSERTION FAILED: expected refreshed gh token cache mode 600, got $cache_mode" >&2
    exit 1
fi

rm -f "$cache_file"
zsh_output="$(env -i HOME="$TMP_HOME" PATH="/usr/bin:/bin" zsh -df -c '
    source "$1/config/zshenv"
    typeset -gA COMMAND_CACHE
    source "$1/config/zsh/10-env.zsh"
    printf "NPM_TOKEN=%s\n" "${NPM_TOKEN:-}"
' zsh "$ROOT_DIR")"
assert_line_equals "$zsh_output" 'NPM_TOKEN=' 'zsh startup should not set NPM_TOKEN when gh and cache are unavailable'

printf 'token-from-cache' >"$cache_file"
zsh_cached_output="$(env -i HOME="$TMP_HOME" PATH="/usr/bin:/bin" zsh -df -c '
    source "$1/config/zshenv"
    typeset -gA COMMAND_CACHE
    source "$1/config/zsh/10-env.zsh"
    printf "NPM_TOKEN=%s\n" "${NPM_TOKEN:-}"
' zsh "$ROOT_DIR")"
assert_line_equals "$zsh_cached_output" 'NPM_TOKEN=' 'zsh should not load cached NPM_TOKEN without opt-in'

zsh_cached_opt_in_output="$(env -i HOME="$TMP_HOME" PATH="/usr/bin:/bin" DOTFILES_ENABLE_NPM_TOKEN_FROM_GH=1 zsh -df -c '
    source "$1/config/zshenv"
    typeset -gA COMMAND_CACHE
    source "$1/config/zsh/10-env.zsh"
    printf "NPM_TOKEN=%s\n" "${NPM_TOKEN:-}"
' zsh "$ROOT_DIR")"
assert_line_equals "$zsh_cached_opt_in_output" 'NPM_TOKEN=token-from-cache' 'zsh should load cached NPM_TOKEN during startup when opted in'

printf 'stale-token' >"$cache_file"
chmod 0644 "$cache_file"
set_stale_mtime "$cache_file"
zsh_stale_output="$(env -i HOME="$TMP_HOME" PATH="/usr/bin:/bin" DOTFILES_ENABLE_NPM_TOKEN_FROM_GH=1 zsh -df -c '
    source "$1/config/zshenv"
    typeset -gA COMMAND_CACHE
    COMMAND_CACHE[gh]=1
    source "$1/config/zsh/10-env.zsh"
    printf "NPM_TOKEN=%s\n" "${NPM_TOKEN:-}"
' zsh "$ROOT_DIR")"
assert_line_equals "$zsh_stale_output" 'NPM_TOKEN=token-from-gh' 'zsh should refresh stale cached NPM_TOKEN via gh when opted in without relying on find'
cache_mode="$(stat -c %a "$cache_file" 2>/dev/null || stat -f %Lp "$cache_file")"
if [[ "$cache_mode" != "600" ]]; then
    echo "ASSERTION FAILED: expected zsh refreshed gh token cache mode 600, got $cache_mode" >&2
    exit 1
fi

echo "npm_token_env_test: ok"
