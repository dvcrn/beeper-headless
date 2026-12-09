FROM debian:bookworm-slim

ARG TARGETARCH
ARG BEEPER_CLI_VERSION=0.6.5
ARG BEEPER_CLI_SHA256_AMD64=3ddb8e376968ee3b3fcc197ac67e2df6899896e4a959691cf2cc25c28881787e
ARG BEEPER_CLI_SHA256_ARM64=25e5a169bac4a736b8fd1f7cc1ac7010c185573cdf2d5139701693e54fde6e5c
# Beeper Server, from https://api.beeper.com/desktop/update-feed.json?bundleID=com.automattic.beeper.server&platform=linux&channel=stable&arch=<x64|arm64>
ARG BEEPER_SERVER_VERSION=4.3.412
ARG BEEPER_SERVER_SHA512_AMD64=4c6ba6d43a32c499dfc8f31391d3803b3c7f27b403bb535812764e7ddec8b8e3316556293e794f1d81bf73f77efe72e4023291bfec28877de92f46b460f8f9c0
ARG BEEPER_SERVER_SHA512_ARM64=188f6733cf66a043fb8261b6b263e058101bece55c44300fef983f61bca6d08a0a0782ad7b4d379b3b3d53a45c4a4ed263f1e856dd6021519161785e77d52936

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
