# shellcheck shell=bash

dotfiles_trim_worktree_include_entry() {
    local dotfiles_include_entry="$1"
    dotfiles_include_entry="${dotfiles_include_entry%%#*}"
    dotfiles_include_entry="${dotfiles_include_entry#"${dotfiles_include_entry%%[![:space:]]*}"}"
    dotfiles_include_entry="${dotfiles_include_entry%"${dotfiles_include_entry##*[![:space:]]}"}"
    printf '%s\n' "$dotfiles_include_entry"
}

dotfiles_worktree_include_pattern_is_safe() {
    local dotfiles_include_pattern="${1:-}"

    [ -n "$dotfiles_include_pattern" ] || return 1
    case "$dotfiles_include_pattern" in
    /* | *..* | .git | .git/* | */.git | */.git/*)
        return 1
        ;;
    esac

    return 0
}
