if [[ -z "${__DOTFILES_WT_LIB_DIR:-}" ]]; then
    typeset -g __DOTFILES_WT_LIB_DIR="${${(%):-%x}:A:h}"
fi

source "${__DOTFILES_WT_LIB_DIR}/include-pattern.sh"

function __wt_local_env_file_candidates() {
    local repo_root="$1"
    local file relative_path include_file entry line
    local -a candidates=()
    local -a include_files=()
    local -a matches=()

    if [[ -f "${repo_root}/.env.local" ]]; then
        candidates+=(".env.local")
    fi

    for file in "${repo_root}"/.env.*.local(N); do
        [[ -f "$file" ]] || continue
        relative_path="${file:t}"
        candidates+=("$relative_path")
    done

    include_files=(
        "${repo_root}/.worktreeinclude"
        "${XDG_CONFIG_HOME:-${HOME}/.config}/wt/include"
    )

    for include_file in "${include_files[@]}"; do
        [[ -f "$include_file" ]] || continue

        while IFS= read -r line || [[ -n "$line" ]]; do
            entry="$(dotfiles_trim_worktree_include_entry "$line")"
            [[ -n "$entry" && "$entry" != \#* ]] || continue

            while [[ "$entry" == ./* ]]; do
                entry="${entry#./}"
            done
            if ! dotfiles_worktree_include_pattern_is_safe "$entry"; then
                echo "Skipped unsafe worktree include pattern: $entry" >&2
                continue
            fi

            matches=("${(@f)$(__wt_expand_worktree_include_pattern "$repo_root" "$entry")}")
            for file in "${matches[@]}"; do
                [[ -f "$file" ]] || continue
                relative_path="${file#${repo_root}/}"
                candidates+=("$relative_path")
            done
        done < "$include_file"
    done

    (( ${#candidates[@]} > 0 )) || return 0

    local -A seen=()
    for relative_path in "${candidates[@]}"; do
        [[ -n "$relative_path" && -z "${seen[$relative_path]:-}" ]] || continue
        seen[$relative_path]=1
        printf '%s\n' "$relative_path"
    done
}

function __wt_expand_worktree_include_pattern() {
    emulate -L zsh
    setopt null_glob
    unsetopt bad_pattern bare_glob_qual extended_glob

    local repo_root="${1:-}"
    local pattern="${2:-}"
    local -a matches=()

    [[ -n "$repo_root" && -n "$pattern" ]] || return 0

    matches=("${repo_root}"/${~pattern})
    (( ${#matches[@]} > 0 )) || return 0
    printf '%s\n' "${matches[@]}"
}

function __wt_copy_local_env_files() {
    local source_repo_root="${1:-}"
    local target_dir="${2:-}"

    if [[ -z "$source_repo_root" || -z "$target_dir" ]]; then
        echo "Usage: __wt_copy_local_env_files <source-repo-root> <target-dir>" >&2
        return 1
    fi

    local target_repo_root=""
    target_repo_root="$(git -C "$target_dir" rev-parse --show-toplevel 2>/dev/null)" || return 1

    local relative_path source_file target_file
    while IFS= read -r relative_path; do
        [[ -n "$relative_path" ]] || continue

        if git -C "$source_repo_root" ls-files --error-unmatch -- "$relative_path" >/dev/null 2>&1; then
            echo "Skipped tracked local env file: $relative_path" >&2
            continue
        fi
        if ! git -C "$source_repo_root" check-ignore --quiet -- "$relative_path"; then
            echo "Skipped non-ignored local env file: $relative_path" >&2
            continue
        fi

        source_file="${source_repo_root}/${relative_path}"
        target_file="${target_repo_root}/${relative_path}"
        [[ -f "$source_file" ]] || continue
        if [[ -L "$source_file" ]]; then
            echo "Skipped symlink local env file: $relative_path" >&2
            continue
        fi

        if [[ -e "$target_file" || -L "$target_file" ]]; then
            echo "Skipped existing local env file: $relative_path" >&2
            continue
        fi

        mkdir -p -- "${target_file:h}" || return 1
        cp -p "$source_file" "$target_file" || return 1
        chmod 600 "$target_file" 2>/dev/null || true
        echo "Copied local env file: $relative_path" >&2
    done <<< "$(__wt_local_env_file_candidates "$source_repo_root")"
}
