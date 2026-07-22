#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${repo_dir}"

temporary_compose_env=false
fnos_validation_dir=""
cleanup() {
    if [[ "${temporary_compose_env}" == "true" ]]; then
        rm -f .env
    fi
    if [[ -n "${fnos_validation_dir}" ]]; then
        rm -rf "${fnos_validation_dir}"
    fi
}
trap cleanup EXIT

for script in container/*.sh scripts/*.sh; do
    bash -n "${script}"
done

bash scripts/validate-fnos-package.sh

grep -q '^# syntax=docker/dockerfile:' Dockerfile
grep -q '^ARG TARGETARCH$' Dockerfile
grep -q 'sha256sum --check' Dockerfile
grep -q 'HEALTHCHECK' Dockerfile
grep -q 'org.opencontainers.image.source' Dockerfile
grep -q 'watchcow.enable: "true"' compose.yaml
dollar='$'
grep -Fq "watchcow.icon: \"http://127.0.0.1:${dollar}{PANEL_PORT:-18080}/public/favicon.png\"" compose.yaml
grep -Fq 'env_file: .env' compose.yaml
grep -Fq "watchcow.path: \"/${dollar}{PANEL_ENTRANCE:-panelv2}\"" compose.yaml
grep -q '/var/run/docker.sock' compose.yaml
grep -q 'PANEL_DATA_DIR' compose.yaml
if grep -Eq '^[[:space:]]+(ipc|uts): host$' compose.yaml; then
    printf 'compose.yaml still shares an unnecessary host namespace\n' >&2
    exit 1
fi
grep -Eq '^PANEL_ENTRANCE=panelv2[[:space:]]*$' .env.example
grep -Eq '^PANEL_USERNAME=panel[[:space:]]*$' .env.example
grep -Eq '^PANEL_PASSWORD=panel_admin[[:space:]]*$' .env.example
grep -Fq 'PANEL_ENTRANCE=panelv2' Dockerfile
grep -Fq 'PANEL_USERNAME=panel' Dockerfile
grep -Fq '## Integrate with fnOS through WatchCow' README.md
grep -Fq '## 使用 WatchCow 集成为 fnOS 应用' README.zh-CN.md
grep -Fq '## Install as a native fnOS application' README.md
grep -Fq '## 安装为 fnOS 原生应用' README.zh-CN.md
grep -Fq '## Upgrade and uninstall' README.md
grep -Fq '## 升级与卸载' README.zh-CN.md
if grep -q 'panel_password.txt' compose.yaml; then
    printf 'compose.yaml still references the removed password secret\n' >&2
    exit 1
fi
test -f README.zh-CN.md
test -f packaging/fnos/onepanel-v2/ICON.PNG
test -f packaging/fnos/onepanel-v2/ICON_256.PNG
grep -q '^appname=onepanel-v2$' packaging/fnos/onepanel-v2/manifest
test -f packaging/fnos/onepanel-v2/wizard/uninstall
grep -q '"docker-project"' packaging/fnos/onepanel-v2/config/resource
grep -Fq "${dollar}{TRIM_PKGVAR}/1panel" \
    packaging/fnos/onepanel-v2/app/docker/docker-compose.yaml
grep -Fq 'PANEL_ENTRANCE: panelv2' \
    packaging/fnos/onepanel-v2/app/docker/docker-compose.yaml
grep -Fq '"url": "/panelv2"' packaging/fnos/onepanel-v2/app/ui/config

if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
    if [[ ! -e .env ]]; then
        cp .env.example .env
        temporary_compose_env=true
    fi
    PANEL_DATA_DIR=/tmp/1panel-validation/1panel \
    docker compose --env-file .env.example config --quiet

    fnos_validation_dir="$(mktemp -d)"
    printf '%s\n' \
        "PANEL_USERNAME=validationAdmin" \
        "PANEL_PASSWORD=Validation_Pass_123" \
        > "${fnos_validation_dir}/panel.env"
    TRIM_PKGETC="${fnos_validation_dir}" \
    TRIM_PKGVAR="${fnos_validation_dir}/var" \
    TRIM_SERVICE_PORT=18080 \
    docker compose \
        --file packaging/fnos/onepanel-v2/app/docker/docker-compose.yaml \
        config --quiet
else
    printf 'docker compose unavailable; skipped Compose rendering\n' >&2
fi

printf 'Static validation passed\n'
