#!/usr/bin/env bash
set -euo pipefail

function set_config_file_target() {
    local SOURCE DEST DEST_DIR READLINK
    SOURCE="${DOTFILES_DIR}$1"
    DEST="$2"

    # ソースファイルの存在確認
    if [ ! -e "$SOURCE" ]; then
        log_error "Source file not found: $SOURCE"
        return 1
    fi

    # ディレクトリの作成（必要な場合）
    DEST_DIR=$(dirname "$DEST")
    if [ ! -d "$DEST_DIR" ]; then
        mkdir -p "$DEST_DIR" || {
            log_error "Failed to create directory: $DEST_DIR"
            return 1
        }
    fi

    # 宛先がディレクトリの場合はバックアップしてからリンク
    if [[ -d "$DEST" && ! -L "$DEST" ]]; then
        log_warn "Destination is a directory, backing up: $DEST"
        if ! mv "$DEST" "$DEST.backup.$(date +%Y%m%d%H%M%S)"; then
            log_error "Failed to backup directory: $DEST"
            return 1
        fi
    fi

    log_action "symbolic link: $SOURCE => $DEST"
    if test -L "$DEST"; then
        READLINK=$(readlink "$DEST")
        if [ "$READLINK" = "$SOURCE" ]; then
            log_info "symbolic link: already exists"
        else
            log_info "symbolic link: overwrite"
            if ln -nfs "$SOURCE" "$DEST" 2>/dev/null; then
                log_info "symbolic link: done"
            else
                log_error "Failed to create symbolic link"
                return 1
            fi
        fi
    else
        # 宛先が通常ファイルの場合はバックアップしてからリンク
        if [[ -f "$DEST" && ! -L "$DEST" ]]; then
            log_warn "Destination is a regular file, backing up: $DEST"
            if ! mv "$DEST" "$DEST.backup.$(date +%Y%m%d%H%M%S)"; then
                log_error "Failed to backup file: $DEST"
                return 1
            fi
        fi
        if ln -nfs "$SOURCE" "$DEST" 2>/dev/null; then
            log_info "symbolic link: done"
        else
            log_error "Failed to create symbolic link"
            return 1
        fi
    fi
}

function set_config_file() {
    set_config_file_target "$1" "${HOME}$2"
}
