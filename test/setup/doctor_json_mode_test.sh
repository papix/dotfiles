#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SETUP_SH="$ROOT_DIR/setup.sh"
TMP_HOME="$(mktemp -d)"
TMP_CONFIG_HOME="$TMP_HOME/.config"
TMP_CACHE_HOME="$TMP_HOME/.cache"
TMP_BIN=""

trap 'rm -rf "$TMP_HOME" "$TMP_BIN" /tmp/setup-json-only.out /tmp/setup-json-only.err' EXIT

assert_text_contains() {
    local needle="$1"
    local text="$2"
    if ! printf '%s\n' "$text" | grep -F -- "$needle" >/dev/null 2>&1; then
        echo "ASSERTION FAILED: expected output to contain '$needle'" >&2
        echo "actual output: $text" >&2
        return 1
    fi
}

json_output="$(bash "$SETUP_SH" --doctor --json)"
assert_text_contains '"mode":"doctor"' "$json_output"
assert_text_contains '"profile":"' "$json_output"
assert_text_contains '"package_files":[' "$json_output"
assert_text_contains '"commands":[' "$json_output"
assert_text_contains '"name":"shfmt"' "$json_output"
assert_text_contains '"local_secret_files":[' "$json_output"
python3 -c 'import json, sys; json.loads(sys.stdin.read())' <<<"$json_output"

json_output="$(HOME="$TMP_HOME" XDG_CONFIG_HOME="$TMP_CONFIG_HOME" XDG_CACHE_HOME="$TMP_CACHE_HOME" bash "$SETUP_SH" --doctor --json)"
python3 -c 'import json, sys; json.loads(sys.stdin.read())' <<<"$json_output"
assert_text_contains "\"path\":\"$TMP_HOME/.zshenv.local\",\"exists\":false,\"mode\":null,\"secure\":null" "$json_output"
assert_text_contains "\"path\":\"$TMP_HOME/.zshrc.local\",\"exists\":false,\"mode\":null,\"secure\":null" "$json_output"
assert_text_contains "\"path\":\"$TMP_CONFIG_HOME/wt/include\",\"exists\":false,\"mode\":null,\"secure\":null" "$json_output"
assert_text_contains "\"path\":\"$TMP_HOME/.cache/dotfiles/npm-token\",\"exists\":false,\"mode\":null,\"secure\":null" "$json_output"

mkdir -p "$TMP_CONFIG_HOME/wt"
printf 'export EXAMPLE=1\n' >"$TMP_HOME/.zshenv.local"
printf 'config/*.local\n' >"$TMP_CONFIG_HOME/wt/include"
chmod 0644 "$TMP_HOME/.zshenv.local"
chmod 0600 "$TMP_CONFIG_HOME/wt/include"

json_output="$(HOME="$TMP_HOME" XDG_CONFIG_HOME="$TMP_CONFIG_HOME" XDG_CACHE_HOME="$TMP_CACHE_HOME" bash "$SETUP_SH" --doctor --json)"
python3 -c 'import json, sys; json.loads(sys.stdin.read())' <<<"$json_output"
assert_text_contains "\"path\":\"$TMP_HOME/.zshenv.local\",\"exists\":true,\"mode\":\"644\",\"secure\":false" "$json_output"
assert_text_contains "\"path\":\"$TMP_CONFIG_HOME/wt/include\",\"exists\":true,\"mode\":\"600\",\"secure\":true" "$json_output"

TMP_BIN="$(mktemp -d)"
for cmd in bash dirname sed tr uname wc; do
    cmd_path="$(command -v "$cmd")"
    ln -s "$cmd_path" "$TMP_BIN/$cmd"
done
json_output_without_jq="$(env -i HOME="$HOME" PATH="$TMP_BIN" "$TMP_BIN/bash" "$SETUP_SH" --doctor --json)"
python3 -c 'import json, sys; json.loads(sys.stdin.read())' <<<"$json_output_without_jq"
assert_text_contains '"name":"jq","status":"missing","path":null' "$json_output_without_jq"

set +e
bash "$SETUP_SH" --json >/tmp/setup-json-only.out 2>/tmp/setup-json-only.err
json_only_exit_code=$?
set -e
if [[ "$json_only_exit_code" -eq 0 ]]; then
    echo "ASSERTION FAILED: --json without --doctor should exit non-zero" >&2
    exit 1
fi

json_only_err="$(cat /tmp/setup-json-only.err)"
assert_text_contains '--json can only be used with --doctor' "$json_only_err"

echo "doctor_json_mode_test: ok"
