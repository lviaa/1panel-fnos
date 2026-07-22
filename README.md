# 1Panel for fnOS

[English](README.md) | [简体中文](README.zh-CN.md)

Unofficial 1Panel V2 container packaging for fnOS. The primary deployment is a
small Docker Compose project. It can optionally be exposed as an fnOS app by
WatchCow, or packaged as an experimental native `.fpk` managed by App Center.
The image runs the official 1Panel Core and Agent and manages the host's
existing Docker service through `/var/run/docker.sock`.

## What this project provides

- pinned and checksum-verified official 1Panel release binaries;
- public `amd64` and `arm64` images on GHCR;
- a two-file Compose deployment: `compose.yaml` and `.env`;
- one persistent data-directory mount;
- optional WatchCow discovery and an experimental native fnOS `.fpk` package;
- health checks, first-boot initialization and restart-safe persistence.

> This is not an official 1Panel distribution. The container is privileged and
> has host-level Docker access. Review [Known limitations](#known-limitations)
> before deployment.

## Install with Docker Compose on fnOS

### 1. Create the Compose directory

Replace `/path/to/docker` below with the absolute path you use on fnOS:

```bash
mkdir -p /path/to/docker/compose/1panel
cd /path/to/docker/compose/1panel

curl -fsSLO https://raw.githubusercontent.com/lviaa/1panel-fnos/main/compose.yaml
curl -fsSL https://raw.githubusercontent.com/lviaa/1panel-fnos/main/.env.example -o .env
chmod 600 .env
```

The Compose directory contains only:

```text
/path/to/docker/compose/1panel/
├── compose.yaml
└── .env
```

### 2. Edit `.env`

```dotenv
IMAGE_TAG=v2.2.3-r2

PANEL_DATA_DIR=/path/to/docker/data/1panel
PANEL_ENTRANCE=panelv2
PANEL_USERNAME=panel
PANEL_PASSWORD=panel_admin
```

`PANEL_DATA_DIR` must be an absolute path ending in `/1panel`. The entrypoint
derives the official installation base directory from it, so users configure
only one path.

### 3. Create the data directory

```bash
mkdir -p /path/to/docker/data/1panel
```

All persistent state is created below that directory, for example:

```text
/path/to/docker/data/1panel/
├── db/
├── apps/
├── backup/
├── log/
├── geo/
├── resource/
└── tmp/
```

The deployment has one persistent directory bind plus the required Docker
Socket bind:

```text
/path/to/docker/data/1panel -> same absolute path in the container
/var/run/docker.sock        -> /var/run/docker.sock
```

Path identity is required because 1Panel sends application bind-mount paths to
the host Docker daemon.

### 4. Validate and start

```bash
docker compose config --quiet
docker compose pull
docker compose up -d
docker compose ps
docker compose logs --tail 200 1panel
```

Open:

```text
http://FNOS_IP:18080/panelv2
```

### Network model

The management container uses `network_mode: host`. It does not join or create
the bridge network named `1panel-network`.

After the Agent starts, 1Panel creates `1panel-network` for applications it
manages. The host network and the application bridge network coexist without a
name or address conflict. Declaring `1panel-network` as an external dependency
of the management container would create a bootstrap dependency and is not
supported by this project.

## Integrate with fnOS through WatchCow

The Compose labels register the running container as `1Panel 2`. WatchCow reads
the configured service port and security entrance from `.env`, and fetches the
1Panel favicon from `http://127.0.0.1:<PANEL_PORT>/public/favicon.png`. No extra
fnOS application wrapper or placeholder container is required.

WatchCow only discovers the existing container and creates an application
entry. It does not own installation, upgrades or removal, and it is not a
native fnOS application package.

## Install as a native fnOS application

`packaging/fnos/onepanel-v2` contains an experimental `.fpk` source tree based
on the fnOS Docker application layout. It includes an installation wizard,
Docker project, desktop entry, upgrade checks and an uninstall data-retention
choice. App Center owns this mode, so it does not use WatchCow and must not be
deployed alongside the manual Compose project. The package version and image
revision are both `2.2.3-r2`.

No prebuilt `.fpk` is currently published. Install the official `fnpack` 1.2.3
tool and build the package from the repository root:

```bash
fnpack build --directory packaging/fnos/onepanel-v2
```

Use the local or manual installation entry in fnOS App Center to upload the
generated `onepanel-v2.fpk`, then choose the administrator username and password
in the installation wizard. The package fixes the service port at `18080` and
the security entrance at `panelv2`. If retained data from an earlier
installation is detected, the existing database credentials remain effective;
the wizard does not reset them.

The native package stores data under fnOS-managed `TRIM_PKGVAR`, not the manual
Compose data path. It passes package-build, static and local lifecycle-hook
validation but has not completed full lifecycle validation on a real fnOS
device, so it remains experimental. See
[Native fnOS application](docs/FNOS_APP.md) for details.

## Upgrade and uninstall

### Upgrade the Compose deployment

Back up the complete `PANEL_DATA_DIR`, then update `IMAGE_TAG` in `.env`:

```bash
docker compose pull
docker compose up -d
docker compose ps
```

Use immutable revision tags such as `v2.2.3-r2`. Do not use 1Panel's in-panel
self-updater; the image owns the binary version while `PANEL_DATA_DIR` owns the
state.

After the first successful boot, the existing database owns
`PANEL_ENTRANCE`, `PANEL_USERNAME` and `PANEL_PASSWORD`. Change them in 1Panel
first, then synchronize `.env` and recreate the container so the WatchCow entry
remains accurate.

### Upgrade the native application

Back up the application data, update the image tag and `manifest` version in
the package source, rebuild the `.fpk`, and upgrade it through fnOS App Center.
The upgrade hooks verify that the existing data directory and initialization
configuration are present and preserve both. Native package upgrades have not
yet completed on-device validation, so retain the previous package and data
backup for rollback.

### Uninstall

For Compose, this command removes the container and Compose-owned resources but
retains `PANEL_DATA_DIR`:

```bash
docker compose down
```

Remove the Compose directory and `.env` only after they are no longer needed.
Delete the exact `PANEL_DATA_DIR` only after making a backup and deciding that
the persistent data is no longer required.

When uninstalling the native `.fpk`, App Center asks whether to keep or
permanently delete `TRIM_PKGVAR/1panel`; keeping data is the default. The delete
hook rejects unsafe paths and removes only that package-owned child directory.
Back up the data first because the complete App Center removal flow still
requires on-device validation.

## Useful commands

```bash
docker inspect --format '{{.State.Health.Status}}' 1panel-v2
docker exec 1panel-v2 1panel version
docker exec 1panel-v2 1pctl user-info
docker exec 1panel-v2 docker version
docker compose logs -f 1panel
```

## Docker Desktop validation

Docker Desktop runs containers inside a Linux VM. Use the included local
network override when validating from Windows:

```bash
docker compose -f compose.yaml -f compose.local.yaml up -d
```

Do not use `compose.local.yaml` on fnOS.

## Build and test

```bash
docker buildx build \
  --load \
  --platform linux/amd64 \
  --build-arg PANEL_VERSION=v2.2.3 \
  --tag 1panel-fnos:v2.2.3-dev .

bash scripts/validate.sh
bash scripts/smoke-test.sh 1panel-fnos:v2.2.3-dev
```

See [Publishing](docs/PUBLISHING.md) for the multi-architecture GHCR workflow.

## Configuration

| Variable | Default | Purpose |
| --- | --- | --- |
| `PANEL_DATA_DIR` | `/opt/1panel` | The single persistent directory; must end in `/1panel` |
| `PANEL_PORT` | `18080` | Host-network panel port |
| `PANEL_ENTRANCE` | `panelv2` | Initial security entrance |
| `PANEL_USERNAME` | `panel` | Initial administrator name |
| `PANEL_PASSWORD` | none | Initial password; the example `.env` uses `panel_admin` |
| `PANEL_LANGUAGE` | `zh` | `zh`, `en`, `fa`, `pt-BR` or `ru` |
| `PANEL_EDITION` | `cn` | `cn` or `intl` resource edition |
| `PANEL_AGENT_SOCKET_TIMEOUT` | `90` | Agent startup timeout in seconds |
| `PANEL_CORE_START_TIMEOUT` | `120` | Core startup timeout in seconds |

For direct `docker run` compatibility, the entrypoint still accepts the legacy
`PANEL_INSTALL_DIR`; it derives `PANEL_DATA_DIR` as `<install-dir>/1panel`.

## Known limitations

- Host package management, `systemd`, host reboot and some firewall/toolbox
  operations are not equivalent to a native 1Panel installation.
- File management sees explicitly mounted paths, not the complete fnOS root.
- The Docker Socket, host network, host PID namespace and privileged mode give
  this container host-level control.
- The image is not supported by the 1Panel maintainers.

See [Architecture](docs/ARCHITECTURE.md),
[Native fnOS application compatibility](docs/FNOS_APP.md),
[Security](SECURITY.md), and [Third-party notices](THIRD_PARTY_NOTICES.md).

## License

1Panel and this packaging are distributed under GPL-3.0.
