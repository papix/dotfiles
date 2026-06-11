function __wt_doctor_print_worktree_paths() {
    local worktree_paths="${1:-}"
    local worktree_path branch dirty_state kind label
    local printed_count=0

    while IFS= read -r worktree_path; do
        [[ -n "$worktree_path" && -d "$worktree_path" ]] || continue

        branch="$(__wt_branch_for_path "$worktree_path")"
        dirty_state="$(__wt_dirty_state_for_path "$worktree_path")"
        kind="$(__wt_worktree_kind_for_path "$worktree_path" 2>/dev/null || print -r -- "unknown")"
        label="$(__wt_full_worktree_label "$worktree_path")"

        printf '  %-6s %-5s %-28s %-40s %s\n' "$kind" "$dirty_state" "$branch" "$label" "$worktree_path"
        (( printed_count += 1 ))
    done <<< "$worktree_paths"

    if (( printed_count == 0 )); then
        echo "  (none)"
    fi
}

function __wt_doctor_print_merged_branches() {
    local default_branch="$1"
    local current_branch="$2"
    local merged_info branch_info
    local -a merged_branches=()
    local -a candidates=()
    local branch worktree

    merged_info="$(git for-each-ref --format='%(refname:short)' --merged "$default_branch" refs/heads 2>/dev/null || true)"
    merged_branches=("${(@f)merged_info}")
    branch_info="$(git for-each-ref --format=$'%(refname:short)\t%(worktreepath)' refs/heads 2>/dev/null || true)"

    while IFS=$'\t' read -r branch worktree; do
        [[ -n "$branch" ]] || continue
        [[ -z "$worktree" ]] || continue
        __wt_branch_is_protected "$branch" "$default_branch" "$current_branch" && continue
        if (( ${merged_branches[(Ie)$branch]} )); then
            candidates+=("$branch")
        fi
    done <<< "$branch_info"

    if (( ${#candidates[@]} == 0 )); then
        echo "  (none)"
        return 0
    fi

    printf '  %s\n' "${candidates[@]}"
}

function __wt_doctor_print_gone_branches() {
    local default_branch="$1"
    local current_branch="$2"
    local branch_info branch upstream_track worktree
    local -a candidates=()

    branch_info="$(git for-each-ref --format=$'%(refname:short)\t%(upstream:track)\t%(worktreepath)' refs/heads 2>/dev/null || true)"

    while IFS=$'\t' read -r branch upstream_track worktree; do
        [[ -n "$branch" ]] || continue
        [[ "$upstream_track" == *gone* ]] || continue
        [[ -z "$worktree" ]] || continue
        __wt_branch_is_protected "$branch" "$default_branch" "$current_branch" && continue
        candidates+=("$branch")
    done <<< "$branch_info"

    if (( ${#candidates[@]} == 0 )); then
        echo "  (none)"
        return 0
    fi

    printf '  %s\n' "${candidates[@]}"
}

function __wt_doctor_print_managed_worktrees() {
    local managed_paths=""

    managed_paths="$(__wt_managed_worktree_paths 2>/dev/null || true)"
    __wt_doctor_print_worktree_paths "$managed_paths"
}

function __wt_doctor_help() {
    echo "Usage:"
    echo "  wt doctor [--fetch] [--all-repos]  Show safe cleanup candidates"
}

function __wt_doctor() {
    local run_fetch=0
    local all_repos=0
    local arg

    for arg in "$@"; do
        case "$arg" in
            --fetch)
                run_fetch=1
                ;;
            --all-repos)
                all_repos=1
                ;;
            -h|--help)
                __wt_doctor_help
                return 0
                ;;
            *)
                echo "Error: unknown wt doctor option: $arg" >&2
                __wt_doctor_help >&2
                return 1
                ;;
        esac
    done

    if ! inside-git-repository; then
        echo "Error: wt doctor must be run inside a git repository" >&2
        return 1
    fi

    local repo_root default_branch current_branch prune_output
    repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" || return 1
    default_branch="$(git-default-branch)"
    current_branch="$(git symbolic-ref --quiet --short HEAD 2>/dev/null || true)"

    echo "Worktree doctor"
    echo "Repository: $repo_root"
    echo "Default branch: $default_branch"
    if [[ -n "$current_branch" ]]; then
        echo "Current branch: $current_branch"
    else
        echo "Current branch: (detached)"
    fi
    if (( all_repos )); then
        echo "Scope: all managed worktrees"
    else
        echo "Scope: current repository"
    fi

    if (( run_fetch )); then
        echo ""
        echo "Fetch:"
        git fetch --prune --prune-tags || return $?
    else
        echo "Fetch: skipped (use --fetch)"
    fi

    echo ""
    echo "Merged local branches:"
    __wt_doctor_print_merged_branches "$default_branch" "$current_branch"

    echo ""
    echo "Gone upstream branches:"
    __wt_doctor_print_gone_branches "$default_branch" "$current_branch"

    echo ""
    echo "Stale worktree metadata (dry-run):"
    prune_output="$(git worktree prune --dry-run --verbose 2>&1 || true)"
    __wt_print_prefixed_lines "$prune_output"

    echo ""
    if (( all_repos )); then
        echo "Managed worktrees:"
        __wt_doctor_print_managed_worktrees
    else
        echo "Current repository worktrees:"
        __wt_doctor_print_worktree_paths "$(__wt_current_repository_worktree_paths 2>/dev/null || true)"
    fi
}
