# Publishing runbook

## 1. Select and verify the upstream version

```bash
version="$(bash scripts/latest-version.sh)"
printf '%s\n' "$version"
```

Review the upstream changelog and verify that both supported packages appear in
the official checksum file:

```text
1panel-${version}-linux-amd64.tar.gz
1panel-${version}-linux-arm64.tar.gz
```

## 2. Build and smoke-test locally

```bash
docker buildx build \
  --load \
  --platform linux/amd64 \
  --build-arg PANEL_VERSION="$version" \
  --tag "1panel-fnos:${version}-rc" .

bash scripts/smoke-test.sh "1panel-fnos:${version}-rc"
```

If an ARM Linux test host is available, repeat the smoke test on ARM before
publication. QEMU proves buildability but does not replace native runtime
testing for a host-integrated image.

## 3. Choose the packaging revision

- use `r1` for the first package of an upstream release;
- increase to `r2`, `r3`, and so on for packaging-only fixes;
- never replace an existing immutable revision tag with different content.

## 4. Publish through GitHub Actions

Run the `Publish image` workflow with:

- `panel_version`: the exact upstream version;
- `revision`: the next packaging revision;
- `publish_latest`: true only after testing the immutable revision.

Record the resulting manifest digest from the workflow summary.

## 5. Verify the public package

```bash
docker buildx imagetools inspect \
  "ghcr.io/lviaa/1panel-fnos:${version}-r1"

docker pull "ghcr.io/lviaa/1panel-fnos:${version}-r1"
```

Confirm:

- `linux/amd64` and `linux/arm64` are present;
- the package is publicly readable without `docker login`;
- the digest matches the workflow summary;
- SBOM and provenance attestations are visible;
- OCI source and version labels point to the correct repository and release.

## 6. Release notes

Every release should state:

- upstream 1Panel version;
- packaging revision;
- supported architectures;
- manifest digest;
- important upstream changes;
- packaging changes;
- known container-specific limitations;
- exact upgrade and rollback image tags.

## Rollback

Keep the previous image tag and a pre-upgrade copy of the persistent directory.
If a database migration is backward-incompatible, rolling back only the image is
not sufficient; restore the matching persistent backup as well.
