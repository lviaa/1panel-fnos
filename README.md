# 1Panel for fnOS

[English](README.md) | [简体中文](README.zh-CN.md)

Unofficial, reproducible container packaging for 1Panel V2 on fnOS. The image
runs the official 1Panel Core and Agent binaries while managing the existing
fnOS Docker daemon through `/var/run/docker.sock`.

## What this project provides

- pinned and checksum-verified official 1Panel release binaries;
- public `amd64` and `arm64` images on GHCR;
- a two-file Compose deployment: `compose.yaml` and `.env`;
- one persistent data-directory mount;
- WatchCow discovery and an experimental native fnOS `.fpk` adapter;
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
PANEL_PORT=18080
PANEL_ENTRANCE=changeThisEntrance
PANEL_USERNAME=panelAdmin
PANEL_PASSWORD=Replace_With_Strong_Pass_123

PANEL_LANGUAGE=zh
PANEL_EDITION=cn
TZ=Asia/Shanghai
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
http://FNOS_IP:18080/changeThisEntrance
```

## Network model

The management container uses `network_mode: host`. It does not join or create
the bridge network named `1panel-network`.

After the Agent starts, 1Panel creates `1panel-network` for applications it
manages. The host network and the application bridge network coexist without a
name or address conflict. Declaring `1panel-network` as an external dependency
of the management container would create a bootstrap dependency and is not
supported by this project.

### Nginx Proxy Manager access to the host

Docker Engine on Linux does not add `host.docker.internal` to containers by
default. Add this mapping to the **Nginx Proxy Manager service**, not to the
1Panel service:

```yaml
services:
  nginx-proxy-manager:
    extra_hosts:
      - "host.docker.internal:host-gateway"
```

Recreate that service from its own Compose directory, then configure the proxy
upstream as `http://host.docker.internal:18080`. Verify name resolution with:

```bash
docker exec nginx-proxy-manager getent hosts host.docker.internal
```

This is only a stable hostname for a Docker host gateway; it does not create a
new route or expose a loopback-only service. If the fnOS Docker version does not
support `host-gateway`, or its firewall blocks the resolved gateway, keep using
the working `1panel-network` gateway address such as `172.27.0.1`.

## fnOS and WatchCow

The Compose labels register the running container as `1Panel 2`. WatchCow reads
the configured service port and security entrance from `.env`, and fetches the
1Panel favicon from `http://127.0.0.1:<PANEL_PORT>/public/favicon.png`. No extra
fnOS application wrapper or placeholder container is required.

WatchCow discovery is distinct from an official fnOS application package. The
repository also contains an experimental `packaging/fnos/onepanel-v2` package
source with an official Docker project resource, desktop entry and lifecycle
status integration. Do not deploy both modes at the same time.

The native package stores data under fnOS-managed `TRIM_PKGVAR`, not the manual
Compose data path. See [Native fnOS application compatibility](docs/FNOS_APP.md)
for its trade-offs and build instructions.

## Useful commands

```bash
docker inspect --format '{{.State.Health.Status}}' 1panel-v2
docker exec 1panel-v2 1panel version
docker exec 1panel-v2 1pctl user-info
docker exec 1panel-v2 docker version
docker compose logs -f 1panel
```

## Upgrade

Back up the complete `PANEL_DATA_DIR`, then update `IMAGE_TAG` in `.env`:

```bash
docker compose pull
docker compose up -d
docker compose ps
```

Use immutable revision tags such as `v2.2.3-r2`. Do not use 1Panel's in-panel
self-updater; the image owns the binary version while `PANEL_DATA_DIR` owns the
state.

Changing `PANEL_PASSWORD` after the first successful boot does not reset the
existing administrator password. Keep `.env` readable only by its owner.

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
| `PANEL_ENTRANCE` | `panelEntrance` | Initial security entrance |
| `PANEL_USERNAME` | `panelAdmin` | Initial administrator name |
| `PANEL_PASSWORD` | none | Initial password, required on first boot |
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
