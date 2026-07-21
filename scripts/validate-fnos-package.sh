#!/usr/bin/env bash
set -Eeuo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
package_dir="${repo_dir}/packaging/fnos/onepanel-v2"
validation_dir="$(mktemp -d)"
trap 'rm -rf "${validation_dir}"' EXIT

for script in "${package_dir}"/cmd/*; do
    bash -n "${script}"
done

python3 -m json.tool "${package_dir}/config/privilege" >/dev/null
python3 -m json.tool "${package_dir}/config/resource" >/dev/null
python3 -m json.tool "${package_dir}/app/ui/config" >/dev/null
python3 -m json.tool "${package_dir}/wizard/install" >/dev/null

TRIM_PKGETC="${validation_dir}/etc" \
TRIM_PKGVAR="${validation_dir}/var" \
TRIM_TEMP_LOGFILE="${validation_dir}/error.log" \
wizard_panel_username=validationAdmin \
wizard_panel_password=Validation_Pass_123 \
bash "${package_dir}/cmd/install_init"

test -d "${validation_dir}/var/1panel"
test "$(stat -c '%a' "${validation_dir}/etc/panel.env")" = 600
grep -qx "PANEL_USERNAME='validationAdmin'" "${validation_dir}/etc/panel.env"
grep -qx "PANEL_PASSWORD='Validation_Pass_123'" "${validation_dir}/etc/panel.env"

TRIM_PKGETC="${validation_dir}/etc" \
TRIM_TEMP_LOGFILE="${validation_dir}/error.log" \
bash "${package_dir}/cmd/install_callback"

printf 'fnOS package validation passed\n'
