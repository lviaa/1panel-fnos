#!/usr/bin/env bash
set -Eeuo pipefail

runtime_dir="/run/1panel-container"
agent_pid_file="${runtime_dir}/agent.pid"
core_pid_file="${runtime_dir}/core.pid"
socket_path="/etc/1panel/agent.sock"
panel_port="${PANEL_PORT:-18080}"

check_pid_file() {
    local pid_file="$1"
    local pid

    [[ -s "${pid_file}" ]] || return 1
    pid="$(<"${pid_file}")"
    [[ "${pid}" =~ ^[0-9]+$ ]] || return 1
    kill -0 "${pid}" 2>/dev/null
}

check_pid_file "${agent_pid_file}"
check_pid_file "${core_pid_file}"
[[ -S "${socket_path}" ]]
[[ "${panel_port}" =~ ^[0-9]+$ ]]

timeout 3 bash -c "exec 3<>/dev/tcp/127.0.0.1/${panel_port}"
