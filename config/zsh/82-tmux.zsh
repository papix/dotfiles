#!/usr/bin/env zsh
########################################
# Tmux連携
########################################
# 依存: 00-init.zsh (COMMAND_CACHEのため)

# tmux内での追加設定
function __dotfiles_setup_tmux_hooks() {
    local config_home
    config_home="${XDG_CONFIG_HOME:-${HOME}/.config}"

    # 新しい pane / window でも同じ PATH を引き継げるよう tmux サーバーに同期する
    command tmux set-environment -g PATH "$PATH" >/dev/null 2>&1 || true

    # tmux-git-window-name関数の読み込み
    if [[ -f "${config_home}/zsh/functions/tmux-git-window-name" ]]; then
        source "${config_home}/zsh/functions/tmux-git-window-name"
    fi

    if typeset -f tmux-git-window-name >/dev/null 2>&1; then
        # ディレクトリ変更時にwindow名を更新
        autoload -Uz add-zsh-hook
        add-zsh-hook chpwd tmux-git-window-name

        # プロンプト表示前にもwindow名を更新
        add-zsh-hook precmd tmux-git-window-name

        # 初回読み込み時に実行
        tmux-git-window-name
    fi
}

if [[ -n "${TMUX:-}" ]]; then
    __dotfiles_setup_tmux_hooks
fi
unfunction __dotfiles_setup_tmux_hooks

function __dotfiles_source_bin_script() {
    local script_name="$1"
    local script_path="${${(%):-%x}:A:h:h:h}/bin/${script_name}"

    if [[ -r "$script_path" ]]; then
        source "$script_path"
        return 0
    fi

    script_path="$(command -v "$script_name" 2>/dev/null || true)"
    if [[ -n "$script_path" && -r "$script_path" ]]; then
        source "$script_path"
    fi
}

__dotfiles_source_bin_script wt
__dotfiles_source_bin_script work
unfunction __dotfiles_source_bin_script

if ! typeset -f work >/dev/null 2>&1; then
    function work() {
        echo "Error: work command not found" >&2
        return 1
    }
fi

if ! typeset -f wt >/dev/null 2>&1; then
    function wt() {
        echo "Error: wt command not found" >&2
        return 1
    }
fi

__dotfiles_tmux_session_functions="${${(%):-%x}:A:h}/functions/tmux-session.zsh"
if [[ -r "$__dotfiles_tmux_session_functions" ]]; then
    source "$__dotfiles_tmux_session_functions"
fi
unset __dotfiles_tmux_session_functions

# tmuxの自動起動（Linux限定、SSH経由では無効、環境変数で無効化可能）
if should_auto_start_tmux; then
    auto_start_tmux_session
fi

# tmuxコマンドのラッパー関数
# 引数なしで実行時、既存セッションがあれば自動attach
# 参考: https://qiita.com/kawaz/items/0cd28a955205c79ec7e3
if [[ -n "${PS1:-}" ]] && [[ -z "${TMUX:-}" ]] && type tmux >/dev/null 2>&1; then
    function tmux() {
        if [[ $# == 0 ]] && command tmux has-session 2>/dev/null; then
            command tmux attach-session
        else
            command tmux "$@"
        fi
    }
fi

if typeset -f git-peco-switch >/dev/null 2>&1; then
    zle -N git-peco-switch
    bindkey '^b' git-peco-switch
fi
