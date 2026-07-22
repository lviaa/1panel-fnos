# Native fnOS application installation

This repository supports two separate fnOS integration modes.

## Difference from Compose with WatchCow

The root `compose.yaml` is the recommended manually managed deployment. It
supports an operator-selected data directory and exposes WatchCow discovery
labels. fnOS App Center does not own this deployment's lifecycle.

## Native `.fpk` package

`packaging/fnos/onepanel-v2` follows the official fnOS Docker application
layout. Its manifest, Docker project resource, desktop entry, lifecycle status
script, install wizard and uninstall wizard allow fnOS App Center to own the
application. The package version matches its image revision: `2.2.3-r2`.

The package uses fnOS-owned paths instead of hard-coded volume names:

```text
TRIM_PKGETC/panel.env   -> installation configuration
TRIM_PKGVAR/1panel     -> persistent data
TRIM_SERVICE_PORT      -> panel port
```

It does not use WatchCow labels. The native package currently fixes the port at
`18080` and the security entrance at `panelv2` so the manifest, desktop
entry and container remain consistent. The installation wizard collects the
administrator username and password. Reinstalling with retained data does not
reset credentials already stored in the 1Panel database.

## Build and install

Build it with the official
[`fnpack`](https://developer.fnnas.com/docs/cli/fnpack/) 1.2.3 tool:

```bash
fnpack build --directory packaging/fnos/onepanel-v2
```

The generated `onepanel-v2.fpk` is ignored by Git. Confirm that its referenced
GHCR image tag exists before installation.

Use the local or manual installation entry in fnOS App Center to upload
`onepanel-v2.fpk`, then enter the administrator username and password in the
wizard. Open it from the fnOS desktop after installation, or visit:

```text
http://FNOS_IP:18080/panelv2
```

Do not keep a manual Compose deployment on the same port. Check port ownership
before installation if necessary:

```bash
docker ps --format '{{.Names}}\t{{.Ports}}' | grep 18080
```

## Upgrade

1. Back up the fnOS-managed application data.
2. Update the image tag in `app/docker/docker-compose.yaml`.
3. Increment the application version in `manifest`.
4. Rebuild the `.fpk` and upgrade it through fnOS App Center.
5. Verify the desktop entry, container state and existing data.

Do not use the 1Panel in-panel updater. The image referenced by `.fpk` owns the
program version, while `TRIM_PKGVAR/1panel` owns persistent state.
`upgrade_init` and `upgrade_callback` fail safely when the existing data or
initialization configuration is missing, and restore the configuration file to
mode `0600` after an upgrade.

## Uninstall

Remove the native application through fnOS App Center. The uninstall wizard
defaults to keeping `TRIM_PKGVAR/1panel`, so the data can be reused by a later
installation. Selecting permanent deletion removes only that exact child after
strict path validation; it does not remove the parent `TRIM_PKGVAR` directory.
Back up the data first because the complete App Center uninstall flow still
requires on-device verification.

## Validation boundary

The package has passed local `fnpack build`, JSON, shell, lifecycle-hook and
Compose-rendering checks, but installation, desktop launch, stop/start, restart,
upgrade and uninstall have not all been verified on a real fnOS device.
Treat it as experimental and prefer the root Compose deployment for production
until that validation is complete. `os_min_version` is intentionally omitted
until the oldest supported fnOS release has been established by on-device
testing instead of assumption.

See the official [Docker application example](https://developer.fnnas.com/docs/examples/docker/)
and the [Chinese integration notes](FNOS_APP.zh-CN.md).
