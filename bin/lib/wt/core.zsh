# wt の共通処理と worktree dispatch。source された場合は対話 zsh 用の関数を定義し、
# コマンドとして実行された場合は親 shell を移動できないため対象 path を出力する。
if [[ "${ZSH_EVAL_CONTEXT:-}" != *:file ]]; then
    set -euo pipefail
fi

if [[ -z "${__DOTFILES_WT_BIN_DIR:-}" ]]; then
    typeset -g __DOTFILES_WT_BIN_DIR="${${(%):-%x}:A:h:h:h}"
fi

if ! typeset -f inside-git-repository >/dev/null 2>&1; then
    function inside-git-repository() {
        git rev-parse --is-inside-work-tree >/dev/null 2>&1
    }
fi

if ! typeset -f git-default-branch >/dev/null 2>&1; then
    function git-default-branch() {
        local default=""
        default="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
        default="${default#origin/}"
        if [[ -n "$default" ]]; then
            echo "$default"
            return 0
        fi

        if git show-ref --verify --quiet refs/heads/main; then
            echo "main"
            return 0
        fi
        if git show-ref --verify --quiet refs/heads/master; then
            echo "master"
            return 0
        fi

        echo "main"
    }
fi

if ! typeset -f git-switch-branch >/dev/null 2>&1; then
    function git-switch-branch() {
        local branch="${1:-}"
        if [[ -z "$branch" ]]; then
            echo "Usage: git-switch-branch <branch-name>" >&2
            return 1
        fi

        git checkout "$branch"
    }
fi

function __wt_default_start_point() {
    local default_branch
    default_branch="$(git-default-branch)"

    if git show-ref --verify --quiet "refs/remotes/origin/${default_branch}"; then
        echo "refs/remotes/origin/${default_branch}"
        return 0
    fi
    if git show-ref --verify --quiet "refs/heads/${default_branch}"; then
        echo "${default_branch}"
        return 0
    fi

    echo "HEAD"
}

