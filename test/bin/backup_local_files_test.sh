#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT_DIR/bin/backup-local-files"

# shellcheck disable=SC1091
source "$ROOT_DIR/test/lib/assert.sh"

TMP_DIR="$(test_make_temp_dir)"
test_register_temp_cleanup

HOME_DIR="$TMP_DIR/home"
CONFIG_HOME="$TMP_DIR/config"
STATE_HOME="$TMP_DIR/state"
REPO_DIR="$TMP_DIR/repo"
mkdir -p "$HOME_DIR" "$CONFIG_HOME/wt" "$CONFIG_HOME/gitleaks" "$STATE_HOME" "$REPO_DIR"

GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$REPO_DIR" init -q
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$REPO_DIR" config user.name test
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$REPO_DIR" config user.email test@example.com

cat >"$REPO_DIR/.gitignore" <<'GITIGNORE'
.env
.env.*
*.local
.worktreeinclude
global-secrets/*.local
apps/*/.env.local
GITIGNORE
printf 'tracked\n' >"$REPO_DIR/tracked.local"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$REPO_DIR" add .gitignore
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$REPO_DIR" add -f tracked.local
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null git -C "$REPO_DIR" commit -q -m init

printf 'ZSHENV_SECRET=fixture-secret\n' >"$HOME_DIR/.zshenv.local"
printf 'ZSHRC_SECRET=fixture-secret\n' >"$HOME_DIR/.zshrc.local"
printf 'WT_SECRET=fixture-secret\n' >"$CONFIG_HOME/wt/include"
printf 'GITLEAKS_SECRET=fixture-secret\n' >"$CONFIG_HOME/gitleaks/gitleaks.local.toml"
printf 'ENV_SECRET=fixture-secret\n' >"$REPO_DIR/.env.local"
printf 'GLOBAL_SECRET=fixture-secret\n' >"$REPO_DIR/global.local"
printf 'not ignored\n' >"$REPO_DIR/not-ignored.txt"
mkdir -p "$REPO_DIR/global-secrets" "$REPO_DIR/apps/api"
printf 'ALLOW_SECRET=fixture-secret\n' >"$REPO_DIR/global-secrets/tool.local"
printf 'APP_SECRET=fixture-secret\n' >"$REPO_DIR/apps/api/.env.local"
printf 'target-secret\n' >"$TMP_DIR/symlink-target"
ln -s "$TMP_DIR/symlink-target" "$REPO_DIR/link.local"
cat >"$REPO_DIR/.worktreeinclude" <<'INCLUDE'
global-secrets/*.local
apps/*/.env.local
/absolute.local
../outside.local
tracked.local
not-ignored.txt
missing.local
link.local
INCLUDE

run_backup() {
    (
        cd "$REPO_DIR"
        HOME="$HOME_DIR" \
            XDG_CONFIG_HOME="$CONFIG_HOME" \
            XDG_STATE_HOME="$STATE_HOME" \
            GIT_CONFIG_GLOBAL=/dev/null \
            GIT_CONFIG_SYSTEM=/dev/null \
            "$SCRIPT" "$@"
    )
}

default_output="$(run_backup)"
assert_contains "Created:" "$default_output" "default backup should create an archive"
assert_contains "secret-like local files were excluded" "$default_output" "default backup should warn about excluded secrets"
default_archive="$(printf '%s\n' "$default_output" | sed -n 's/^Created: //p')"
assert_file_exists "$default_archive" "default backup archive should exist"

default_list="$(run_backup --list "$default_archive")"
assert_contains "./manifest.tsv" "$default_list" "default archive should contain manifest"
assert_contains "./repo/.worktreeinclude" "$default_list" "default archive should include .worktreeinclude metadata"
assert_not_contains ".zshenv.local" "$default_list" "default archive should not include home secret files"
assert_not_contains ".env.local" "$default_list" "default archive should not include repo env secrets"

