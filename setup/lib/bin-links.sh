#!/usr/bin/env bash
set -euo pipefail

function setup_bin_links() {
    local source_file link_target existing_target backup_path legacy_name
    local legacy_bin_names=(tmux-alert-notify wt-new wt-open wt-list wt-remove wt-prune wt-doctor)

    mkdir -p "${HOME}/.local/bin"

    for legacy_name in "${legacy_bin_names[@]}"; do
        link_target="${HOME}/.local/bin/${legacy_name}"
        if [[ -L "$link_target" ]]; then
            existing_target="$(readlink "$link_target")"
            if [[ "$existing_target" = "${DOTFILES_DIR}/bin/${legacy_name}" ]]; then
                rm "$link_target"
                log_info "symbolic link: removed legacy ${link_target}"
            fi
        fi
    done

    for source_file in "${DOTFILES_DIR}"/bin/*; do
        [[ -f "$source_file" ]] || continue
        [[ -x "$source_file" ]] || continue

        link_target="${HOME}/.local/bin/$(basename "$source_file")"
        if [[ -L "$link_target" ]]; then
            existing_target="$(readlink "$link_target")"
            if [[ "$existing_target" = "$source_file" ]]; then
                log_info "symbolic link: already exists"
                continue
            fi
        fi

        if [[ -e "$link_target" || -L "$link_target" ]]; then
            backup_path="${link_target}.backup.$(date +%Y%m%d%H%M%S)"
            log_warn "symbolic link conflict: backing up ${link_target} to ${backup_path}"
            mv "$link_target" "$backup_path"
        fi

        log_action "symbolic link: $source_file => $link_target"
        ln -s "$source_file" "$link_target"
    done
}