function __wt_relative_path_is_safe() {
    local relative_path="${1:-}"
    [[ -n "$relative_path" ]] || return 1
    [[ "$relative_path" != /* ]] || return 1

    local -a path_components
    local component
    path_components=("${(@s:/:)relative_path}")
    for component in "${path_components[@]}"; do
        [[ -n "$component" && "$component" != "." && "$component" != ".." ]] || return 1
    done

    return 0
}

function __wt_print_safe_relative_path() {
    local relative_path="${1:-}"
    __wt_relative_path_is_safe "$relative_path" || return 1
    print -r -- "$relative_path"
}

function __wt_remote_relative_path() {
    local remote_url="${1:-}"
    local normalized="${remote_url%.git}"

    case "$normalized" in
        git@*:*/*)
            local host_and_path="${normalized#git@}"
            local host="${host_and_path%%:*}"
            local remote_path_part="${host_and_path#*:}"
            __wt_print_safe_relative_path "${host}/${remote_path_part}" || return 2
            return 0
            ;;
        ssh://git@*/*)
            local without_scheme="${normalized#ssh://}"
            local host_and_path="${without_scheme#git@}"
            local host="${host_and_path%%/*}"
            local remote_path_part="${host_and_path#*/}"
            __wt_print_safe_relative_path "${host}/${remote_path_part}" || return 2
            return 0
            ;;
        http://*/*/*|https://*/*/*)
            local without_scheme="${normalized#*://}"
            local host="${without_scheme%%/*}"
            local remote_path_part="${without_scheme#*/}"
            __wt_print_safe_relative_path "${host}/${remote_path_part}" || return 2
            return 0
            ;;
    esac

    return 1
}

function __wt_repository_relative_path() {
    local repo_root
    repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" || return 1

    local ghq_root=""
    if command -v ghq >/dev/null 2>&1; then
        ghq_root="$(ghq root 2>/dev/null || true)"
    fi
    if [[ -n "$ghq_root" && "$repo_root" == "${ghq_root}"/* ]]; then
        __wt_print_safe_relative_path "${repo_root#${ghq_root}/}"
        return $?
    fi
    if [[ -n "$ghq_root" ]]; then
        local repo_root_real ghq_root_real
        repo_root_real="$(cd "$repo_root" 2>/dev/null && pwd -P)" || repo_root_real=""
        ghq_root_real="$(cd "$ghq_root" 2>/dev/null && pwd -P)" || ghq_root_real=""
        if [[ -n "$repo_root_real" && -n "$ghq_root_real" && "$repo_root_real" == "${ghq_root_real}"/* ]]; then
            __wt_print_safe_relative_path "${repo_root_real#${ghq_root_real}/}"
            return $?
        fi
    fi

    local remote_url=""
    remote_url="$(git remote get-url origin 2>/dev/null || true)"
    if [[ -n "$remote_url" ]]; then
        local remote_path=""
        local remote_path_exit_code=0
        remote_path="$(__wt_remote_relative_path "$remote_url" 2>/dev/null)" || remote_path_exit_code=$?
        if [[ "$remote_path_exit_code" -eq 0 && -n "$remote_path" ]]; then
            __wt_print_safe_relative_path "$remote_path"
            return $?
        fi
        if [[ "$remote_path_exit_code" -eq 2 ]]; then
            return 1
        fi
    fi

    local repo_hash=""
    repo_hash="$(printf '%s' "$repo_root" | git hash-object --stdin 2>/dev/null || true)"
    if [[ -n "$repo_hash" ]]; then
        __wt_print_safe_relative_path "local/$(basename "$repo_root")-${repo_hash[1,12]}"
        return $?
    fi

    __wt_print_safe_relative_path "local/$(basename "$repo_root")"
}

function __wt_worktree_root_path() {
    local branch="${1:-}"
    local worktree_base="${WORKTREE_BASE_DIR:-${HOME}/.worktrees}"
    local relative_path

    if ! __wt_relative_path_is_safe "$branch"; then
        print -u2 -- "wt: unsafe branch/worktree name: $branch"
        return 1
    fi

    relative_path="$(__wt_repository_relative_path)" || return 1
    if ! __wt_relative_path_is_safe "$relative_path"; then
        print -u2 -- "wt: unsafe repository path: $relative_path"
        return 1
    fi

    echo "${worktree_base}/${relative_path}/${branch}"
}

function __wt_generated_branch_name() {
    local timestamp
    timestamp="$(date +%Y%m%d-%H%M%S)" || return 1

    local base="worktree-${timestamp}"
    local candidate="$base"
    local index=2

    while true; do
        local existing_worktree=""
        existing_worktree="$(__wt_existing_worktree_path "$candidate" 2>/dev/null || true)"

        local worktree_root=""
        worktree_root="$(__wt_worktree_root_path "$candidate" 2>/dev/null || true)"

        if ! git show-ref --verify --quiet "refs/heads/${candidate}" \
            && ! git show-ref --verify --quiet "refs/remotes/origin/${candidate}" \
            && [[ -z "$existing_worktree" ]] \
            && [[ -z "$worktree_root" || ! -e "$worktree_root" ]]; then
            print -r -- "$candidate"
            return 0
        fi

        candidate="${base}-${index}"
        (( index++ ))
    done
}

function __wt_existing_worktree_path() {
    local branch="${1:-}"
    local worktree_info
    local worktree_path=""
    local line=""

    worktree_info="$(git worktree list --porcelain 2>/dev/null)" || return 1

    while IFS= read -r line; do
        case "$line" in
            "worktree "*)
                worktree_path="${line#worktree }"
                ;;
            "branch refs/heads/${branch}")
                print -r -- "$worktree_path"
                return 0
                ;;
            "")
                worktree_path=""
                ;;
        esac
    done <<< "$worktree_info"

    return 1
}

function __wt_target_path_for_worktree() {
    local worktree_path="${1:-}"
    local repo_prefix
    repo_prefix="$(git rev-parse --show-prefix 2>/dev/null)" || return 1

    local trimmed_worktree_path="${worktree_path%/}"
    if [[ -n "$repo_prefix" ]]; then
        local target_path="${trimmed_worktree_path}/${repo_prefix%/}"
        if [[ -d "$target_path" ]]; then
            print -r -- "$target_path"
            return 0
        fi
    fi

    if [[ -n "$trimmed_worktree_path" ]]; then
        print -r -- "$trimmed_worktree_path"
        return 0
    fi

    print -r -- "$worktree_path"
}

function __wt_resolve_target() {
    local target="${1:-}"

    if [[ -d "$target" ]]; then
        (
            builtin cd -- "$target" >/dev/null 2>&1 && pwd -P
        )
        return $?
    fi

    local worktree_path=""
    worktree_path="$(__wt_existing_worktree_path "$target" 2>/dev/null || true)"
    if [[ -n "$worktree_path" && -d "$worktree_path" ]]; then
        __wt_target_path_for_worktree "$worktree_path"
        return $?
    fi

    return 1
}

function __wt_open_target() {
    local target_dir="${1:-}"
    local workspace_name="${2:-}"

    if [[ -z "$target_dir" || ! -d "$target_dir" ]]; then
        echo "Error: worktree directory not found" >&2
        return 1
    fi

    target_dir="$(
        builtin cd -- "$target_dir" >/dev/null 2>&1 && pwd -P
    )" || return 1
    [[ -n "$workspace_name" ]] || workspace_name="$(basename "$target_dir")"

    # script として呼ばれた場合、親 shell の cwd は変更できないため path を返す。
    if [[ "${DOTFILES_WORKTREE_SCRIPT_MODE:-}" = "1" ]]; then
        print -r -- "$target_dir"
        return 0
    fi

    if [[ -n "${TMUX:-}" ]]; then
        command tmux new-window -n "$workspace_name" -c "$target_dir"
        return $?
    fi

    builtin cd -- "$target_dir"
}

function __wt_ensure_worktree() {
    local branch="${1:-}"
    if [[ -z "$branch" ]]; then
        echo "Usage: wt new [branch]" >&2
        return 1
    fi
    if ! inside-git-repository; then
        echo "Error: wt new must be run inside a git repository" >&2
        return 1
    fi

    local existing_target=""
    existing_target="$(__wt_resolve_target "$branch" 2>/dev/null || true)"
    if [[ -n "$existing_target" && -d "$existing_target" ]]; then
        echo "$existing_target"
        return 0
    fi

    local worktree_root=""
    worktree_root="$(__wt_worktree_root_path "$branch")" || return 1
    mkdir -p -- "$(dirname "$worktree_root")" || return 1

    if git show-ref --verify --quiet "refs/heads/${branch}"; then
        git worktree add "$worktree_root" "$branch" >&2 || return 1
    elif git show-ref --verify --quiet "refs/remotes/origin/${branch}"; then
        git worktree add --track -b "$branch" "$worktree_root" "origin/${branch}" >&2 || return 1
    else
        local start_point=""
        start_point="$(__wt_default_start_point)"
        git worktree add -b "$branch" "$worktree_root" "$start_point" >&2 || return 1
    fi

    __wt_target_path_for_worktree "$worktree_root"
}


function __wt_managed_worktree_paths() {
    local worktree_base="${WORKTREE_BASE_DIR:-${HOME}/.worktrees}"

    [[ -d "$worktree_base" ]] || return 1

    find "$worktree_base" -type f -name .git -print 2>/dev/null \
        | while IFS= read -r git_file; do
            dirname "$git_file"
        done \
        | sort -u
}

function __wt_current_repository_worktree_paths() {
    local worktree_info worktree_path line

    worktree_info="$(git worktree list --porcelain 2>/dev/null)" || return 1

    while IFS= read -r line; do
        case "$line" in
            "worktree "*)
                worktree_path="${line#worktree }"
                print -r -- "$worktree_path"
                ;;
        esac
    done <<< "$worktree_info"
}

function __wt_real_path() {
    local target_path="${1:-}"

    [[ -n "$target_path" && -d "$target_path" ]] || return 1
    (
        builtin cd -- "$target_path" >/dev/null 2>&1 && pwd -P
    )
}

function __wt_worktree_kind_for_path() {
    local worktree_path="${1:-}"
    local main_worktree=""
    local worktree_real=""
    local main_real=""

    main_worktree="$(__wt_main_worktree_for_path "$worktree_path")" || return 1
    worktree_real="$(__wt_real_path "$worktree_path")" || return 1
    main_real="$(__wt_real_path "$main_worktree")" || return 1

    if [[ "$worktree_real" == "$main_real" ]]; then
        print -r -- "main"
    else
        print -r -- "linked"
    fi
}

function __wt_branch_for_path() {
    local worktree_path="${1:-}"
    local branch=""

    branch="$(git -C "$worktree_path" symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
    [[ -n "$branch" ]] || branch="$(git -C "$worktree_path" rev-parse --short HEAD 2>/dev/null || true)"
    [[ -n "$branch" ]] || branch="unknown"

    print -r -- "$branch"
}

function __wt_dirty_state_for_path() {
    local worktree_path="${1:-}"
    local dirty_output=""

    dirty_output="$(git -C "$worktree_path" status --porcelain 2>/dev/null || true)"
    if [[ -n "$dirty_output" ]]; then
        print -r -- "dirty"
    else
        print -r -- "clean"
    fi
}

function __wt_full_worktree_label() {
    local worktree_path="${1:-}"
    local worktree_base="${WORKTREE_BASE_DIR:-${HOME}/.worktrees}"
    local relative_path=""

    if [[ -n "$worktree_path" && "$worktree_path" == "${worktree_base}"/* ]]; then
        relative_path="${worktree_path#${worktree_base}/}"
        print -r -- "$relative_path"
        return 0
    fi

    print -r -- "$(basename "$worktree_path")"
}

function __wt_select_managed_worktree() {
    local prompt="${1:-WORKTREE >}"

    if ! command -v peco >/dev/null 2>&1; then
        echo "Error: peco command not found" >&2
        return 1
    fi

    local candidates selected_worktree
    candidates="$(__wt_managed_worktree_paths 2>/dev/null || true)"
    selected_worktree="$(peco --prompt "$prompt" <<< "$candidates")" || return 1
    print -r -- "${selected_worktree%%$'\n'*}"
}

function __wt_main_worktree_for_path() {
    local worktree_path="${1:-}"
    local common_dir=""

    common_dir="$(git -C "$worktree_path" rev-parse --git-common-dir 2>/dev/null)" || return 1
    if [[ "$common_dir" != /* ]]; then
        common_dir="${worktree_path}/${common_dir}"
    fi
    (
        builtin cd -- "${common_dir}/.." >/dev/null 2>&1 && pwd -P
    )
}

function __wt_branch_is_protected() {
    local branch="${1:-}"
    local default_branch="${2:-}"
    local current_branch="${3:-}"

    [[ -n "$branch" ]] || return 0
    [[ "$branch" != main ]] || return 0
    [[ "$branch" != master ]] || return 0
    [[ "$branch" != develop ]] || return 0
    [[ -z "$default_branch" || "$branch" != "$default_branch" ]] || return 0
    [[ -z "$current_branch" || "$branch" != "$current_branch" ]] || return 0

    return 1
}

function __wt_print_prefixed_lines() {
    local output="${1:-}"
    local line=""

    if [[ -z "$output" ]]; then
        echo "  (none)"
        return 0
    fi

    while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        print -r -- "  ${line}"
    done <<< "$output"
}


function __wt_where_help() {
    echo "Usage:"
    echo "  wt where [--porcelain]   Show the current worktree location"
}

function __wt_where() {
    local porcelain=0
    local arg

    for arg in "$@"; do
        case "$arg" in
            --porcelain)
                porcelain=1
                ;;
            -h|--help)
                __wt_where_help
                return 0
                ;;
            *)
                echo "Error: unknown wt where option: $arg" >&2
                __wt_where_help >&2
                return 1
                ;;
        esac
    done

    if ! inside-git-repository; then
        echo "Error: wt where must be run inside a git repository" >&2
        return 1
    fi

    local worktree_path main_worktree branch dirty_state kind label
    worktree_path="$(git rev-parse --show-toplevel 2>/dev/null)" || return 1
    main_worktree="$(__wt_main_worktree_for_path "$worktree_path")" || return 1
    branch="$(__wt_branch_for_path "$worktree_path")"
    dirty_state="$(__wt_dirty_state_for_path "$worktree_path")"
    kind="$(__wt_worktree_kind_for_path "$worktree_path")" || return 1
    label="$(__wt_full_worktree_label "$worktree_path")"

    if (( porcelain )); then
        print -r -- "kind	${kind}"
        print -r -- "dirty	${dirty_state}"
        print -r -- "branch	${branch}"
        print -r -- "label	${label}"
        print -r -- "path	${worktree_path}"
        print -r -- "main	${main_worktree}"
        return 0
    fi

    printf '%-6s %-5s %-32s %s\n' "$kind" "$dirty_state" "$branch" "$worktree_path"
    if [[ "$kind" == "linked" ]]; then
        print -r -- "main:  $main_worktree"
    fi
    print -r -- "label: $label"
}

function __wt_done_help() {
    echo "Usage:"
    echo "  wt done [--keep-branch]  Remove the current clean linked worktree"
}

function __wt_done() {
    local keep_branch=0
    local arg

    for arg in "$@"; do
        case "$arg" in
            --keep-branch)
                keep_branch=1
                ;;
            -h|--help)
                __wt_done_help
                return 0
                ;;
            *)
                echo "Error: unknown wt done option: $arg" >&2
                __wt_done_help >&2
                return 1
                ;;
        esac
    done

    if ! inside-git-repository; then
        echo "Error: wt done must be run inside a git repository" >&2
        return 1
    fi

    local worktree_path main_worktree kind branch dirty_state default_branch
    local delete_output=""
    worktree_path="$(git rev-parse --show-toplevel 2>/dev/null)" || return 1
    main_worktree="$(__wt_main_worktree_for_path "$worktree_path")" || return 1
    kind="$(__wt_worktree_kind_for_path "$worktree_path")" || return 1
    branch="$(git -C "$worktree_path" symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
    dirty_state="$(__wt_dirty_state_for_path "$worktree_path")"
    default_branch="$(git-default-branch)"

    if [[ "$kind" == "main" ]]; then
        echo "Error: wt done cannot remove the main worktree" >&2
        return 1
    fi
    if [[ "$dirty_state" != "clean" ]]; then
        echo "Error: wt done refuses to remove a dirty worktree: $worktree_path" >&2
        return 1
    fi

    if [[ "${DOTFILES_WORKTREE_SCRIPT_MODE:-}" != "1" ]]; then
        builtin cd -- "$main_worktree" || return 1
    fi

    git -C "$main_worktree" worktree remove "$worktree_path" || return $?
    echo "Removed worktree: $worktree_path"

    if (( keep_branch )); then
        if [[ -n "$branch" ]]; then
            echo "Kept branch: $branch"
        else
            echo "No branch deleted: detached or unknown HEAD"
        fi
        return 0
    fi
    if [[ -z "$branch" ]]; then
        echo "No branch deleted: detached or unknown HEAD"
        return 0
    fi
    if __wt_branch_is_protected "$branch" "$default_branch" ""; then
        echo "Kept protected branch: $branch"
        return 0
    fi

    if delete_output="$(git -C "$main_worktree" branch -d "$branch" 2>&1)"; then
        print -r -- "$delete_output"
    else
        print -r -- "$delete_output" >&2
        echo "Kept branch: $branch"
    fi
}

function __wt_new() {
    local branch=""
    local copy_local_env=0
    local arg

    for arg in "$@"; do
        case "$arg" in
            --copy-local-env)
                copy_local_env=1
                ;;
            -h|--help)
                __wt_new_help
                return 0
                ;;
            -*)
                echo "Error: unknown wt new option: $arg" >&2
                __wt_new_help >&2
                return 1
                ;;
            *)
                if [[ -n "$branch" ]]; then
                    echo "Error: wt new accepts at most one branch" >&2
                    __wt_new_help >&2
                    return 1
                fi
                branch="$arg"
                ;;
        esac
    done

    if ! inside-git-repository; then
        echo "Error: wt new must be run inside a git repository" >&2
        return 1
    fi

    if [[ -z "$branch" ]]; then
        branch="$(__wt_generated_branch_name)" || return 1
    fi

    local source_repo_root existing_target target_dir
    source_repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" || return 1
    existing_target="$(__wt_resolve_target "$branch" 2>/dev/null || true)"
    target_dir="$(__wt_ensure_worktree "$branch")" || return 1

    if (( copy_local_env )) && [[ -z "$existing_target" ]]; then
        __wt_copy_local_env_files "$source_repo_root" "$target_dir" || return 1
    fi

    __wt_open_target "$target_dir" "$branch"
}

function __wt_open() {
    local target="${1:-}"
    local target_dir=""

    if [[ -n "$target" ]]; then
        target_dir="$(__wt_resolve_target "$target")" || {
            echo "Error: worktree not found: $target" >&2
            return 1
        }
        if [[ -d "$target" ]]; then
            target="$(basename "$target_dir")"
        fi
    else
        target_dir="$(__wt_select_managed_worktree 'WORKTREE OPEN >')" || return 1
        if [[ -z "$target_dir" ]]; then
            return 0
        fi
        target="$(basename "$target_dir")"
    fi

    __wt_open_target "$target_dir" "$target"
}

function git-switch-worktree() {
    local target="${1:-}"
    if [[ -z "$target" ]]; then
        echo "Usage: git-switch-worktree <branch|path>" >&2
        return 1
    fi

    __wt_open "$target"
}


function __wt_list() {
    if ! inside-git-repository; then
        echo "Error: wt list must be run inside a git repository" >&2
        return 1
    fi

    git worktree list "$@"
}

function __wt_remove() {
    local target="${1:-}"
    shift || true
    local target_dir=""

    if [[ -n "$target" ]]; then
        target_dir="$(__wt_resolve_target "$target")" || {
            echo "Error: worktree not found: $target" >&2
            return 1
        }
    else
        target_dir="$(__wt_select_managed_worktree 'WORKTREE REMOVE >')" || return 1
        if [[ -z "$target_dir" ]]; then
            return 0
        fi
    fi

    local main_worktree=""
    main_worktree="$(__wt_main_worktree_for_path "$target_dir")" || return 1
    git -C "$main_worktree" worktree remove "$@" "$target_dir"
}

function __wt_prune() {
    if ! inside-git-repository; then
        echo "Error: wt prune must be run inside a git repository" >&2
        return 1
    fi

    case "${1:-}" in
        ""|stale)
            [[ $# -gt 0 ]] && shift
            git worktree prune --verbose "$@"
            ;;
        expired)
            shift
            git worktree prune --expire now --verbose "$@"
            ;;
        *)
            git worktree prune "$@"
            ;;
    esac
}

function __wt_help() {
    echo "Usage:"
    echo "  wt new [options] [branch]  Create or reuse a worktree and open it"
    echo "  wt open [branch|path]    Open an existing worktree"
    echo "  wt where [--porcelain]   Show the current worktree location"
    echo "  wt done [--keep-branch]  Remove the current clean linked worktree"
    echo "  wt list                  List git worktrees"
    echo "  wt remove [branch|path]  Remove a worktree"
    echo "  wt prune [stale|expired] Prune stale worktree metadata"
    echo "  wt doctor [--fetch] [--all-repos]  Show safe cleanup candidates"
}

function __wt_new_help() {
    echo "Usage:"
    echo "  wt new [--copy-local-env] [branch]"
    echo ""
    echo "Options:"
    echo "  --copy-local-env     Copy ignored .env.local, .env.*.local, and allowlisted files"
    echo ""
    echo "Allowlist files:"
    echo "  .worktreeinclude"
    echo "  \${XDG_CONFIG_HOME:-\$HOME/.config}/wt/include"
}

function wt() {
    case "${1:-}" in
        new)
            shift
            __wt_new "$@"
            ;;
        open)
            shift
            __wt_open "$@"
            ;;
        where)
            shift
            __wt_where "$@"
            ;;
        done)
            shift
            __wt_done "$@"
            ;;
        list|ls)
            shift
            __wt_list "$@"
            ;;
        remove|rm)
            shift
            __wt_remove "$@"
            ;;
        prune)
            shift
            __wt_prune "$@"
            ;;
        doctor)
            shift
            __wt_doctor "$@"
            ;;
        help|-h|--help)
            __wt_help
            ;;
        *)
            echo "Error: unknown subcommand: ${1:-}" >&2
            __wt_help >&2
            return 1
            ;;
    esac
}
