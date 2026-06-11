#!/usr/bin/env bash

assert_eq() {
    local expected="$1"
    local actual="$2"
    local message="$3"

    if [[ "$expected" != "$actual" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected: $expected" >&2
        echo "  actual  : $actual" >&2
        return 1
    fi
}

assert_contains() {
    local needle="$1"
    local haystack="$2"
    local message="$3"

    if [[ "$haystack" != *"$needle"* ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected to contain: $needle" >&2
        echo "  actual             : $haystack" >&2
        return 1
    fi
}

assert_not_contains() {
    local needle="$1"
    local haystack="$2"
    local message="$3"

    if [[ "$haystack" == *"$needle"* ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected not to contain: $needle" >&2
        echo "  actual                : $haystack" >&2
        return 1
    fi
}

assert_file_contains() {
    local needle="$1"
    local file="$2"
    local message="${3:-expected file to contain text}"

    if ! grep -F -- "$needle" "$file" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected to contain: $needle" >&2
        echo "  file               : $file" >&2
        return 1
    fi
}

assert_file_not_contains() {
    local needle="$1"
    local file="$2"
    local message="${3:-expected file to not contain text}"

    if grep -F -- "$needle" "$file" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected not to contain: $needle" >&2
        echo "  file                   : $file" >&2
        return 1
    fi
}

assert_file_eq() {
    local expected_file="$1"
    local actual_file="$2"
    local message="$3"

    if ! cmp -s "$expected_file" "$actual_file"; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected bytes: $(od -An -tx1 -v "$expected_file" | tr -d '\n' | sed 's/^ *//')" >&2
        echo "  actual bytes  : $(od -An -tx1 -v "$actual_file" | tr -d '\n' | sed 's/^ *//')" >&2
        return 1
    fi
}

assert_file_exists() {
    local path="$1"
    local message="${2:-expected file to exist}"

    if [[ ! -e "$path" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  missing: $path" >&2
        return 1
    fi
}

assert_file_not_exists() {
    local path="$1"
    local message="${2:-expected file to not exist}"

    if [[ -e "$path" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  unexpected: $path" >&2
        return 1
    fi
}

assert_no_path() {
    local path="$1"
    local message="${2:-expected path to be absent}"

    if [[ -e "$path" || -L "$path" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  unexpected path: $path" >&2
        return 1
    fi
}

assert_symlink_exists() {
    local path="$1"
    local message="${2:-expected symlink to exist}"

    if [[ ! -L "$path" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  missing symlink: $path" >&2
        return 1
    fi
}

assert_symlink_target() {
    local link_path="$1"
    local expected_target="$2"
    local message="$3"

    assert_symlink_exists "$link_path" "$message" || return 1
    if [[ "$(readlink "$link_path")" != "$expected_target" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected target: $expected_target" >&2
        echo "  actual target  : $(readlink "$link_path")" >&2
        return 1
    fi
}

assert_executable() {
    local path="$1"
    local message="${2:-expected file to be executable}"

    if [[ ! -x "$path" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  not executable: $path" >&2
        return 1
    fi
}

assert_line_contains() {
    local line_pattern="$1"
    local needle="$2"
    local file="$3"
    local message="${4:-expected line to contain text}"

    local line
    line="$(grep -F -- "$line_pattern" "$file" | head -n 1 || true)"
    if [[ -z "$line" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected line pattern: $line_pattern" >&2
        echo "  file                 : $file" >&2
        return 1
    fi
    if [[ "$line" != *"$needle"* ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected to contain: $needle" >&2
        echo "  actual line        : $line" >&2
        return 1
    fi
}

assert_line_not_contains() {
    local line_pattern="$1"
    local needle="$2"
    local file="$3"
    local message="${4:-expected line to not contain text}"

    local line
    line="$(grep -F -- "$line_pattern" "$file" | head -n 1 || true)"
    if [[ -z "$line" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected line pattern: $line_pattern" >&2
        echo "  file                 : $file" >&2
        return 1
    fi
    if [[ "$line" == *"$needle"* ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected not to contain: $needle" >&2
        echo "  actual line            : $line" >&2
        return 1
    fi
}

assert_line_ordered_contains() {
    local line_pattern="$1"
    local file="$2"
    shift 2

    local line
    line="$(grep -F -- "$line_pattern" "$file" | head -n 1 || true)"
    if [[ -z "$line" ]]; then
        echo "ASSERTION FAILED: expected line pattern '$line_pattern' in $file" >&2
        return 1
    fi

    local remain="$line"
    local token
    for token in "$@"; do
        if [[ "$remain" != *"$token"* ]]; then
            echo "ASSERTION FAILED: expected token '$token' in order in line '$line_pattern' of $file" >&2
            echo "  actual line: $line" >&2
            return 1
        fi
        remain="${remain#*"$token"}"
    done
}

assert_file_line_order() {
    local first_pattern="$1"
    local second_pattern="$2"
    local file="$3"
    local message="${4:-expected file line order}"

    local first_line second_line
    first_line="$(grep -nF -- "$first_pattern" "$file" | head -n 1 | cut -d: -f1 || true)"
    second_line="$(grep -nF -- "$second_pattern" "$file" | head -n 1 | cut -d: -f1 || true)"

    if [[ -z "$first_line" || -z "$second_line" ]]; then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected both '$first_pattern' and '$second_pattern' in $file" >&2
        return 1
    fi
    if ((first_line >= second_line)); then
        echo "ASSERTION FAILED: $message" >&2
        echo "  actual lines: $first_pattern=$first_line, $second_pattern=$second_line" >&2
        return 1
    fi
}

assert_occurrence_count_at_least() {
    local needle="$1"
    local min_count="$2"
    local file="$3"
    local message="${4:-expected occurrence count}"

    local count
    count="$(grep -oF -- "$needle" "$file" | wc -l | tr -d '[:space:]')"
    if ((count < min_count)); then
        echo "ASSERTION FAILED: $message" >&2
        echo "  expected at least: $min_count" >&2
        echo "  actual count     : $count" >&2
        echo "  needle           : $needle" >&2
        echo "  file             : $file" >&2
        return 1
    fi
}

real_path() {
    local path="$1"
    (
        cd -- "$path" >/dev/null 2>&1 && pwd -P
    )
}

declare -a DOTFILES_TEST_TMP_DIRS=()

test_make_temp_dir() {
    local tmp_dir
    tmp_dir="$(mktemp -d)" || return 1
    DOTFILES_TEST_TMP_DIRS+=("$tmp_dir")
    printf '%s\n' "$tmp_dir"
}

test_cleanup_temp_dirs() {
    local tmp_dir

    for tmp_dir in "${DOTFILES_TEST_TMP_DIRS[@]}"; do
        [[ -n "$tmp_dir" ]] || continue
        rm -rf "$tmp_dir"
    done
}

test_register_temp_cleanup() {
    trap test_cleanup_temp_dirs EXIT
}