default_extract="$TMP_DIR/default-extract"
mkdir -p "$default_extract"
tar -xzf "$default_archive" -C "$default_extract"
assert_file_contains "secret-excluded" "$default_extract/manifest.tsv" "default manifest should record secret exclusions"
assert_file_not_contains "fixture-secret" "$default_extract/manifest.tsv" "manifest should not include secret contents"

include_output="$(run_backup --include-secrets)"
include_archive="$(printf '%s\n' "$include_output" | sed -n 's/^Created: //p')"
assert_file_exists "$include_archive" "include-secrets archive should exist"

second_include_output="$(run_backup --include-secrets)"
second_include_archive="$(printf '%s\n' "$second_include_output" | sed -n 's/^Created: //p')"
assert_file_exists "$second_include_archive" "second include-secrets archive should exist"
if [[ "$second_include_archive" == "$include_archive" ]]; then
    echo "ASSERTION FAILED: repeated backups should not overwrite an existing archive" >&2
    echo "  archive: $include_archive" >&2
    exit 1
fi

mode_value="$(stat -c %a "$include_archive" 2>/dev/null || stat -f %Lp "$include_archive")"
assert_eq "600" "$mode_value" "backup archive should be mode 600"
dir_mode_value="$(stat -c %a "$(dirname "$include_archive")" 2>/dev/null || stat -f %Lp "$(dirname "$include_archive")")"
assert_eq "700" "$dir_mode_value" "backup directory should be mode 700"

include_list="$(run_backup --list "$include_archive")"
assert_contains "./home/.zshenv.local" "$include_list" "include-secrets archive should include .zshenv.local"
assert_contains "./home/.zshrc.local" "$include_list" "include-secrets archive should include .zshrc.local"
assert_contains "./xdg-config/wt/include" "$include_list" "include-secrets archive should include wt include"
assert_contains "./xdg-config/gitleaks/gitleaks.local.toml" "$include_list" "include-secrets archive should include gitleaks local config"
assert_contains "./repo/.env.local" "$include_list" "include-secrets archive should include ignored repo env"
assert_contains "./repo/global.local" "$include_list" "include-secrets archive should include ignored local file"
assert_contains "./repo/global-secrets/tool.local" "$include_list" "include-secrets archive should include allowlisted file"
assert_contains "./repo/apps/api/.env.local" "$include_list" "include-secrets archive should include allowlisted app env"
assert_contains "./repo/link.local" "$include_list" "include-secrets archive should include symlink itself"
assert_not_contains "./repo/tracked.local" "$include_list" "include-secrets archive should exclude tracked files"
assert_not_contains "./repo/not-ignored.txt" "$include_list" "include-secrets archive should exclude non-ignored files"
assert_not_contains "fixture-secret" "$include_list" "archive list should not print secret contents"

include_extract="$TMP_DIR/include-extract"
mkdir -p "$include_extract"
tar -xzf "$include_archive" -C "$include_extract"
assert_file_contains "fixture-secret" "$include_extract/home/.zshenv.local" "include-secrets archive should preserve fixture contents"
assert_symlink_target "$include_extract/repo/link.local" "$TMP_DIR/symlink-target" "backup should preserve symlink without following it"
if [[ -e "$include_extract/tmp" || -e "$include_extract${TMP_DIR}" ]]; then
    echo "ASSERTION FAILED: backup should not include symlink target contents" >&2
    exit 1
fi
assert_file_contains "unsafe-pattern" "$include_extract/manifest.tsv" "manifest should record unsafe allowlist patterns without printing their contents"
assert_file_contains "not-ignored-untracked" "$include_extract/manifest.tsv" "manifest should record excluded tracked or non-ignored files"

dry_run_output="$(run_backup --include-secrets --dry-run)"
assert_contains "Manifest:" "$dry_run_output" "dry-run should print manifest"
assert_contains "include-secrets" "$dry_run_output" "dry-run should show include-secrets status"
assert_not_contains "fixture-secret" "$dry_run_output" "dry-run should not print secret contents"

echo "backup_local_files_test: ok"
