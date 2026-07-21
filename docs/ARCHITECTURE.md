# Architecture

## Runtime module

The entrypoint is a deep runtime module with a deliberately small deployment
interface:

- one immutable image tag;
- one `.env` file;
- one persistent `PANEL_DATA_DIR` bind;
- the host Docker Socket;
- Docker lifecycle and health semantics.

Behind this interface, the implementation derives the official 1Panel base
directory, validates configuration, renders `1pctl`, initializes the first-run
database, installs release files, orders Core and Agent startup, waits for
readiness, masks the rendered password and handles graceful shutdown.

```text
fnOS / WatchCow or native .fpk entry
       |
       | host port + security entrance
       v
1panel-core  <---- Unix socket ---->  1panel-agent
                                         |
                                         | /var/run/docker.sock
                                         v
                                  fnOS Docker daemon
                                         |
                                         v
                                1Panel-managed workloads
```

## Path interface and invariant

The deployment exposes one path:

```text
PANEL_DATA_DIR=/vol1/1000/docker/data/1panel
```

The runtime derives:

```text
PANEL_INSTALL_DIR=/vol1/1000/docker/data
```

This matches the upstream layout, where persistent data lives at
`<install-dir>/1panel`, without requiring the operator to configure both
values. `PANEL_DATA_DIR` must therefore end with `/1panel`.

Compose binds `PANEL_DATA_DIR` to the identical absolute path in the container.
The host daemon interprets application bind sources in the host namespace; a
different container target would make 1Panel generate paths the daemon cannot
resolve.

The legacy `PANEL_INSTALL_DIR` input remains available for direct `docker run`
users. When it is the only path supplied, the runtime derives
`PANEL_DATA_DIR=<install-dir>/1panel`.

## Network ownership

The management container uses the host network. 1Panel Agent independently
creates the bridge network named `1panel-network` after startup and uses it for
managed applications. The management container must not declare that network
as an external startup dependency.

```text
1Panel management container -> host network
1Panel-managed applications -> 1panel-network bridge
```

These networks coexist and have different owners and purposes.

## fnOS integration boundary

The root Compose deployment is operator-owned and uses WatchCow labels for
discovery. The optional `packaging/fnos/onepanel-v2` adapter is fnOS-owned: its
manifest, Docker project resource and desktop entry let App Center manage the
same runtime image through the official `.fpk` model.

The two adapters intentionally do not share deployment state. Manual Compose
uses the operator-selected `PANEL_DATA_DIR`; the native package uses
`TRIM_PKGVAR/1panel`. This prevents the package from depending on a particular
volume number or user directory while preserving custom paths for manual
deployments.

## Process order

`1panel-core` starts first, initializes local node metadata and opens the panel
port. The entrypoint then starts `1panel-agent` and waits for
`/etc/1panel/agent.sock`. If either process exits, the other is terminated and
the container exits so Docker's restart policy restores the complete pair.

## Persistent and immutable state

Persistent state lives entirely under `PANEL_DATA_DIR`. Release binaries,
Docker CLI, the supervisor and rendered `1pctl` live in the immutable container
filesystem and are reconstructed whenever the container is recreated.

Upgrades therefore happen at the image seam:

```text
new immutable image + existing PANEL_DATA_DIR -> recreated container
```

The panel's host-oriented self-updater is outside this model.

## Build trust chain

The Dockerfile downloads the release archive and `checksums.txt` from the same
official version directory. The build fails unless the archive hash matches.
The GHCR workflow produces an SBOM and provenance attestation for the
multi-architecture manifest.

## Deliberate non-goals

- running a nested Docker daemon;
- joining the management container to `1panel-network`;
- emulating a complete host init system inside the image;
- automatically mounting the complete fnOS root filesystem;
- silently upgrading to new upstream versions.
