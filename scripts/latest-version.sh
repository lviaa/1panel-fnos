#!/usr/bin/env bash
set -Eeuo pipefail

channel="${1:-stable}"
resource_base="${PANEL_RESOURCE_BASE:-https://resource.fit2cloud.com/1panel/package/v2}"

case "${channel}" in
    stable|dev) ;;
    *) printf 'Unsupported channel: %s\n' "${channel}" >&2; exit 1 ;;
esac

version="$(curl --fail --silent --show-error --location \
    "${resource_base}/${channel}/latest")"
version="${version//$'\r'/}"
version="${version//$'\n'/}"

[[ "${version}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] \
    || { printf 'Unexpected upstream version: %s\n' "${version}" >&2; exit 1; }

printf '%s\n' "${version}"
