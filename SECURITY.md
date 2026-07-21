# Security and support policy

## Reporting packaging issues

Open a private security advisory in this repository for vulnerabilities caused
by the Dockerfile, entrypoint, GitHub Actions workflow, or published image.

For vulnerabilities in 1Panel itself, follow the upstream security policy:
<https://github.com/1Panel-dev/1Panel/security/policy>.

## Trust model

This image is intentionally host-integrated. It uses the host network, host PID
namespace, privileged mode, and the host Docker socket so that 1Panel can manage
fnOS Docker workloads. It must therefore be treated as host-level software, not
as an isolated application container.

Published images should be consumed by immutable version-and-revision tags or
digests. Avoid deploying `latest` when reproducibility matters.
