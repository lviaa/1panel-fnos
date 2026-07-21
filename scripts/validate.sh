#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${repo_dir}"

for script in container/*.sh scripts/*.sh; do
    bash -n "${script}"
done

grep -q '^# syntax=docker/dockerfile:' Dockerfile
grep -q '^ARG TARGETARCH$' Dockerfile
grep -q 'sha256sum --check' Dockerfile
grep -q 'HEALTHCHECK' Dockerfile
grep -q 'org.opencontainers.image.source' Dockerfile
grep -q 'watchcow.enable: "true"' compose.yaml
grep -q '/var/run/docker.sock' compose.yaml

if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
    GHCR_OWNER=validation \
    PANEL_INSTALL_DIR=/tmp/1panel-validation \
    docker compose --env-file .env.example config --quiet
else
    printf 'docker compose unavailable; skipped Compose rendering\n' >&2
fi

printf 'Static validation passed\n'
