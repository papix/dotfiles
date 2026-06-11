function __wt_worktree_display_label() {
    local worktree_path="${1:-}"
    local worktree_base="${WORKTREE_BASE_DIR:-${HOME}/.worktrees}"
    local relative_path=""

    if [[ -n "$worktree_path" && "$worktree_path" == "${worktree_base}"/* ]]; then
        relative_path="${worktree_path#${worktree_base}/}"
        print -r -- "${relative_path%/*}"
        return 0
    fi

    print -r -- "$(basename "$(dirname "$worktree_path")")"
}

function __wt_git_switch_candidate_rows() {
    local branch_info repository_paths
    local branch worktree worktree_path
    local current_worktree_path=""
    local -A seen_worktrees=()

    inside-git-repository || return 0

    current_worktree_path="$(git rev-parse --show-toplevel 2>/dev/null || true)"
    branch_info="$(git for-each-ref --format=$'%(refname:short)\t%(worktreepath)' refs/heads 2>/dev/null || true)"
    while IFS=$'\t' read -r branch worktree; do
        [[ -n "$branch" ]] || continue
        if [[ -n "$worktree" ]]; then
            seen_worktrees[$worktree]=1
            if [[ -n "$current_worktree_path" && "$worktree" == "$current_worktree_path" ]]; then
                printf '[branch]\t%s\t\t\n' "$branch"
            else
                worktree_path="$(__wt_target_path_for_worktree "$worktree")"
                printf '[worktree]\t%s\t%s\t%s\n' "$branch" "$worktree_path" "$(__wt_worktree_display_label "$worktree")"
            fi
        else
            printf '[branch]\t%s\t\t\n' "$branch"
        fi
    done <<< "$branch_info"

    repository_paths="$(__wt_current_repository_worktree_paths 2>/dev/null || true)"
    while IFS= read -r worktree_path; do
        [[ -n "$worktree_path" ]] || continue
        [[ -z "${seen_worktrees[$worktree_path]:-}" ]] || continue

        branch="$(git -C "$worktree_path" symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
        [[ -n "$branch" ]] || branch="$(git -C "$worktree_path" rev-parse --short HEAD 2>/dev/null || true)"
        [[ -n "$branch" ]] || branch="$(basename "$worktree_path")"

        printf '[worktree]\t%s\t%s\t%s\n' "$branch" "$worktree_path" "$(__wt_worktree_display_label "$worktree_path")"
    done <<< "$repository_paths"
}

function __wt_select_git_switch_candidate() {
    local rows kind target target_path label display selected_display candidate_text
    local -a candidate_kinds=()
    local -a candidate_targets=()
    local -a candidate_paths=()
    local -a candidate_labels=()
    local -a candidate_bases=()
    local -a candidate_displays=()
    local -A base_counts=()
    local -A display_counts=()
    local index base_key

    rows="$(__wt_git_switch_candidate_rows)" || return 1
    while IFS=$'\t' read -r kind target target_path label; do
        [[ -n "$kind" && -n "$target" ]] || continue
        candidate_kinds+=("$kind")
        candidate_targets+=("$target")
        candidate_paths+=("$target_path")
        candidate_labels+=("$label")
        base_key="${kind}"$'\t'"${target}"
        candidate_bases+=("$base_key")
        base_counts[$base_key]=$(( ${base_counts[$base_key]:-0} + 1 ))
    done <<< "$rows"

    for (( index = 1; index <= ${#candidate_kinds[@]}; index++ )); do
        display="${candidate_bases[$index]}"
        if (( base_counts[$display] > 1 )) && [[ -n "${candidate_labels[$index]}" ]]; then
            display="${display}"$'\t'"${candidate_labels[$index]}"
        fi
        display_counts[$display]=$(( ${display_counts[$display]:-0} + 1 ))
        if (( display_counts[$display] > 1 )); then
            display="${display}"$'\t'"#${display_counts[$display]}"
        fi
        candidate_displays+=("$display")
    done

    candidate_text="$(printf '%s\n' "${candidate_displays[@]}")"
    selected_display="$(peco --prompt 'GIT SWITCH >' <<< "$candidate_text")" || return 1
    selected_display="${selected_display%%$'\n'*}"
    [[ -n "$selected_display" ]] || return 0

    for (( index = 1; index <= ${#candidate_displays[@]}; index++ )); do
        if [[ "${candidate_displays[$index]}" = "$selected_display" ]]; then
            printf '%s\t%s\t%s\n' "${candidate_kinds[$index]}" "${candidate_targets[$index]}" "${candidate_paths[$index]}"
            return 0
        fi
    done

    echo "Error: invalid selection: $selected_display" >&2
    return 1
}

function __wt_finish_zle_widget() {
    local exit_code="$1"
    local message="${2:-}"

    if [[ -n "${ZLE_STATE:-}" ]]; then
        if [[ "$exit_code" -ne 0 && -n "$message" ]]; then
            zle -M "$message"
        fi
        zle reset-prompt
    elif [[ "$exit_code" -ne 0 && -n "$message" ]]; then
        print -r -- "$message" >&2
    fi

    return "$exit_code"
}

function git-peco-switch() {
    local selected_entry kind target target_path insert_value
    selected_entry="$(__wt_select_git_switch_candidate)" || return 1
    [[ -n "$selected_entry" ]] || return 0

    local IFS=$'\t'
    read -r kind target target_path <<< "$selected_entry"

    case "$kind" in
        "[branch]")
            insert_value="$target"
            ;;
        "[worktree]")
            insert_value="$target_path"
            ;;
        *)
            echo "Error: invalid selection: $selected_entry" >&2
            return 1
            ;;
    esac

    if [[ -n "${BUFFER:-}" ]]; then
        local cmd="${BUFFER% }"
        BUFFER="${cmd} ${(q)insert_value}"
        CURSOR="${#BUFFER}"
        return 0
    fi

    local switch_output=""
    local exit_code=0
    case "$kind" in
        "[branch]")
            switch_output="$(git-switch-branch "$target" 2>&1)"
            exit_code=$?
            ;;
        "[worktree]")
            if [[ -z "$target_path" || ! -d "$target_path" ]]; then
                switch_output="Error: worktree directory not found"
                exit_code=1
            else
                builtin cd -- "$target_path"
                exit_code=$?
            fi
            ;;
    esac

    __wt_finish_zle_widget "$exit_code" "$switch_output"
}
