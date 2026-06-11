#!/usr/bin/env zsh
set -euo pipefail

ROOT_DIR="${0:A:h:h:h}"
source "$ROOT_DIR/test/lib/assert.zsh"

tmp_dir="$(test_make_temp_dir)"
home_dir="$tmp_dir/home"
mkdir -p "$home_dir/.ghq/github.com/papix/dotfiles"
test_register_temp_cleanup

export HOME="$home_dir"

# source時の副作用を避ける
unset TMUX
unset SSH_CONNECTION
unset TERM_PROGRAM
unset VSCODE_INJECTION
unset DISABLE_AUTO_TMUX
export PS1=""
typeset -gA COMMAND_CACHE

function tmux() { return 1 }
function ghq() {
    if [[ "${1:-}" == "root" ]]; then
        print -r -- "$HOME/.ghq"
        return 0
    fi
    return 1
}

set +e
source_err_file="$tmp_dir/source.stderr.log"
{ source "$ROOT_DIR/config/zsh/82-tmux.zsh"; } 2>"$source_err_file"
source_exit_code=$?
set -e
source_output="$(cat "$source_err_file")"
assert_eq "0" "$source_exit_code" "sourcing 82-tmux.zsh should not fail under nounset"
assert_not_contains "parameter not set" "$source_output" "sourcing 82-tmux.zsh should not emit nounset warnings"

COMMAND_CACHE[tmux]=1
OSTYPE="linux-gnu"
assert_eq "0" "$({ should_auto_start_tmux && echo 0 || echo 1; })" "tmux auto-start should be enabled on Linux when other guards pass"

OSTYPE="darwin24.0.0"
assert_eq "1" "$({ should_auto_start_tmux && echo 0 || echo 1; })" "tmux auto-start should be disabled on macOS"
unset 'COMMAND_CACHE[tmux]'

function tmux() {
    print -r -- "underlying tmux"
    return 0
}

unfunction tmux
export PS1=""

cd "$HOME/.ghq/github.com/papix/dotfiles"
assert_eq "papix/dotfiles" "$(current-workspace)" "current-workspace should map github.com paths to owner/repo"

work_help="$(work help)"
assert_contains "AI workspace in tmux" "$work_help" "work from 82-tmux.zsh should expose tmux-only workspace support"

script_work_help="$("$ROOT_DIR/bin/work" help)"
assert_contains "AI workspace in tmux" "$script_work_help" "bin/work should use the shared work implementation"

set +e
tmux_only_output="$(work-open-window "$HOME/.ghq/github.com/papix/dotfiles" 2>&1)"
tmux_only_exit_code=$?
set -e
assert_eq "1" "$tmux_only_exit_code" "work should fail outside tmux"
assert_contains "inside tmux" "$tmux_only_output" "work should report the tmux-only requirement"

assert_eq "default" "$(sanitize_tmux_session_name '---...---')" "sanitize_tmux_session_name should fallback to default"

echo "tmux_functions_refactor_test: ok"
