#!/usr/bin/env bash
set -euo pipefail

function __setup_doctor_escape_json() {
    local value="$1"
    local escaped
    escaped="$(printf '%s' "$value" | sed 's/\\/\\\\/g; s/"/\\"/g')"
    escaped="${escaped//$'\n'/\\n}"
    escaped="${escaped//$'\r'/\\r}"
    escaped="${escaped//$'\t'/\\t}"
    printf '%s' "$escaped"
}

function __setup_doctor_command_path() {
    local command_name="$1"
    type -P "$command_name" 2>/dev/null || true
}

function __setup_doctor_command_status() {
    local command_name="$1"
    local command_path
    command_path="$(__setup_doctor_command_path "$command_name")"

    if [[ -n "$command_path" ]]; then
        printf '  - %s: ok (%s)\n' "$command_name" "$command_path"
    else
        printf '  - %s: missing\n' "$command_name"
    fi
}

function __setup_doctor_local_secret_paths() {
    local config_home="${XDG_CONFIG_HOME:-${HOME}/.config}"
    local cache_home="${XDG_CACHE_HOME:-${HOME}/.cache}"

    printf '%s\n' \
        "${HOME}/.zshenv.local" \
        "${HOME}/.zshrc.local" \
        "${config_home}/wt/include" \
        "${config_home}/gitleaks/gitleaks.local.toml" \
        "${cache_home}/dotfiles/npm-token"
}

function __setup_doctor_file_mode() {
    local file_path="$1"

    stat -c '%a' "$file_path" 2>/dev/null || stat -f '%Lp' "$file_path" 2>/dev/null || true
}

