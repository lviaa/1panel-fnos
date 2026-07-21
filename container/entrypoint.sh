#!/usr/bin/env bash
set -Eeuo pipefail

umask 077

readonly dist_dir="/opt/1panel-dist"
readonly runtime_dir="/run/1panel-container"
readonly agent_socket="/etc/1panel/agent.sock"

agent_pid=""
core_pid=""
shutting_down=false

log() {
    printf '[1panel-container] %s\n' "$*"
}

fatal() {
    printf '[1panel-container] ERROR: %s\n' "$*" >&2
    exit 1
}

read_secret() {
    local variable_name="$1"
    local file_variable_name="${variable_name}_FILE"
    local value="${!variable_name:-}"
    local file_path="${!file_variable_name:-}"

    if [[ -n "${value}" && -n "${file_path}" ]]; then
        fatal "Set only ${variable_name} or ${file_variable_name}, not both"
    fi
    if [[ -n "${file_path}" ]]; then
        [[ -r "${file_path}" ]] || fatal "Cannot read ${file_variable_name}: ${file_path}"
        value="$(<"${file_path}")"
    fi
    printf '%s' "${value}"
}

validate_simple_name() {
    local label="$1"
    local value="$2"
    printf '%s' "${value}" | grep -Eq '^[A-Za-z0-9_]{3,30}$' \
        || fatal "${label} must contain 3-30 letters, numbers, or underscores"
}

resolve_data_paths() {
    local derived_install_dir

    if [[ -n "${PANEL_DATA_DIR:-}" ]]; then
        PANEL_DATA_DIR="${PANEL_DATA_DIR%/}"
        [[ "${PANEL_DATA_DIR}" == */1panel ]] \
            || fatal "PANEL_DATA_DIR must end with /1panel"
        derived_install_dir="${PANEL_DATA_DIR%/1panel}"
        if [[ -n "${PANEL_INSTALL_DIR:-}" && "${PANEL_INSTALL_DIR%/}" != "${derived_install_dir}" ]]; then
            fatal "PANEL_INSTALL_DIR must be the parent of PANEL_DATA_DIR"
        fi
        PANEL_INSTALL_DIR="${derived_install_dir}"
    else
        PANEL_INSTALL_DIR="${PANEL_INSTALL_DIR:-/opt}"
        PANEL_INSTALL_DIR="${PANEL_INSTALL_DIR%/}"
        PANEL_DATA_DIR="${PANEL_INSTALL_DIR}/1panel"
    fi

    export PANEL_DATA_DIR PANEL_INSTALL_DIR
}

