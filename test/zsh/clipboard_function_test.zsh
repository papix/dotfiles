#!/usr/bin/env zsh
set -euo pipefail

ROOT_DIR="${0:A:h:h:h}"
FUNCTIONS_FILE="$ROOT_DIR/config/zsh/70-functions.zsh"

source "$ROOT_DIR/test/lib/assert.zsh"

function zle() { return 0 }
function bindkey() { return 0 }

tmp_dir="$(test_make_temp_dir)"
test_register_temp_cleanup
mock_bin="$tmp_dir/bin"
out_file="$tmp_dir/copied.txt"
mkdir -p "$mock_bin"

cat >"$mock_bin/copy-to-clipboard" <<'MOCK'
#!/usr/bin/env bash
cat >"${MOCK_COPY_OUT:?}"
MOCK
chmod +x "$mock_bin/copy-to-clipboard"

PATH="$mock_bin:/usr/bin:/bin"
unset TMUX
source "$FUNCTIONS_FILE"

expected_file="$tmp_dir/expected.txt"

printf 'line\n' >"$expected_file"
printf 'line\n' | MOCK_COPY_OUT="$out_file" copy-to-clipboard

assert_file_eq "$expected_file" "$out_file" "copy-to-clipboard function should dispatch stdin to the script implementation"

echo "clipboard_function_test: ok"
