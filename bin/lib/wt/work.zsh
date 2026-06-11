function __dotfiles_ai_command_line() {
    local command_name="$1"
    local args_value="${2:-}"
    local runner=""
    local -a command_parts quoted_parts

    if [[ -x "${__DOTFILES_WT_BIN_DIR}/dotfiles-ai-run" ]]; then
        runner="${__DOTFILES_WT_BIN_DIR}/dotfiles-ai-run"
    else
        runner="$(command -v dotfiles-ai-run 2>/dev/null || true)"
    fi
    [[ -n "$runner" ]] || runner="dotfiles-ai-run"

    command_parts=("$runner" "$command_name")
    if [[ -n "$args_value" ]]; then
        command_parts+=("$args_value")
    fi

    quoted_parts=("${(@q)command_parts}")
    print -r -- "${(j: :)quoted_parts}"
}

function work-open-window() {
    local target_dir="$1"
    if [[ -z "$target_dir" || ! -d "$target_dir" ]]; then
        echo "Error: target directory not found" >&2
        return 1
    fi

    if [[ -z "${TMUX:-}" ]]; then
        echo "Error: work must be run inside tmux" >&2
        return 1
    fi

    local left_pane
    left_pane="$(tmux new-window -c "$target_dir" -P -F '#{pane_id}')"

    local right_top_pane
    right_top_pane="$(tmux split-window -t "$left_pane" -hc "$target_dir" -P -F '#{pane_id}')"

    tmux split-window -t "$right_top_pane" -vc "$target_dir" >/dev/null
    tmux resize-pane -t "$left_pane" -x '60%'

    local claude_command
    local codex_command
    claude_command="$(__dotfiles_ai_command_line claude "${DOTFILES_CLAUDE_ARGS:-}")"
    codex_command="$(__dotfiles_ai_command_line codex "${DOTFILES_CODEX_ARGS:-}")"

    # send-keys で起動すると AI CLI 終了後に shell へ戻れる
    tmux send-keys -t "$left_pane" "$claude_command" Enter
    tmux send-keys -t "$right_top_pane" "$codex_command" Enter

    tmux select-pane -t "$left_pane"
}

function work-select-repo() {
    for cmd in ghq peco roots; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            echo "Error: $cmd command not found" >&2
            return 1
        fi
    done

    local raw_candidates candidates selected_repo
    raw_candidates="$(ghq list --full-path | roots)" || return 1
    candidates="$(grep -v "/.next" <<< "$raw_candidates" || true)"
    selected_repo="$(peco --prompt 'AI WORKSPACE >' <<< "$candidates")" || return 1
    print -r -- "${selected_repo%%$'\n'*}"
}

function work-help() {
    echo "Usage:"
    echo "  work                Open a repo picker and launch the AI workspace in tmux"
    echo "  wt <subcommand>     Manage git worktrees explicitly"
}

function work() {
    case "${1:-}" in
        "")
            local selected_repo=""
            selected_repo="$(work-select-repo)" || return 1
            if [[ -z "$selected_repo" ]]; then
                return 0
            fi
            work-open-window "$selected_repo"
            ;;
        help|-h|--help)
            work-help
            ;;
        *)
            echo "Error: unknown subcommand: $1" >&2
            work-help >&2
            return 1
            ;;
    esac
}
