# 1Panel for fnOS

Unofficial, reproducible container packaging for 1Panel V2 on fnOS. The image
uses Docker-outside-of-Docker (DooD): 1Panel runs in a container while managing
the existing fnOS Docker daemon through `/var/run/docker.sock`.

The project is designed for these primary capabilities:

- run the official 1Panel V2 `core` and `agent` binaries;
- manage existing fnOS containers, Compose projects and 1Panel applications;
- persist 1Panel state on an fnOS data volume;
- register the real container as an fnOS application through WatchCow labels;
- publish reproducible `amd64` and `arm64` images to GHCR;
- upgrade by replacing the image rather than mutating the container.

This is not an official 1Panel distribution. See [Known limitations](#known-limitations).

## Image model

Each image is built from a pinned official 1Panel release package. The build:

1. selects the official package matching the target architecture;
2. downloads `checksums.txt` from the same release directory;
3. verifies the package SHA256 before extracting anything;
4. copies the official `1panel-core`, `1panel-agent`, `1pctl`, GeoIP and language files;
5. adds a small runtime module that initializes configuration and supervises both processes.

The container uses the host network and PID namespace. The configured data path
is mounted at the exact same absolute path inside and outside the container.
That invariant is required because 1Panel passes application bind-mount paths to
the host Docker daemon.

## Quick start on fnOS

Requirements:

- an `amd64` or `arm64` fnOS system;
- Docker and Docker Compose V2;
- WatchCow already running if an fnOS application entry is desired;
- an unused panel port;
- a data-volume directory such as `/vol1/docker/1panel-data`.

Prepare the project:

```bash
cp .env.example .env
mkdir -p secrets /vol1/docker/1panel-data
umask 077
printf '%s' 'Replace_With_A_Strong_Password' > secrets/panel_password.txt
```

Edit `.env` and set at least:

```dotenv
GHCR_OWNER=lviaa
IMAGE_TAG=v2.2.3-r1
PANEL_INSTALL_DIR=/vol1/docker/1panel-data
PANEL_PORT=18080
PANEL_ENTRANCE=panelEntrance
PANEL_USERNAME=panelAdmin
```

Start 1Panel:

```bash
docker compose pull
docker compose up -d
docker compose ps
docker compose logs -f 1panel
```

Open:

```text
http://FNOS_IP:18080/panelEntrance
```

WatchCow should generate an fnOS application named `1Panel 2` from the labels in
`compose.yaml`. The service port and security entrance are taken from `.env`.

### Local validation on Docker Desktop

Docker Desktop runs containers in a Linux VM, so use the local override to
publish the panel port back to Windows:

```bash
docker compose -f compose.yaml -f compose.local.yaml pull
docker compose -f compose.yaml -f compose.local.yaml up -d
```

Open `http://127.0.0.1:18080/panelEntrance`, adjusting the port and entrance to
match `.env`. Do not use `compose.local.yaml` on fnOS; the production deployment
must retain host networking so 1Panel can manage host services correctly.

Useful diagnostics:

```bash
docker inspect --format '{{.State.Health.Status}}' 1panel-v2
docker exec 1panel-v2 1panel version
docker exec 1panel-v2 1pctl user-info
docker exec 1panel-v2 docker version
docker exec 1panel-v2 docker compose version
```

## Build locally

Build an image for the current architecture:

```bash
docker buildx build \
  --load \
  --platform linux/amd64 \
  --build-arg PANEL_VERSION=v2.2.3 \
  --build-arg SOURCE_URL=https://github.com/lviaa/1panel-fnos \
  --tag 1panel-fnos:v2.2.3-dev .
```

For an ARM fnOS device, use `--platform linux/arm64`.

Run the smoke test on a disposable Linux host:

```bash
bash scripts/validate.sh
bash scripts/smoke-test.sh 1panel-fnos:v2.2.3-dev
```

The smoke test starts a privileged host-integrated container against the local
Docker daemon and removes its temporary state afterward. Do not run it on a host
where port `19080` or the Docker daemon must not be touched.

## Publish to GHCR with GitHub Actions

GHCR is the recommended public registry because the source, build workflow,
SBOM, provenance and image permissions stay under the same GitHub repository.

1. Commit this directory and push it to `lviaa/1panel-fnos` on the `main` branch.
2. Open **Actions → Publish image → Run workflow**.
3. Enter an upstream version such as `v2.2.3` and packaging revision `r1`.
4. Enable `publish_latest` only when this build should become the default image.
5. After the first push, open the package page and set **Package settings →
   Change visibility → Public** if it did not inherit public visibility.

The workflow publishes:

```text
ghcr.io/lviaa/1panel-fnos:v2.2.3-r1
ghcr.io/lviaa/1panel-fnos:v2.2.3
ghcr.io/lviaa/1panel-fnos:latest   # only when explicitly requested
```

It also publishes a multi-architecture manifest for `linux/amd64` and
`linux/arm64`, an SBOM, and build provenance.

### Manual GHCR publication

Use a classic personal access token with `write:packages`, or another token that
can push to the target namespace:

```bash
export GHCR_OWNER=lviaa
export GHCR_TOKEN='your-token'
printf '%s' "$GHCR_TOKEN" | docker login ghcr.io \
  --username "$GHCR_OWNER" --password-stdin

docker buildx create --name 1panel-publisher --use 2>/dev/null || \
  docker buildx use 1panel-publisher

docker buildx build \
  --platform linux/amd64,linux/arm64 \
  --build-arg PANEL_VERSION=v2.2.3 \
  --build-arg SOURCE_URL="https://github.com/$GHCR_OWNER/1panel-fnos" \
  --tag "ghcr.io/$GHCR_OWNER/1panel-fnos:v2.2.3-r1" \
  --tag "ghcr.io/$GHCR_OWNER/1panel-fnos:v2.2.3" \
  --provenance=mode=max \
  --sbom=true \
  --push .
```

Do not put registry tokens in `.env`, Compose files, Dockerfiles or Git commits.

## Upgrade policy

The image is immutable. Do not use 1Panel's panel-based online updater in this
deployment model because that updater expects a host-installed init system and
mutates binaries inside the running container.

To upgrade:

1. publish a new upstream version and packaging revision;
2. update `IMAGE_TAG` in `.env`;
3. keep `PANEL_INSTALL_DIR` unchanged;
4. pull and recreate the container;
5. verify health and login before removing the old image.

```bash
docker compose pull
docker compose up -d
docker compose ps
docker compose logs --tail 200 1panel
```

The entrypoint detects an existing `core.db` and preserves existing users and
credentials. Changing `secrets/panel_password.txt` does not reset an existing
password.

Before every version upgrade, back up the complete persistent directory:

```text
${PANEL_INSTALL_DIR}/1panel
```

Use version-and-revision tags such as `v2.2.3-r1` in production. Use `latest`
only for testing.

## Configuration

| Variable | Default | Purpose |
| --- | --- | --- |
| `PANEL_INSTALL_DIR` | `/opt` | Persistent base directory; mount at the same absolute path |
| `PANEL_PORT` | `18080` | Host-network panel port |
| `PANEL_ENTRANCE` | `panelEntrance` | 1Panel security entrance |
| `PANEL_USERNAME` | `panelAdmin` | Initial administrator name |
| `PANEL_PASSWORD_FILE` | unset | Initial password secret file; required on first boot |
| `PANEL_LANGUAGE` | `zh` | `zh`, `en`, `fa`, `pt-BR` or `ru` |
| `PANEL_EDITION` | `cn` | `cn` or `intl` resource edition |
| `PANEL_REQUIRE_DOCKER_SOCKET` | `true` | Fail startup when the host socket is missing |
| `PANEL_AGENT_SOCKET_TIMEOUT` | `90` | Agent startup timeout in seconds |
| `PANEL_CORE_START_TIMEOUT` | `120` | Core startup timeout in seconds |

## Known limitations

This is production-oriented packaging for 1Panel's Docker, application and web
management use cases. It is not full host-install parity.

- `systemd`, OS package installation and host `/etc` changes occur in the
  container namespace unless separately adapted.
- File management sees the persistent data path and other explicitly mounted
  paths, not the whole host filesystem.
- Host disk partitioning, host reboot, Fail2ban and some firewall/toolbox actions
  may be incomplete or inappropriate in a container.
- The image is not supported by the 1Panel maintainers.
- The host Docker socket, host network, host PID namespace and privileged mode
  make the container operationally equivalent to host-level software.

These limitations should be part of the release notes for every published image.

## Maintenance

Check the latest upstream stable version:

```bash
bash scripts/latest-version.sh
```

For each upstream version, create a new packaging revision beginning at `r1`.
Increment the revision when only this repository changes:

```text
v2.2.3-r1  first packaging of upstream v2.2.3
v2.2.3-r2  entrypoint or dependency fix, same upstream version
```

See [Architecture](docs/ARCHITECTURE.md), [Publishing](docs/PUBLISHING.md),
[Security](SECURITY.md), and [Third-party notices](THIRD_PARTY_NOTICES.md).

## License

1Panel is licensed under GPL-3.0. This packaging is distributed under the same
license. The corresponding upstream source and notices are documented in
`THIRD_PARTY_NOTICES.md`.
