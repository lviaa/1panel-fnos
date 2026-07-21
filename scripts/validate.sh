#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${repo_dir}"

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
grep -Fq "env_file: ${dollar}{PANEL_ENV_FILE:-.env}" compose.yaml
grep -q '/var/run/docker.sock' compose.yaml
grep -q 'PANEL_DATA_DIR' compose.yaml
grep -Fq 'host.docker.internal:host-gateway' README.md
grep -Fq 'host.docker.internal:host-gateway' README.zh-CN.md
if grep -q 'panel_password.txt' compose.yaml; then
    printf 'compose.yaml still references the removed password secret\n' >&2
    exit 1
fi
test -f README.zh-CN.md
test -f packaging/fnos/onepanel-v2/ICON.PNG
test -f packaging/fnos/onepanel-v2/ICON_256.PNG
grep -q '^appname=onepanel-v2$' packaging/fnos/onepanel-v2/manifest
grep -q '"docker-project"' packaging/fnos/onepanel-v2/config/resource
grep -Fq "${dollar}{TRIM_PKGVAR}/1panel" \
    packaging/fnos/onepanel-v2/app/docker/docker-compose.yaml

if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
    PANEL_ENV_FILE=.env.example \
    PANEL_DATA_DIR=/tmp/1panel-validation/1panel \
    docker compose --env-file .env.example config --quiet

    fnos_validation_dir="$(mktemp -d)"
    trap 'rm -rf "${fnos_validation_dir}"' EXIT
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
