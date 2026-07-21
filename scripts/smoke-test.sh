#!/usr/bin/env bash
set -Eeuo pipefail

image="${1:-1panel-fnos:v2.2.3-dev}"
panel_port="${SMOKE_PORT:-19080}"
container_name="1panel-fnos-smoke-${RANDOM}"
data_root="$(mktemp -d /tmp/1panel-fnos-smoke.XXXXXX)"
data_dir="${data_root}/1panel"
mkdir -p "${data_dir}"

cleanup() {
    docker rm --force "${container_name}" >/dev/null 2>&1 || true
    docker run --rm --entrypoint sh \
        --volume "${data_dir}:/cleanup" \
        "${image}" -c 'rm -rf /cleanup/* /cleanup/.[!.]* /cleanup/..?*' \
        >/dev/null 2>&1 || true
    rmdir "${data_dir}" >/dev/null 2>&1 || true
    rmdir "${data_root}" >/dev/null 2>&1 || true
}
trap cleanup EXIT

wait_until_healthy() {
    local deadline=$((SECONDS + 180))
    local state

    while (( SECONDS < deadline )); do
        state="$(docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "${container_name}")"
        case "${state}" in
            healthy)
                return 0
                ;;
            unhealthy|exited|dead)
                docker logs "${container_name}"
                printf 'Smoke test failed; container state is %s\n' "${state}" >&2
                return 1
                ;;
        esac
        sleep 3
    done

    docker logs "${container_name}"
    printf 'Smoke test timed out after 180 seconds\n' >&2
    return 1
}

docker run --detach \
    --name "${container_name}" \
    --privileged \
    --network host \
    --pid host \
    --ulimit nofile=1048576:1048576 \
    --env PANEL_DATA_DIR="${data_dir}" \
    --env PANEL_PORT="${panel_port}" \
    --env PANEL_ENTRANCE=ciEntrance \
    --env PANEL_USERNAME=ciAdmin \
    --env PANEL_PASSWORD='CiOnly_123456' \
    --volume /var/run/docker.sock:/var/run/docker.sock \
    --volume "${data_dir}:${data_dir}" \
    "${image}" >/dev/null

wait_until_healthy
first_version="$(docker exec "${container_name}" 1panel version)"
docker exec "${container_name}" test -s "${data_dir}/db/core.db"
docker exec "${container_name}" curl --fail --silent --show-error --max-time 10 \
    "http://127.0.0.1:${panel_port}/ciEntrance/" >/dev/null

docker restart "${container_name}" >/dev/null
wait_until_healthy
second_version="$(docker exec "${container_name}" 1panel version)"
[[ "${first_version}" == "${second_version}" ]] \
    || { printf 'Version changed after restart\n' >&2; exit 1; }

printf '%s\n' "${second_version}"
printf 'Smoke and persistence restart tests passed for %s\n' "${image}"