function __setup_doctor_local_secret_secure() {
    local file_path="$1"
    local mode="$2"
    local mode_value

    if [[ ! -e "$file_path" || ! -f "$file_path" || -L "$file_path" || ! "$mode" =~ ^[0-7]+$ ]]; then
        printf 'null\n'
        return 0
    fi

    mode_value=$((8#$mode))
    if ((mode_value & 077)); then
        printf 'false\n'
    else
        printf 'true\n'
    fi
}

function __setup_doctor_local_secret_status() {
    local file_path="$1"
    local exists="missing"
    local mode=""
    local secure="null"

    if [[ -e "$file_path" ]]; then
        exists="exists"
        mode="$(__setup_doctor_file_mode "$file_path")"
        secure="$(__setup_doctor_local_secret_secure "$file_path" "$mode")"
    fi

    if [[ "$secure" = "true" ]]; then
        printf '  - %s: ok (mode %s)\n' "$file_path" "$mode"
    elif [[ "$secure" = "false" ]]; then
        printf '  - %s: warn (mode %s; expected 600 or stricter)\n' "$file_path" "$mode"
    elif [[ "$exists" = "exists" ]]; then
        printf '  - %s: warn (not a regular file or mode unavailable)\n' "$file_path"
    else
        printf '  - %s: missing\n' "$file_path"
    fi
}

function __setup_doctor_package_files_json() {
    local os_name="$1"
    local profile_name="$2"
    local package_file="" package_exists package_path_json
    local package_files_json="" package_separator=""
    local package_files_output

    package_files_output="$(setup_list_package_files "$os_name" "$profile_name" 2>/dev/null || true)"
    while IFS= read -r package_file; do
        [[ -n "$package_file" ]] || continue
        package_exists="false"
        if [[ -f "$package_file" ]]; then
            package_exists="true"
        fi
        package_path_json="\"$(__setup_doctor_escape_json "$package_file")\""
        package_files_json="${package_files_json}${package_separator}{\"path\":${package_path_json},\"exists\":${package_exists}}"
        package_separator=","
    done <<<"$package_files_output"

    printf '%s' "$package_files_json"
}

function __setup_doctor_commands_json() {
    local command_name command_path command_status path_json
    local commands_json="" separator=""
    local command_names=(git curl zsh jq shellcheck shfmt brew)

    for command_name in "${command_names[@]}"; do
        command_path="$(__setup_doctor_command_path "$command_name")"
        command_status="missing"
        path_json="null"

        if [[ -n "$command_path" ]]; then
            command_status="ok"
            path_json="\"$(__setup_doctor_escape_json "$command_path")\""
        fi

        commands_json="${commands_json}${separator}{\"name\":\"${command_name}\",\"status\":\"${command_status}\",\"path\":${path_json}}"
        separator=","
    done

    printf '%s' "$commands_json"
}

function __setup_doctor_local_secret_files_json() {
    local file_path exists mode mode_json secure path_json
    local files_json="" separator=""

    while IFS= read -r file_path; do
        [[ -n "$file_path" ]] || continue
        exists="false"
        mode=""
        mode_json="null"
        secure="null"

        if [[ -e "$file_path" ]]; then
            exists="true"
            mode="$(__setup_doctor_file_mode "$file_path")"
            secure="$(__setup_doctor_local_secret_secure "$file_path" "$mode")"
            if [[ -n "$mode" ]]; then
                mode_json="\"$(__setup_doctor_escape_json "$mode")\""
            fi
        fi

        path_json="\"$(__setup_doctor_escape_json "$file_path")\""
        files_json="${files_json}${separator}{\"path\":${path_json},\"exists\":${exists},\"mode\":${mode_json},\"secure\":${secure}}"
        separator=","
    done < <(__setup_doctor_local_secret_paths)

    printf '%s' "$files_json"
}

function __setup_doctor_print_text() {
    local os_name="$1"
    local profile_name="${SETUP_PROFILE:-full}"
    local package_file=""
    local package_count
    local package_files_output
    local package_files=()
    local local_secret_file

    package_files_output="$(setup_list_package_files "$os_name" "$profile_name" 2>/dev/null || true)"
    while IFS= read -r package_file; do
        [[ -n "$package_file" ]] || continue
        package_files+=("$package_file")
    done <<<"$package_files_output"

    echo "Doctor mode"
    echo "Profile: ${profile_name}"
    echo "Detected OS: ${os_name}"

    if [[ "${#package_files[@]}" -gt 0 ]]; then
        package_count="unavailable"
        if setup_load_packages "$os_name" "$profile_name" >/dev/null 2>&1; then
            package_count="$(setup_load_packages "$os_name" "$profile_name" | wc -l | tr -d '[:space:]')"
        fi

        echo "Package files:"
        for package_file in "${package_files[@]}"; do
            if [[ -f "$package_file" ]]; then
                echo "  - ${package_file} (ok)"
            else
                echo "  - ${package_file} (missing)"
            fi
        done
        echo "Package entries: ${package_count}"
    else
        echo "Package files: unavailable"
        echo "Package entries: unavailable"
    fi

    echo "Required commands:"
    __setup_doctor_command_status git
    __setup_doctor_command_status curl
    __setup_doctor_command_status zsh
    __setup_doctor_command_status jq
    __setup_doctor_command_status shellcheck
    __setup_doctor_command_status shfmt
    __setup_doctor_command_status brew

    echo "Local secret files:"
    while IFS= read -r local_secret_file; do
        [[ -n "$local_secret_file" ]] || continue
        __setup_doctor_local_secret_status "$local_secret_file"
    done < <(__setup_doctor_local_secret_paths)
}

function __setup_doctor_print_json() {
    local os_name="$1"
    local profile_name="${SETUP_PROFILE:-full}"
    local package_files_json commands_json local_secret_files_json
    local escaped_os escaped_profile

    escaped_os="$(__setup_doctor_escape_json "$os_name")"
    escaped_profile="$(__setup_doctor_escape_json "$profile_name")"
    package_files_json="$(__setup_doctor_package_files_json "$os_name" "$profile_name")"
    commands_json="$(__setup_doctor_commands_json)"
    local_secret_files_json="$(__setup_doctor_local_secret_files_json)"
    printf '{"mode":"doctor","os":"%s","profile":"%s","package_files":[%s],"commands":[%s],"local_secret_files":[%s]}\n' \
        "$escaped_os" "$escaped_profile" "$package_files_json" "$commands_json" "$local_secret_files_json"
}

function setup_run_doctor() {
    local os_name="$1"

    if [[ "${SETUP_JSON:-0}" = "1" ]]; then
        __setup_doctor_print_json "$os_name"
        return 0
    fi

    __setup_doctor_print_text "$os_name"
}
