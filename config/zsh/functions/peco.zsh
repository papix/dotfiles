#!/usr/bin/env zsh
########################################
# peco関数本体
########################################

function __dotfiles_history_candidates() {
    fc -rnl 1 2>/dev/null || true
}

function __dotfiles_peco_select_files() {
    ag -l | sort | peco --prompt 'FILE >'
}

function __dotfiles_peco_insert_selected_files() {
    local selected_files="$1"
    local escaped_files
    escaped_files=$(printf '%s\n' "$selected_files" | while IFS= read -r f; do printf '%q ' "$f"; done)

    local cmd="${BUFFER% }"
    BUFFER="${cmd} ${escaped_files}"
    CURSOR="${#BUFFER}"
}

# pecoで履歴を検索
function peco-history() {
    local selected_command
    selected_command="$(__dotfiles_history_candidates | peco --prompt 'HISTORY >' | head -n 1)"
    [[ -n "${selected_command}" ]] || return 0

    BUFFER="${selected_command}"
    CURSOR="${#BUFFER}"
    zle clear-screen
}

# pecoでファイルを検索
function peco-file() {
    # Gitリポジトリ内か確認
    if ! inside-git-repository; then
        echo "Error: peco-file (Ctrl+F) can only be used inside a Git repository" >&2
        return 1
    fi

    if [[ -n "${BUFFER}" ]]; then
        local selected_files
        selected_files="$(__dotfiles_peco_select_files)"
        [[ -n "$selected_files" ]] || return 0
        __dotfiles_peco_insert_selected_files "$selected_files"
    else
        local selected
        selected="$(__dotfiles_peco_select_files)"
        if [[ -n "${selected}" ]]; then
            local -a editor_cmd
            editor_cmd=(${(z)EDITOR})
            if (( ${#editor_cmd[@]} == 0 )); then
                return 1
            fi
            local -a files
            files=("${(@f)selected}")
            command "${editor_cmd[@]}" -- "${files[@]}"
        fi
    fi
}

# pecoでファイルを検索してnvimの閲覧専用モードで開く
function peco-file-less() {
    # Gitリポジトリ内か確認
    if ! inside-git-repository; then
        echo "Error: peco-file-less (Ctrl+G / Alt+F) can only be used inside a Git repository" >&2
        return 1
    fi

    if [[ -n "${BUFFER}" ]]; then
        local selected_files
        selected_files="$(__dotfiles_peco_select_files)"
        [[ -n "$selected_files" ]] || return 0
        __dotfiles_peco_insert_selected_files "$selected_files"
    else
        local selected
        selected="$(__dotfiles_peco_select_files)"
        if [[ -n "${selected}" ]]; then
            local -a files
            files=("${(@f)selected}")
            command nvim -R -n -i NONE -c 'setlocal readonly nomodifiable nomodified' -- "${files[@]}"
        fi
    fi
}

# 内容を検索してファイルを開く
function pero() {
    local selected
    selected=$(ag "${@}" . | peco | head -n 1)
    if [[ -z "${selected}" ]]; then
        return 0
    fi

    local file line editor_name
    file="${selected%%:*}"
    line="${selected#*:}"
    line="${line%%:*}"

    local -a editor_cmd
    editor_cmd=(${(z)EDITOR})
    if (( ${#editor_cmd[@]} == 0 )); then
        return 1
    fi

    editor_name="${editor_cmd[1]:t}"
    case "${editor_name}" in
    code | cursor)
        command "${editor_cmd[@]}" -g "${file}:${line}"
        ;;
    *)
        command "${editor_cmd[@]}" "+${line}" "${file}"
        ;;
    esac
}

# pecoでSSHホストを選択
function peco-ssh() {
    local -a ssh_files
    ssh_files=(${HOME}/.ssh/config(N) ${HOME}/.ssh/conf.d/*(N.))
    if (( ${#ssh_files[@]} == 0 )); then
        return 1
    fi

    local target
    target=$(awk '/^[[:space:]]*Host[[:space:]]+/ {for (i=2; i<=NF; i++) if ($i != "*" && $i !~ /[?*!]/) print $i}' ${ssh_files[@]} | sort -u | peco --prompt 'HOST >' | head -n 1)
    [[ -n "$target" ]] && ssh "$target"
}

# pecoでリポジトリを選択
function peco-src() {
    if ! command -v roots >/dev/null 2>&1; then
        echo "Error: roots command not found" >&2
        return 1
    fi
    local selected_repos=$(ghq list --full-path | roots | grep -v "/.next" | peco --prompt 'REPOSITORY >' | head -n 1)
    if [[ -n "$selected_repos" ]]; then
        BUFFER="cd ${(q)selected_repos}"
        zle accept-line
        zle clear-screen
    fi
}
