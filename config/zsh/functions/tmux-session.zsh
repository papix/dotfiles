#!/usr/bin/env zsh
########################################
# tmux session関数本体
########################################

function current-workspace() {
    local current_dir
    current_dir=$(pwd)
    local root=""
    if command -v ghq >/dev/null 2>&1; then
        root=$(ghq root 2>/dev/null || true)
    fi
    if [[ -z "$root" ]]; then
        echo "default"
        return
    fi

    if [[ "${current_dir}" != "${root}" && "${current_dir}" == "${root}"* ]]; then
        local workspace="${current_dir#$root/}"
        local arr=(${(s:/:)workspace})

        local service=${arr[1]}
        local user=${arr[2]}
        local repo=${arr[3]}

        if [[ $service && $user && $repo ]]; then
            if [[ $service == "github.com" ]]; then
                echo "${user}/${repo}"
            else
                echo "${service}/${user}/${repo}"
            fi
            return
        fi
    fi
    echo "default"
}

function sanitize_tmux_session_name() {
    local name="$1"

    # tmuxのターゲット解釈で問題にならないよう安全な文字に変換
    name="${name//[^A-Za-z0-9_-]/-}"
    while [[ "$name" == *--* ]]; do
        name="${name//--/-}"
    done
    while [[ "$name" == -* ]]; do
        name="${name#-}"
    done
    while [[ "$name" == *- ]]; do
        name="${name%-}"
    done

    if [[ -z "$name" ]]; then
        name="default"
    fi
    if ((${#name} > 80)); then
        name="${name[1,80]}"
    fi

    echo "$name"
}

function resolve_tmux_session_name() {
    local workspace="$1"
    local tmux_session_name="default"
    local raw_tmux_session_name=""

    if [[ -n "${workspace}" ]]; then
        raw_tmux_session_name="$workspace"
        tmux_session_name="$(sanitize_tmux_session_name "$workspace")"
    fi

    # 旧セッション互換: 生の名前が存在すれば優先して使用
    if [[ -n "$raw_tmux_session_name" ]]; then
        if [[ "$raw_tmux_session_name" != *.* && "$raw_tmux_session_name" != *:* ]]; then
            if command tmux has-session -t "$raw_tmux_session_name" 2>/dev/null; then
                tmux_session_name="$raw_tmux_session_name"
            fi
        fi
    fi

    echo "$tmux_session_name"
}

function should_auto_start_tmux() {
    [[ -z "${DISABLE_AUTO_TMUX:-}" ]] || return 1
    [[ "$OSTYPE" == linux* ]] || return 1
    [[ -z "${TMUX:-}" ]] || return 1
    [[ -z "${SSH_CONNECTION:-}" ]] || return 1
    [[ -z "${VSCODE_INJECTION:-}" ]] || return 1
    [[ -n "${COMMAND_CACHE[tmux]:-}" ]] || return 1
    return 0
}

function auto_start_tmux_session() {
    local workspace
    workspace="$(current-workspace)"

    local tmux_session_name
    tmux_session_name="$(resolve_tmux_session_name "$workspace")"

    echo "tmux session name: $tmux_session_name"

    if command tmux has-session -t "$tmux_session_name" 2>/dev/null; then
        echo "Attaching to existing tmux session"
        command tmux attach -t "$tmux_session_name" && exit
    else
        echo "Creating new tmux session"
        command tmux new -s "$tmux_session_name" && exit
    fi
}
