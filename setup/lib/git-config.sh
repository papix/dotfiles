#!/usr/bin/env bash
set -euo pipefail

function is_legacy_post_checkout_hook() {
    local hook_path="$1"
    local link_target=""

    [[ -e "$hook_path" || -L "$hook_path" ]] || return 1

    if [[ -L "$hook_path" ]]; then
        link_target="$(readlink "$hook_path" 2>/dev/null || true)"
        case "$link_target" in
        */config/git/template/hooks/post-checkout)
            return 0
            ;;
        esac
    fi

    [[ -f "$hook_path" ]] || return 1
    grep -F -- '.worktree-sync' "$hook_path" >/dev/null 2>&1 || return 1
    grep -F -- 'git-common-dir' "$hook_path" >/dev/null 2>&1 || return 1
    return 0
}

function cleanup_legacy_post_checkout_hook() {
    local hook_path="$1"

    is_legacy_post_checkout_hook "$hook_path" || return 1
    rm -f "$hook_path"
    log_info "git hooks: Removed legacy post-checkout hook: $hook_path"
}

function cleanup_legacy_git_template_hooks() {
    local config_home legacy_hook
    config_home="$(setup_config_home)"
    legacy_hook="${config_home}/git/template/hooks/post-checkout"

    cleanup_legacy_post_checkout_hook "$legacy_hook" || true
}

function cleanup_legacy_existing_repo_hooks() {
    local repo_root hook_path
    repo_root="${HOME}/.ghq"
    [[ -d "$repo_root" ]] || return 0

    log_info "git hooks: Scanning existing repos for legacy post-checkout hooks"
    while IFS= read -r hook_path; do
        cleanup_legacy_post_checkout_hook "$hook_path" || true
    done < <(find "$repo_root" \( -type f -o -type l \) -path '*/.git/hooks/post-checkout' -print 2>/dev/null)
}

function setup_git_config() {
    local config_home existing_excludes existing_hooks_path existing_template
    local target_excludes target_hooks target_template
    config_home="$(setup_config_home)"

    # Git global hooksPath の dispatcher 設定
    target_hooks="${config_home}/git/hooks"
    mkdir -p "$target_hooks"
    set_config_file_target "/config/git/hooks/pre-commit" "${target_hooks}/pre-commit"
    chmod +x "${target_hooks}/pre-commit"
    set_config_file_target "/config/git/hooks/pre-push" "${target_hooks}/pre-push"
    chmod +x "${target_hooks}/pre-push"
    set_config_file_target "/config/git/hooks/lib/dispatcher.sh" "${target_hooks}/lib/dispatcher.sh"

    existing_hooks_path=$(git config --global --type=path --get core.hooksPath 2>/dev/null || true)
    if [[ -z "$existing_hooks_path" ]]; then
        git config --global core.hooksPath "$target_hooks"
        log_info "git hooks: Global hooksPath configured"
    elif [[ "$existing_hooks_path" != "$target_hooks" ]]; then
        log_warn "core.hooksPath is already set to: $existing_hooks_path"
        git config --global dotfiles.previousHooksPath "$existing_hooks_path"
        log_info "git hooks: Saved previous hooksPath for dispatcher chain: $existing_hooks_path"
        git config --global core.hooksPath "$target_hooks"
        log_info "git hooks: Global hooksPath configured with dotfiles dispatcher: $target_hooks"
    else
        log_info "git hooks: Global hooksPath already configured"
    fi

    git config --global push.default nothing
    log_info "git push: push.default configured as nothing"

    # Git template のフック設定
    mkdir -p "${config_home}/git/template/hooks"
    cleanup_legacy_git_template_hooks
    cleanup_legacy_existing_repo_hooks
    set_config_file_target "/config/git/template/hooks/pre-commit" "${config_home}/git/template/hooks/pre-commit"
    chmod +x "${config_home}/git/template/hooks/pre-commit"
    set_config_file_target "/config/git/template/hooks/pre-push" "${config_home}/git/template/hooks/pre-push"
    chmod +x "${config_home}/git/template/hooks/pre-push"

    # Husky 用の初期化スクリプト
    set_config_file_target "/config/husky/init.sh" "${config_home}/husky/init.sh"

    # init.templateDir の設定
    existing_template=$(git config --global --get init.templateDir 2>/dev/null || true)
    target_template="${config_home}/git/template"

    if [[ -z "$existing_template" ]]; then
        git config --global init.templateDir "$target_template"
        log_info "git hooks: Git template configured for new repositories"
    elif [[ "$existing_template" != "$target_template" ]]; then
        log_warn "init.templateDir is already set to: $existing_template"
        log_warn "Skipping template configuration. To use gitleaks, run:"
        echo "  git config --global init.templateDir '$target_template'"
    else
        log_info "git hooks: Git template already configured"
    fi

    log_info "git hooks: To apply to existing repos, run: git init (in each repo)"

    # グローバルgitignoreの設定
    set_config_file "/config/git/gitignore_global" "/.gitignore_global"
    existing_excludes=$(git config --global --get core.excludesfile 2>/dev/null || true)
    target_excludes="${HOME}/.gitignore_global"

    if [[ -z "$existing_excludes" ]]; then
        git config --global core.excludesfile "$target_excludes"
        log_info "git ignore: Global excludes configured"
    elif [[ "$existing_excludes" != "$target_excludes" ]]; then
        log_warn "core.excludesfile is already set to: $existing_excludes"
        log_warn "Skipping global ignore configuration. To use this repo's file, run:"
        echo "  git config --global core.excludesfile '$target_excludes'"
    else
        log_info "git ignore: Global excludes already configured"
    fi
}
