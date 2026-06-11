#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"

# shellcheck disable=SC1091
source "$ROOT_DIR/test/lib/assert.sh"

tmp_dir="$(test_make_temp_dir)"
test_register_temp_cleanup
sample_file="$tmp_dir/sample.txt"
sample_link="$tmp_dir/sample-link"

printf 'hello helper\nsecond line\n' >"$sample_file"
ln -s "$sample_file" "$sample_link"

assert_eq $'hello helper\nsecond line' "$(cat "$sample_file")" "assert_eq should accept equal values"
assert_contains "helper" "$(cat "$sample_file")" "assert_contains should find a substring"
assert_not_contains "missing" "$(cat "$sample_file")" "assert_not_contains should reject absent text"
assert_file_contains "helper" "$sample_file" "assert_file_contains should read files"
assert_file_not_contains "missing" "$sample_file" "assert_file_not_contains should read files"
assert_file_eq "$sample_file" "$sample_file" "assert_file_eq should accept identical files"
assert_file_exists "$sample_file" "assert_file_exists should accept existing files"
assert_file_not_exists "$tmp_dir/missing" "assert_file_not_exists should accept missing files"
assert_no_path "$tmp_dir/missing" "assert_no_path should accept missing paths"
assert_symlink_exists "$sample_link" "assert_symlink_exists should accept symlinks"
assert_symlink_target "$sample_link" "$sample_file" "assert_symlink_target should compare readlink output"
assert_executable "$ROOT_DIR/bin/wt" "assert_executable should accept executable scripts"
assert_eq "$tmp_dir" "$(real_path "$tmp_dir")" "real_path should resolve an absolute temp dir"
assert_line_contains "hello" "helper" "$sample_file" "assert_line_contains should inspect matching lines"
assert_line_not_contains "hello" "missing" "$sample_file" "assert_line_not_contains should inspect matching lines"
assert_line_ordered_contains "hello" "$sample_file" "hello" "helper"
assert_file_line_order "hello helper" "second line" "$sample_file" "assert_file_line_order should compare matching line numbers"
assert_occurrence_count_at_least "helper" 1 "$sample_file" "assert_occurrence_count_at_least should count literal occurrences"

echo "assert_test: ok"
