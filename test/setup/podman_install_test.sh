#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
PLATFORM_LIB="$ROOT_DIR/setup/lib/platform.sh"
SHARED_BREWFILE="$ROOT_DIR/Brewfile"
DARWIN_BREWFILE="$ROOT_DIR/Brewfile.darwin"
LINUX_BREWFILE="$ROOT_DIR/Brewfile.linux"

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
    if ! printf '%s\n' "$text" | grep -F -- "$needle" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: expected output to contain '$needle'" >&2
        echo "actual output: $text" >&2
        return 1
    fi
}

assert_contains 'brew "podman"' "$DARWIN_BREWFILE"
assert_not_contains 'brew "podman"' "$SHARED_BREWFILE"
assert_not_contains 'brew "podman"' "$LINUX_BREWFILE"
assert_contains 'function install_podman_linux() {' "$PLATFORM_LIB"
assert_contains 'run_with_sudo apt-get install -y podman' "$PLATFORM_LIB"
assert_contains 'install_podman_linux' "$PLATFORM_LIB"

# shellcheck source=/dev/null
source "$PLATFORM_LIB"

log_action() {
    printf 'ACTION:%s\n' "$*"
}

log_info() {
    printf 'INFO:%s\n' "$*"
}

log_warn() {
    printf 'WARN:%s\n' "$*"
}

log_skip() {
    printf 'SKIP:%s\n' "$*"
}

run_with_sudo() {
    printf 'SUDO:%s\n' "$*"
}

tmp_bin="$(mktemp -d)"
trap 'PATH="/usr/bin:/bin"; rm -rf "$tmp_bin"' EXIT
touch "$tmp_bin/apt-get"
chmod +x "$tmp_bin/apt-get"

apt_output="$(SETUP_PROFILE=full PATH="$tmp_bin" install_podman_linux)"
assert_text_contains 'ACTION:Podman: Installing via apt-get...' "$apt_output"
assert_text_contains 'SUDO:apt-get install -y podman' "$apt_output"

minimal_output="$(SETUP_PROFILE=minimal PATH="$tmp_bin" install_podman_linux)"
assert_text_contains 'SKIP:Podman: Installation skipped for profile minimal.' "$minimal_output"

echo "podman_install_test: ok"
