#!/usr/bin/env zsh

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

function assert_contains() {
    local needle="$1"
    local haystack="$2"
    local message="$3"

    if [[ "$haystack" != *"$needle"* ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  expected to contain: ${needle}" >&2
        echo "  actual             : ${haystack}" >&2
        return 1
    fi
}

function assert_not_contains() {
    local needle="$1"
    local haystack="$2"
    local message="$3"

    if [[ "$haystack" == *"$needle"* ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  expected not to contain: ${needle}" >&2
        echo "  actual                : ${haystack}" >&2
        return 1
    fi
}

function assert_file_contains() {
    local needle="$1"
    local file="$2"
    local message="${3:-expected file to contain text}"

    if ! grep -F -- "$needle" "$file" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  expected to contain: ${needle}" >&2
        echo "  file               : ${file}" >&2
        return 1
    fi
}

function assert_file_not_contains() {
    local needle="$1"
    local file="$2"
    local message="${3:-expected file to not contain text}"

    if grep -F -- "$needle" "$file" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  expected not to contain: ${needle}" >&2
        echo "  file                   : ${file}" >&2
        return 1
    fi
}

function assert_file_eq() {
    local expected_file="$1"
    local actual_file="$2"
    local message="$3"

    if ! cmp -s "$expected_file" "$actual_file"; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  expected bytes: $(od -An -tx1 -v "$expected_file" | tr -d '\n' | sed 's/^ *//')" >&2
        echo "  actual bytes  : $(od -An -tx1 -v "$actual_file" | tr -d '\n' | sed 's/^ *//')" >&2
        return 1
    fi
}

function assert_file_exists() {
    local path="$1"
    local message="${2:-expected file to exist}"

    if [[ ! -e "$path" ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  missing: ${path}" >&2
        return 1
    fi
}

function assert_file_not_exists() {
    local path="$1"
    local message="${2:-expected file to not exist}"

    if [[ -e "$path" ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  unexpected: ${path}" >&2
        return 1
    fi
}

function assert_no_path() {
    local path="$1"
    local message="${2:-expected path to be absent}"

    if [[ -e "$path" || -L "$path" ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  unexpected path: ${path}" >&2
        return 1
    fi
}

function assert_symlink_exists() {
    local path="$1"
    local message="${2:-expected symlink to exist}"

    if [[ ! -L "$path" ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  missing symlink: ${path}" >&2
        return 1
    fi
}

function assert_symlink_target() {
    local link_path="$1"
    local expected_target="$2"
    local message="$3"

    assert_symlink_exists "$link_path" "$message" || return 1
    if [[ "$(readlink "$link_path")" != "$expected_target" ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  expected target: ${expected_target}" >&2
        echo "  actual target  : $(readlink "$link_path")" >&2
        return 1
    fi
}

function assert_executable() {
    local path="$1"
    local message="${2:-expected file to be executable}"

    if [[ ! -x "$path" ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  not executable: ${path}" >&2
        return 1
    fi
}

function assert_occurrences() {
    local needle="$1"
    local haystack="$2"
    local expected="$3"
    local message="$4"
    local actual

    actual="$(print -r -- "$haystack" | grep -oF -- "$needle" | wc -l | tr -d '[:space:]')"
    if [[ "$actual" != "$expected" ]]; then
        echo "ASSERTION FAILED: ${message}" >&2
        echo "  expected occurrences: ${expected}" >&2
        echo "  actual occurrences  : ${actual}" >&2
        echo "  needle              : ${needle}" >&2
        echo "  haystack            : ${haystack}" >&2
        return 1
    fi
}

function real_path() {
    local path="$1"
    (
        builtin cd -- "$path" >/dev/null 2>&1 && pwd -P
    )
}

typeset -ga DOTFILES_TEST_TMP_DIRS=()

function test_make_temp_dir() {
    local tmp_dir
    tmp_dir="$(mktemp -d)" || return 1
    DOTFILES_TEST_TMP_DIRS+=("$tmp_dir")
    print -r -- "$tmp_dir"
}

function test_cleanup_temp_dirs() {
    local tmp_dir

    for tmp_dir in "${DOTFILES_TEST_TMP_DIRS[@]}"; do
        [[ -n "$tmp_dir" ]] || continue
        rm -rf "$tmp_dir"
    done
}

function test_register_temp_cleanup() {
    trap test_cleanup_temp_dirs EXIT
}
