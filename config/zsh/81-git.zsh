#!/usr/bin/env zsh
########################################
# Git関数
########################################
# 依存: 80-peco.zsh (peco関数のため)

# Gitリポジトリ内か確認
function inside-git-repository() {
    if ( git rev-parse --is-inside-work-tree > /dev/null 2>&1 ); then
        return 0
    else
        return 1
    fi
}

# デフォルトブランチ名を取得
function git-default-branch() {
    local default=""
    # origin/HEAD が設定されていれば最優先
    default=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)
    default=${default#origin/}
    if [[ -n "${default}" ]]; then
        echo "${default}"
        return
    fi

    # ローカルに存在するブランチを優先
    if git show-ref --verify --quiet refs/heads/main; then
        echo "main"
        return
    fi
    if git show-ref --verify --quiet refs/heads/master; then
        echo "master"
        return
    fi

    echo "main"
}

# ブランチに切り替え
# 使用法: git-switch-branch <branch-name>
# 戻り値: 成功時0、失敗時1
function git-switch-branch() {
    local branch="${1:-}"
    if [[ -z "${branch}" ]]; then
        echo "Usage: git-switch-branch <branch-name>" >&2
        return 1
    fi

    git checkout "${branch}"
}

# main/masterブランチにチェックアウト
function git-checkout-main() {
    local default
    default=$(git-default-branch)

    local current_root
    if ! current_root=$(git rev-parse --show-toplevel 2>/dev/null); then
        git-switch-branch "${default}"
        return
    fi

    local default_worktree
    default_worktree=$(git for-each-ref --format='%(worktreepath)' "refs/heads/${default}" 2>/dev/null)

    if [[ -n "${default_worktree}" ]]; then
        local current_root_real
        current_root_real=$(cd -- "${current_root}" 2>/dev/null && pwd -P) || current_root_real="${current_root}"
        local default_worktree_real
        default_worktree_real=$(cd -- "${default_worktree}" 2>/dev/null && pwd -P) || default_worktree_real="${default_worktree}"

        if [[ "${default_worktree_real}" != "${current_root_real}" ]]; then
            local target_dir="${default_worktree}"
            # 同じ相対ディレクトリが元worktreeにもあれば、そこへ戻る
            if [[ "${PWD}" == "${current_root}/"* ]]; then
                local relative_dir="${PWD#${current_root}/}"
                if [[ -d "${default_worktree}/${relative_dir}" ]]; then
                    target_dir="${default_worktree}/${relative_dir}"
                fi
            fi

            cd -- "${target_dir}"
            return
        fi
    fi

    git-switch-branch "${default}"
}

# マージ済みブランチを削除
function git-delete-branch() {
    (
        local default
        default=$(git-default-branch)
        local current
        current=$(git symbolic-ref --short HEAD 2>/dev/null)
        local confirm
        local branch
        local branch_info
        local merged_info
        local worktree=""
        local -a deletable=()
        local -a merged_branches=()

        merged_info="$(git for-each-ref --format='%(refname:short)' --merged "${default}" refs/heads 2>/dev/null)"
        merged_branches=("${(@f)merged_info}")
        branch_info="$(git for-each-ref --format=$'%(refname:short)\t%(worktreepath)' refs/heads 2>/dev/null)"

        while IFS=$'\t' read -r branch worktree; do
            if [[ -z "${branch}" ]]; then
                continue
            fi
            if [[ "${branch}" == "${default}" || "${branch}" == "${current}" ]]; then
                continue
            fi
            if [[ -z "${worktree}" ]]; then
                if (( ${merged_branches[(Ie)${branch}]} )); then
                    deletable+=("${branch}")
                fi
            fi
        done <<< "${branch_info}"

        if (( ${#deletable[@]} == 0 )); then
            echo "No branches to delete."
            return 0
        fi

        echo "Merged branches to delete (-d):"
        printf "  %s\n" "${deletable[@]}"

        echo ""
        echo -n "Delete these branches? [y/N]: "
        read -r confirm < /dev/tty
        if [[ "${confirm}" != [yY] ]]; then
            echo "Aborted."
            return 1
        fi

        git branch -d "${deletable[@]}"
    )
}

# Gitルートディレクトリへ移動
function git-root() {
    if ( inside-git-repository ); then
        local root
        root=$(git rev-parse --show-toplevel 2>/dev/null) || return 1
        cd -- "$root"
    else
        echo "Not a git repository"
        return 1
    fi
}
zle -N git-root
bindkey '^p' git-root

# pecoでgit add（空白・特殊文字、rename行に対応）
function peco-git-add() {
    (
        git-root
        # rename行（old -> new）は末尾のファイル名のみ抽出
        git status -uall --porcelain | sed 's/^.. //' | sed 's/.* -> //' | peco --prompt 'GIT ADD >' | while IFS= read -r f; do
            echo "Added: $f"
            git add -- "$f"
        done
    )
}
alias ga='peco-git-add'

# pecoでGit diffビューア
function peco-difit() {
    local log
    log=$(git log --oneline --decorate)
    if [ -n "$(git status --porcelain)" ]; then
        log=$'.       Uncommitted changes\n'"$log"
    fi

    local selected
    selected=$(printf "%s\n" "$log" | peco --prompt 'COMMIT >')
    local selected_commit
    selected_commit=$(printf "%s\n" "$selected" | head -n 2 | awk '{print $1}')
    local difit_args=($(printf "%s\n" "$selected_commit" | tr '\n' ' '))
    if [[ -n "${selected_commit}" ]]; then
        printf "%s\n" "$selected"
        npx difit --port 1111 "${difit_args[@]}"
    fi
}
alias pifit='peco-difit'

# pecoでブランチを選択して削除
function peco-delete-branch() {
    inside-git-repository || return

    # * と + がついていないブランチをフィルタリング
    # git branch の出力形式: "  branch-name" or "* current" or "+ worktree"
    local -a branches=($(git branch | grep -v '^[*+]' | sed 's/^  //' | peco --prompt 'DELETE BRANCH >'))

    if [[ ${#branches[@]} -eq 0 ]]; then
        return
    fi

    # 確認プロンプト
    echo "The following branches will be deleted:"
    for branch in "${branches[@]}"; do
        echo "  - ${branch}"
    done
    echo -n "Are you sure? [y/N] "
    read -r confirm < /dev/tty
    if [[ "${confirm}" != [yY] ]]; then
        echo "Cancelled" >&2
        return
    fi

    # 削除実行
    for branch in "${branches[@]}"; do
        git branch -D "${branch}"
    done
}
