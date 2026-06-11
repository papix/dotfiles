#!/usr/bin/env zsh
########################################
# 一般関数
########################################

if ! typeset -f __dotfiles_bindkey_insert_keymaps >/dev/null 2>&1; then
    function __dotfiles_bindkey_insert_keymaps() {
        local key_sequence="$1"
        local widget="$2"
        local keymap

        for keymap in emacs viins; do
            bindkey -M "$keymap" "$key_sequence" "$widget"
        done
    }
fi

# 1つ上のディレクトリに移動
function cdup() {
    echo
    cd ..
    zle reset-prompt
}
zle -N cdup
__dotfiles_bindkey_insert_keymaps '^u' cdup

# エポック時間を人間が読める形式に変換
function epoch() {
    if [[ $# -gt 0 ]]; then
        local format='+%Y-%m-%dT%H:%M:%S%z (%Z)'
        case $(uname) in
            Darwin)
                date -r "$1" "$format"
                ;;
            Linux)
                date -d "@$1" "$format"
                ;;
        esac
    else
        date +%s
    fi
}

# bin/copy-to-clipboard に実装を集約し、zsh 側は呼び出し口だけを持つ
function copy-to-clipboard() {
    local external script_path

    external=$(whence -p copy-to-clipboard 2>/dev/null || true)
    if [[ -n "$external" ]]; then
        command copy-to-clipboard "$@"
        return $?
    fi

    script_path="${${(%):-%x}:A:h:h:h}/bin/copy-to-clipboard"
    if [[ -x "$script_path" ]]; then
        "$script_path" "$@"
        return $?
    fi

    echo "Error: copy-to-clipboard command not found." >&2
    return 1
}

# Codespaces固有の関数は15-platform-codespaces.zshに移動

# compinit関連のセキュリティチェック
function zsh-compaudit-check() {
    autoload -Uz compaudit

    local -a insecure_dirs
    insecure_dirs=("${(@f)$(compaudit 2>/dev/null)}")

    if (( ${#insecure_dirs} == 0 )); then
        echo "compaudit: no insecure directories found"
        return 0
    fi

    echo "compaudit: insecure directories detected"
    printf '%s\n' "${insecure_dirs[@]}"
    return 1
}
