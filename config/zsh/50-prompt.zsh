#!/usr/bin/env zsh
########################################
# プロンプト設定
########################################
# 依存: 20-colors.zsh (カラー定義のため)

setopt prompt_subst

autoload -Uz add-zsh-hook
autoload -Uz vcs_info
autoload -Uz is-at-least

# プラットフォーム別ユーザー名カラー
if [[ "$(uname)" == "Darwin" ]]; then
  USER_NAME_COLOR="${SOLARIZED_CYAN}"
else
  USER_NAME_COLOR="${SOLARIZED_BLUE}"
fi

# プロンプト定義
PROMPT="${USER_NAME_COLOR}[%1v]${RESET} ${SOLARIZED_GREEN}%~${RESET}
$ "
PROMPT2='> '
SPROMPT='"%r" is correct? ([y]es, [N]o, [a]bort, [e]dit):'

function __dotfiles_prompt_trim_trailing_slash() {
  local target_path="$1"

  if [[ "$target_path" == "/" ]]; then
    print -r -- "/"
    return 0
  fi

  print -r -- "${target_path%/}"
}

function __dotfiles_prompt_worktree_label() {
  local repo_root
  repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" || return 1

  local worktree_base="${WORKTREE_BASE_DIR:-${HOME}/.worktrees}"
  local trimmed_repo_root
  local trimmed_worktree_base
  local relative_path
  local owner
  local repo_name
  local worktree_name

  trimmed_repo_root="$(__dotfiles_prompt_trim_trailing_slash "$repo_root")"
  trimmed_worktree_base="$(__dotfiles_prompt_trim_trailing_slash "$worktree_base")"

  if [[ "$trimmed_worktree_base" != "/" && "$trimmed_repo_root" == "$trimmed_worktree_base"/github.com/* ]]; then
    relative_path="${trimmed_repo_root#"$trimmed_worktree_base"/github.com/}"
    owner="${relative_path%%/*}"
    [[ "$relative_path" != "$owner" ]] || return 1

    relative_path="${relative_path#*/}"
    repo_name="${relative_path%%/*}"
    [[ -n "$repo_name" && "$relative_path" != "$repo_name" ]] || return 1

    worktree_name="${relative_path#*/}"
    [[ -n "$worktree_name" ]] || return 1
    print -r -- "[wt:${repo_name}/${worktree_name}]"
    return 0
  fi

  if [[ "$trimmed_repo_root" == /var/tmp/vibe-kanban/worktrees/* ]]; then
    relative_path="${trimmed_repo_root#/var/tmp/vibe-kanban/worktrees/}"
    worktree_name="${relative_path%%/*}"
    [[ "$relative_path" != "$worktree_name" ]] || return 1

    relative_path="${relative_path#*/}"
    repo_name="${relative_path%%/*}"
    [[ -n "$repo_name" && -n "$worktree_name" ]] || return 1
    print -r -- "[wt:${repo_name}/${worktree_name}]"
    return 0
  fi

  return 1
}

# コマンド実行前のフック
precmd() {
  local worktree_label

  psvar=()

  psvar[1]="$USER"
  vcs_info || true
  if worktree_label="$(__dotfiles_prompt_worktree_label 2>/dev/null)" && [[ -n "$worktree_label" ]]; then
    psvar[2]="$worktree_label"
  elif [[ -n "${vcs_info_msg_0_}" ]]; then
    psvar[2]="${vcs_info_msg_0_}"
  fi
}

# 右プロンプト
RPROMPT="%2(v|${SOLARIZED_YELLOW}%2v${RESET}|)"

# VCS情報設定
# ref: http://mollifier.hatenablog.com/entry/20100906/p1
zstyle ':vcs_info:*' enable git

# Git固有設定
zstyle ':vcs_info:git:*' check-for-changes true
zstyle ':vcs_info:git:*' formats '[%b%c%u]'
zstyle ':vcs_info:git:*' actionformats '[%b|%a%c%u]'
zstyle ':vcs_info:git:*' stagedstr '+'
zstyle ':vcs_info:git:*' unstagedstr '-'
