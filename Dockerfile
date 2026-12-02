FROM debian:bookworm-slim

ARG TARGETARCH
ARG BEEPER_CLI_VERSION=0.6.5
ARG BEEPER_CLI_SHA256_AMD64=3ddb8e376968ee3b3fcc197ac67e2df6899896e4a959691cf2cc25c28881787e
ARG BEEPER_CLI_SHA256_ARM64=25e5a169bac4a736b8fd1f7cc1ac7010c185573cdf2d5139701693e54fde6e5c
# Beeper Server, from https://api.beeper.com/desktop/update-feed.json?bundleID=com.automattic.beeper.server&platform=linux&channel=stable&arch=<x64|arm64>
ARG BEEPER_SERVER_VERSION=4.3.366
ARG BEEPER_SERVER_SHA512_AMD64=918ede8cf0ab46a73d6f099932571f11b7e3dec1551e1e59e8a098771d3ad6247895f30483bf190f46389cecccef0b01e89c198acfaa61d85293ce59668f905b
ARG BEEPER_SERVER_SHA512_ARM64=5d835d194b8fb7686b325048374bc31ed917bf7f93816597612053b0a0c641b678b94da1042361d0e5fa36bbd98151c3b1f57b9df2215672988838cc72196b84

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates \
      curl \
      socat \
 && rm -rf /var/lib/apt/lists/*

RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64) BEEPER_ARCH=x64; EXPECTED_SHA256="${BEEPER_CLI_SHA256_AMD64}" ;; \
      arm64) BEEPER_ARCH=arm64; EXPECTED_SHA256="${BEEPER_CLI_SHA256_ARM64}" ;; \
      *) echo "Unsupported TARGETARCH: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    URL="https://github.com/beeper/cli/releases/download/v${BEEPER_CLI_VERSION}/beeper-cli-${BEEPER_CLI_VERSION}-linux-${BEEPER_ARCH}.tar.gz"; \
    curl -fsSL -o /tmp/beeper-cli.tar.gz "${URL}"; \
    echo "${EXPECTED_SHA256}  /tmp/beeper-cli.tar.gz" | sha256sum -c -; \
    mkdir -p /tmp/beeper-cli; \
    tar -xzf /tmp/beeper-cli.tar.gz -C /tmp/beeper-cli --no-same-owner; \
    install -m 0755 /tmp/beeper-cli/bin/beeper /usr/local/bin/beeper; \
    rm -rf /tmp/beeper-cli /tmp/beeper-cli.tar.gz

RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64) SERVER_ARCH=x64; EXPECTED_SHA512="${BEEPER_SERVER_SHA512_AMD64}" ;; \
      arm64) SERVER_ARCH=arm64; EXPECTED_SHA512="${BEEPER_SERVER_SHA512_ARM64}" ;; \
      *) echo "Unsupported TARGETARCH: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    URL="https://beeper-desktop.download.beeper.com/builds/beeper-server-${BEEPER_SERVER_VERSION}-linux-${SERVER_ARCH}.tar.gz"; \
    curl -fsSL -o /tmp/beeper-server.tar.gz "${URL}"; \
    echo "${EXPECTED_SHA512}  /tmp/beeper-server.tar.gz" | sha512sum -c -; \
    mkdir -p /tmp/beeper-server; \
    tar -xzf /tmp/beeper-server.tar.gz -C /tmp/beeper-server --strip-components=1 --no-same-owner; \
    install -m 0755 /tmp/beeper-server/beeper-server /usr/local/bin/beeper-server; \
    rm -rf /tmp/beeper-server /tmp/beeper-server.tar.gz

ENV HOME=/data \
    BEEPER_CLI_CONFIG_DIR=/data \
    BEEPER_CLI_BINARY_CACHE_DIR=/opt/beeper-cli-cache \
    BEEPER_SERVER_BIN=/usr/local/bin/beeper-server \
    BEEPER_SERVER_VERSION=${BEEPER_SERVER_VERSION} \
    BEEPER_PORT=23373 \
    BEEPER_INTERNAL_PORT=23374 \
    BEEPER_SERVER_ENV=production \
    BEEPER_LOG_STREAMS="beeper-server desktop-api"

LABEL org.opencontainers.image.source="https://github.com/dvcrn/beeper-headless" \
      com.beeper.cli.version="${BEEPER_CLI_VERSION}" \
      com.beeper.server.version="${BEEPER_SERVER_VERSION}"

# Pre-extract the Bun payload cache into the image so runtime invocations are instant and readable by non-root UIDs.
RUN mkdir -p "${BEEPER_CLI_BINARY_CACHE_DIR}" /data \
 && beeper --version \
 && chmod -R a+rX "${BEEPER_CLI_BINARY_CACHE_DIR}" \
 && chmod 1777 /data

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod 0755 /usr/local/bin/entrypoint.sh

VOLUME ["/data"]
WORKDIR /data
EXPOSE 23373

HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
  CMD curl -fsS "http://127.0.0.1:${BEEPER_PORT}/v1/info" >/dev/null || exit 1

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["serve"]
