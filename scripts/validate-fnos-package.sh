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
python3 -m json.tool "${package_dir}/wizard/uninstall" >/dev/null
manifest_version="$(sed -n 's/^version=//p' "${package_dir}/manifest")"
test -n "${manifest_version}"
grep -Fq "image: ghcr.io/lviaa/1panel-fnos:v${manifest_version}" \
    "${package_dir}/app/docker/docker-compose.yaml"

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

touch "${validation_dir}/var/1panel/data-marker"
chmod 0644 "${validation_dir}/etc/panel.env"
TRIM_PKGETC="${validation_dir}/etc" \
TRIM_PKGVAR="${validation_dir}/var" \
TRIM_TEMP_LOGFILE="${validation_dir}/error.log" \
bash "${package_dir}/cmd/upgrade_init"
TRIM_PKGETC="${validation_dir}/etc" \
TRIM_PKGVAR="${validation_dir}/var" \
TRIM_TEMP_LOGFILE="${validation_dir}/error.log" \
bash "${package_dir}/cmd/upgrade_callback"
test -f "${validation_dir}/var/1panel/data-marker"
test "$(stat -c '%a' "${validation_dir}/etc/panel.env")" = 600

TRIM_PKGVAR="${validation_dir}/var" \
TRIM_TEMP_LOGFILE="${validation_dir}/error.log" \
wizard_data_action=keep \
bash "${package_dir}/cmd/uninstall_init"
TRIM_PKGVAR="${validation_dir}/var" \
TRIM_TEMP_LOGFILE="${validation_dir}/error.log" \
wizard_data_action=keep \
bash "${package_dir}/cmd/uninstall_callback"
test -f "${validation_dir}/var/1panel/data-marker"

if TRIM_PKGVAR="${validation_dir}/var" \
    TRIM_TEMP_LOGFILE="${validation_dir}/error.log" \
    wizard_data_action=invalid \
    bash "${package_dir}/cmd/uninstall_init"; then
    printf 'uninstall_init accepted an invalid data action\n' >&2
    exit 1
fi
grep -q '请选择保留或删除应用数据' "${validation_dir}/error.log"

if TRIM_PKGVAR=/ \
    TRIM_TEMP_LOGFILE="${validation_dir}/error.log" \
    wizard_data_action=delete \
    bash "${package_dir}/cmd/uninstall_init"; then
    printf 'uninstall_init accepted the filesystem root as a data path\n' >&2
    exit 1
fi
grep -q '应用数据目录不安全' "${validation_dir}/error.log"

touch "${validation_dir}/var/sibling-marker"
TRIM_PKGVAR="${validation_dir}/var" \
TRIM_TEMP_LOGFILE="${validation_dir}/error.log" \
wizard_data_action=delete \
bash "${package_dir}/cmd/uninstall_init"
TRIM_PKGVAR="${validation_dir}/var" \
TRIM_TEMP_LOGFILE="${validation_dir}/error.log" \
wizard_data_action=delete \
bash "${package_dir}/cmd/uninstall_callback"
test ! -e "${validation_dir}/var/1panel"
test -f "${validation_dir}/var/sibling-marker"

mock_bin="${validation_dir}/bin"
mkdir -p "${mock_bin}"
cat > "${mock_bin}/docker" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "${MOCK_DOCKER_STATUS:-running}"
EOF
chmod +x "${mock_bin}/docker"
PATH="${mock_bin}:${PATH}" MOCK_DOCKER_STATUS=running \
    bash "${package_dir}/cmd/main" status
if PATH="${mock_bin}:${PATH}" MOCK_DOCKER_STATUS=exited \
    bash "${package_dir}/cmd/main" status; then
    printf 'cmd/main reported a stopped container as running\n' >&2
    exit 1
else
    test "$?" -eq 3
fi

printf 'fnOS package validation passed\n'
