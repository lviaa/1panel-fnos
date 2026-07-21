# Architecture

## Runtime seam

The entrypoint is the runtime module. Its interface is intentionally small:

- a pinned 1Panel release embedded in the image;
- panel initialization environment variables;
- one persistent absolute-path bind mount;
- the host Docker socket;
- Docker lifecycle signals and health checks.

Behind that interface, the module handles configuration validation, Docker
Secret loading, `1pctl` rendering, release file installation, first-run
detection, process ordering, readiness, password masking and graceful shutdown.

```text
fnOS / WatchCow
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

## Important invariants

### Path identity

If `PANEL_INSTALL_DIR=/vol1/docker/1panel-data`, Compose must bind:

```text
/vol1/docker/1panel-data:/vol1/docker/1panel-data
```

The host daemon interprets bind source paths in the host namespace. Mapping that
directory to a different container path would make 1Panel generate paths that do
not exist from the daemon's point of view.

### Process order

`1panel-core` starts first. During initialization it creates the local node
metadata used by the Agent and opens the panel port. The entrypoint then starts
`1panel-agent` and waits for `/etc/1panel/agent.sock`. If either process exits,
the other is terminated and the container exits so Docker's restart policy can
restore the complete pair.

### Persistent versus immutable state

Persistent state lives under:

```text
${PANEL_INSTALL_DIR}/1panel
```

Release binaries, Docker CLI, the supervisor and rendered `1pctl` live in the
container filesystem. They are reconstructed from the image whenever the
container is recreated.

### Upgrade ownership

The container image owns binary versions. The persistent directory owns user
data. Therefore upgrades happen at the image seam:

```text
new immutable image + existing persistent directory -> recreated container
```

The panel's host-oriented self-updater is outside this model.

## Build trust chain

The Dockerfile downloads the release archive and `checksums.txt` from the same
official version directory. The build fails unless the archive hash matches.
The GHCR workflow then produces an SBOM and provenance attestation for the
multi-architecture output manifest.

## Deliberate non-goals

- running a nested Docker daemon;
- hiding the fnOS Docker daemon behind a proxy with reduced capabilities;
- emulating a complete host init system inside the image;
- automatic modification of fnOS system directories;
- silent automatic upgrades to new upstream versions.
