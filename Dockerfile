# syntax=docker/dockerfile:1.7

ARG DOCKER_CLI_VERSION=28.5.1
FROM docker:${DOCKER_CLI_VERSION}-cli AS docker_cli

FROM debian:bookworm-slim AS fetcher

ARG PANEL_VERSION=v2.2.3
ARG PANEL_CHANNEL=stable
ARG PANEL_RESOURCE_BASE=https://resource.fit2cloud.com/1panel/package/v2
ARG TARGETARCH

RUN set -eux; \
    success=0; \
    for attempt in 1 2 3; do \
        if apt-get -o Acquire::Retries=5 update \
            && apt-get -o Acquire::Retries=5 install --yes --no-install-recommends ca-certificates curl tar; then \
            success=1; \
            break; \
        fi; \
        echo "APT attempt ${attempt} failed; retrying" >&2; \
        sleep "$((attempt * 5))"; \
    done; \
    [ "${success}" -eq 1 ]; \
    apt-get clean; \
    rm -rf /var/lib/apt/lists/*

RUN set -eux; \
    case "${TARGETARCH}" in \
        amd64) panel_arch="amd64" ;; \
        arm64) panel_arch="arm64" ;; \
        *) echo "Unsupported image architecture: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    build_arch="$(dpkg --print-architecture)"; \
    [ "${build_arch}" = "${panel_arch}" ] \
        || { echo "Base architecture ${build_arch} does not match target ${panel_arch}" >&2; exit 1; }; \
    case "${PANEL_VERSION}" in v[0-9]*.[0-9]*.[0-9]*) ;; *) echo "Invalid PANEL_VERSION: ${PANEL_VERSION}" >&2; exit 1 ;; esac; \
    package="1panel-${PANEL_VERSION}-linux-${panel_arch}.tar.gz"; \
    release_url="${PANEL_RESOURCE_BASE}/${PANEL_CHANNEL}/${PANEL_VERSION}/release"; \
    curl --fail --location --retry 5 --retry-all-errors \
        --output "/tmp/${package}" "${release_url}/${package}"; \
    curl --fail --location --retry 5 --retry-all-errors \
        --output /tmp/checksums.txt "${release_url}/checksums.txt"; \
    sed -n "\\|  ${package}$|{s|  ${package}$|  /tmp/${package}|;p;}" \
        /tmp/checksums.txt > /tmp/package.sha256; \
    test -s /tmp/package.sha256; \
    sha256sum --check /tmp/package.sha256; \
    mkdir -p /out; \
    tar --extract --gzip --file "/tmp/${package}" --directory /out --strip-components=1 --no-same-owner; \
    test -x /out/1panel-core; \
    test -x /out/1panel-agent; \
    test -f /out/1pctl; \
    test -f /out/GeoIP.mmdb

FROM debian:bookworm-slim

ARG PANEL_VERSION=v2.2.3
ARG VCS_REF=unknown
ARG BUILD_DATE=unknown
ARG SOURCE_URL=https://github.com/lviaa/1panel-fnos

ENV DEBIAN_FRONTEND=noninteractive \
    TZ=Asia/Shanghai \
    PANEL_VERSION="${PANEL_VERSION}" \
    PANEL_INSTALL_DIR=/opt \
    PANEL_PORT=18080 \
    PANEL_ENTRANCE=panelEntrance \
    PANEL_USERNAME=panelAdmin \
    PANEL_LANGUAGE=zh \
    PANEL_EDITION=cn \
    PANEL_REQUIRE_DOCKER_SOCKET=true \
    PANEL_AGENT_SOCKET_TIMEOUT=90 \
    PANEL_CORE_START_TIMEOUT=120 \
    PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

RUN set -eux; \
    success=0; \
    for attempt in 1 2 3; do \
        if apt-get -o Acquire::Retries=5 update \
            && apt-get -o Acquire::Retries=5 install --yes --no-install-recommends \
                bash \
                ca-certificates \
                cron \
                curl \
                file \
                gzip \
                iproute2 \
                iptables \
                jq \
                libcap2-bin \
                lsof \
                net-tools \
                openssh-client \
                procps \
                psmisc \
                socat \
                tar \
                tini \
                tzdata \
                unzip \
                util-linux \
                xz-utils; then \
            success=1; \
            break; \
        fi; \
        echo "APT attempt ${attempt} failed; retrying" >&2; \
        sleep "$((attempt * 5))"; \
    done; \
    [ "${success}" -eq 1 ]; \
    apt-get clean; \
    rm -rf /var/lib/apt/lists/*

COPY --from=docker_cli /usr/local/bin/docker /usr/local/bin/docker
COPY --from=docker_cli /usr/local/libexec/docker/cli-plugins/docker-compose /usr/local/libexec/docker/cli-plugins/docker-compose
COPY --from=docker_cli /usr/local/libexec/docker/cli-plugins/docker-buildx /usr/local/libexec/docker/cli-plugins/docker-buildx
COPY --from=fetcher /out /opt/1panel-dist
COPY container/entrypoint.sh /usr/local/bin/1panel-container-entrypoint
COPY container/healthcheck.sh /usr/local/bin/1panel-container-healthcheck
COPY LICENSE /usr/share/licenses/1panel-fnos/LICENSE

RUN chmod 0755 \
        /usr/local/bin/1panel-container-entrypoint \
        /usr/local/bin/1panel-container-healthcheck \
    && mkdir -p /etc/1panel /run/1panel-container /usr/local/bin/lang /usr/local/libexec/docker/cli-plugins \
    && test -x /opt/1panel-dist/1panel-core \
    && test -x /opt/1panel-dist/1panel-agent \
    && install -m 0755 /opt/1panel-dist/1panel-core /usr/local/bin/1panel-core \
    && install -m 0755 /opt/1panel-dist/1panel-agent /usr/local/bin/1panel-agent \
    && install -m 0755 /opt/1panel-dist/1pctl /usr/local/bin/1pctl \
    && cp -a /opt/1panel-dist/lang/. /usr/local/bin/lang/ \
    && ln -s /usr/local/bin/1panel-core /usr/bin/1panel \
    && ln -s /usr/local/bin/1panel-core /usr/bin/1panel-core \
    && ln -s /usr/local/bin/1panel-agent /usr/bin/1panel-agent \
    && ln -s /usr/local/bin/1pctl /usr/bin/1pctl \
    && docker --version \
    && docker compose version

LABEL org.opencontainers.image.title="1Panel for fnOS" \
      org.opencontainers.image.description="Unofficial container packaging for 1Panel V2 using the host Docker daemon" \
      org.opencontainers.image.version="${PANEL_VERSION}" \
      org.opencontainers.image.revision="${VCS_REF}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.source="${SOURCE_URL}" \
      org.opencontainers.image.url="${SOURCE_URL}" \
      org.opencontainers.image.documentation="${SOURCE_URL}#readme" \
      org.opencontainers.image.licenses="GPL-3.0-only" \
      io.1panel.upstream.version="${PANEL_VERSION}"

STOPSIGNAL SIGTERM

HEALTHCHECK --interval=30s --timeout=5s --start-period=90s --retries=5 \
    CMD ["/usr/local/bin/1panel-container-healthcheck"]

ENTRYPOINT ["/usr/bin/tini", "-s", "--", "/usr/local/bin/1panel-container-entrypoint"]
CMD ["serve"]