validate_configuration() {
    [[ "${PANEL_DATA_DIR}" == /* ]] || fatal "PANEL_DATA_DIR must be an absolute path"
    printf '%s' "${PANEL_DATA_DIR}" | grep -Eq '^/[A-Za-z0-9._/-]+$' \
        || fatal "PANEL_DATA_DIR contains unsupported characters"
    [[ "${PANEL_INSTALL_DIR}" == /* ]] || fatal "PANEL_INSTALL_DIR must be an absolute path"
    printf '%s' "${PANEL_INSTALL_DIR}" | grep -Eq '^/[A-Za-z0-9._/-]+$' \
        || fatal "PANEL_INSTALL_DIR contains unsupported characters"
    [[ "${PANEL_INSTALL_DIR}" != "/" ]] || fatal "PANEL_INSTALL_DIR must not be /"

    [[ "${PANEL_PORT}" =~ ^[0-9]+$ ]] || fatal "PANEL_PORT must be numeric"
    (( PANEL_PORT >= 1 && PANEL_PORT <= 65535 )) || fatal "PANEL_PORT must be between 1 and 65535"

    validate_simple_name "PANEL_ENTRANCE" "${PANEL_ENTRANCE}"
    validate_simple_name "PANEL_USERNAME" "${PANEL_USERNAME}"
    [[ "${PANEL_LANGUAGE}" =~ ^(zh|en|fa|pt-BR|ru)$ ]] \
        || fatal "Unsupported PANEL_LANGUAGE: ${PANEL_LANGUAGE}"
    [[ "${PANEL_EDITION}" =~ ^(cn|intl)$ ]] \
        || fatal "Unsupported PANEL_EDITION: ${PANEL_EDITION}"

    [[ -x "${dist_dir}/1panel-core" ]] || fatal "Missing 1panel-core in image"
    [[ -x "${dist_dir}/1panel-agent" ]] || fatal "Missing 1panel-agent in image"
    [[ -f "${dist_dir}/1pctl" ]] || fatal "Missing 1pctl in image"

    if [[ "${PANEL_REQUIRE_DOCKER_SOCKET}" == "true" ]]; then
        [[ -S /var/run/docker.sock ]] || fatal "Docker socket is not mounted at /var/run/docker.sock"
    elif [[ "${PANEL_REQUIRE_DOCKER_SOCKET}" != "false" ]]; then
        fatal "PANEL_REQUIRE_DOCKER_SOCKET must be true or false"
    fi
}

escape_sed_replacement() {
    printf '%s' "$1" | sed -e 's/[\\&|]/\\&/g'
}

replace_assignment() {
    local file="$1"
    local key="$2"
    local value
    value="$(escape_sed_replacement "$3")"

    if grep -q "^${key}=" "${file}"; then
        sed -i "s|^${key}=.*|${key}=${value}|" "${file}"
    else
        printf '%s=%s\n' "${key}" "$3" >> "${file}"
    fi
}

install_runtime_files() {
    local database_path="${PANEL_DATA_DIR}/db/core.db"
    local panel_password
    local first_boot=true

    [[ -f "${database_path}" ]] && first_boot=false
    panel_password="$(read_secret PANEL_PASSWORD)"

    if [[ "${first_boot}" == "true" ]]; then
        [[ -n "${panel_password}" ]] \
            || fatal "PANEL_PASSWORD or PANEL_PASSWORD_FILE is required on first boot"
        printf '%s' "${panel_password}" | grep -Eq '^[A-Za-z0-9_!@#$%*,.?]{8,30}$' \
            || fatal "PANEL_PASSWORD must be 8-30 supported characters"
    elif [[ -z "${panel_password}" ]]; then
        panel_password='**********'
    fi

    install -d -m 0755 \
        "${PANEL_INSTALL_DIR}" \
        "${PANEL_DATA_DIR}" \
        "${PANEL_DATA_DIR}/geo" \
        "${PANEL_DATA_DIR}/resource" \
        "${PANEL_DATA_DIR}/tmp" \
        /etc/1panel \
        /usr/local/bin \
        /usr/local/bin/lang \
        "${runtime_dir}"

    install -m 0755 "${dist_dir}/1panel-core" /usr/local/bin/1panel-core
    install -m 0755 "${dist_dir}/1panel-agent" /usr/local/bin/1panel-agent
    install -m 0755 "${dist_dir}/1pctl" /usr/local/bin/1pctl
    ln -sfn /usr/local/bin/1panel-core /usr/bin/1panel
    ln -sfn /usr/local/bin/1panel-core /usr/bin/1panel-core
    ln -sfn /usr/local/bin/1panel-agent /usr/bin/1panel-agent
    ln -sfn /usr/local/bin/1pctl /usr/bin/1pctl

    replace_assignment /usr/local/bin/1pctl BASE_DIR "${PANEL_INSTALL_DIR}"
    replace_assignment /usr/local/bin/1pctl ORIGINAL_PORT "${PANEL_PORT}"
    replace_assignment /usr/local/bin/1pctl ORIGINAL_VERSION "${PANEL_VERSION}"
    replace_assignment /usr/local/bin/1pctl ORIGINAL_ENTRANCE "${PANEL_ENTRANCE}"
    replace_assignment /usr/local/bin/1pctl ORIGINAL_USERNAME "${PANEL_USERNAME}"
    replace_assignment /usr/local/bin/1pctl ORIGINAL_PASSWORD "${panel_password}"
    replace_assignment /usr/local/bin/1pctl LANGUAGE "${PANEL_LANGUAGE}"
    replace_assignment /usr/local/bin/1pctl PANEL_EDITION "${PANEL_EDITION}"

    if [[ "${first_boot}" == "false" ]]; then
        replace_assignment /usr/local/bin/1pctl CHANGE_USER_INFO use_existing
    fi

    install -m 0644 "${dist_dir}/GeoIP.mmdb" "${PANEL_DATA_DIR}/geo/GeoIP.mmdb"
    cp -a "${dist_dir}/lang/." /usr/local/bin/lang/
    rm -rf "${PANEL_DATA_DIR}/resource/initscript"
    cp -a "${dist_dir}/initscript" "${PANEL_DATA_DIR}/resource/initscript"

    if [[ ! -s "${PANEL_DATA_DIR}/tmp/.secret" ]]; then
        od -An -N32 -tx1 /dev/urandom | tr -d ' \n' \
            > "${PANEL_DATA_DIR}/tmp/.secret"
        chmod 0600 "${PANEL_DATA_DIR}/tmp/.secret"
    fi

    printf '%s\n' "${PANEL_VERSION}" > "${PANEL_DATA_DIR}/.container-image-version"
}

wait_for_agent_socket() {
    local timeout_seconds="${PANEL_AGENT_SOCKET_TIMEOUT}"
    local deadline=$((SECONDS + timeout_seconds))

    while (( SECONDS < deadline )); do
        if [[ -z "${agent_pid}" ]] || ! kill -0 "${agent_pid}" 2>/dev/null; then
            fatal "1panel-agent exited before creating ${agent_socket}"
        fi
        [[ -S "${agent_socket}" ]] && return 0
        sleep 1
    done
    fatal "Timed out waiting for ${agent_socket} after ${timeout_seconds}s"
}

wait_for_core_port() {
    local timeout_seconds="${PANEL_CORE_START_TIMEOUT}"
    local deadline=$((SECONDS + timeout_seconds))

    while (( SECONDS < deadline )); do
        if [[ -z "${core_pid}" ]] || ! kill -0 "${core_pid}" 2>/dev/null; then
            fatal "1panel-core exited before opening port ${PANEL_PORT}"
        fi
        if timeout 1 bash -c "exec 3<>/dev/tcp/127.0.0.1/${PANEL_PORT}" 2>/dev/null; then
            return 0
        fi
        sleep 1
    done
    fatal "Timed out waiting for 1panel-core port ${PANEL_PORT} after ${timeout_seconds}s"
}

stop_processes() {
    local pid
    local deadline

    [[ "${shutting_down}" == "false" ]] || return 0
    shutting_down=true
    log "Stopping 1Panel processes"

    for pid in "${core_pid}" "${agent_pid}"; do
        if [[ -n "${pid}" ]] && kill -0 "${pid}" 2>/dev/null; then
            kill -TERM "${pid}" 2>/dev/null || true
        fi
    done

    deadline=$((SECONDS + 30))
    while (( SECONDS < deadline )); do
        local alive=false
        for pid in "${core_pid}" "${agent_pid}"; do
            if [[ -n "${pid}" ]] && kill -0 "${pid}" 2>/dev/null; then
                alive=true
            fi
        done
        [[ "${alive}" == "false" ]] && break
        sleep 1
    done

    for pid in "${core_pid}" "${agent_pid}"; do
        if [[ -n "${pid}" ]] && kill -0 "${pid}" 2>/dev/null; then
            kill -KILL "${pid}" 2>/dev/null || true
        fi
    done
    wait "${core_pid}" 2>/dev/null || true
    wait "${agent_pid}" 2>/dev/null || true
}

serve() {
    trap stop_processes EXIT
    trap 'exit 143' TERM INT QUIT

    resolve_data_paths
    validate_configuration
    install_runtime_files

    rm -f "${agent_socket}"
    log "Starting 1Panel ${PANEL_VERSION} core on port ${PANEL_PORT}"
    /usr/local/bin/1panel-core &
    core_pid=$!
    printf '%s\n' "${core_pid}" > "${runtime_dir}/core.pid"
    wait_for_core_port

    log "Starting 1Panel ${PANEL_VERSION} agent"
    /usr/local/bin/1panel-agent &
    agent_pid=$!
    printf '%s\n' "${agent_pid}" > "${runtime_dir}/agent.pid"
    wait_for_agent_socket

    replace_assignment /usr/local/bin/1pctl ORIGINAL_PASSWORD '**********'
    log "1Panel is ready: http://<fnos-address>:${PANEL_PORT}/${PANEL_ENTRANCE}"

    set +e
    wait -n "${agent_pid}" "${core_pid}"
    local exit_code=$?
    set -e
    log "A 1Panel process exited with status ${exit_code}"
    exit "${exit_code}"
}

case "${1:-serve}" in
    serve)
        shift || true
        serve "$@"
        ;;
    check-config)
        PANEL_REQUIRE_DOCKER_SOCKET=false
        resolve_data_paths
        validate_configuration
        log "Configuration is valid"
        ;;
    *)
        exec "$@"
        ;;
esac
