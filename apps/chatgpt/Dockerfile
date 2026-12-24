FROM docker.io/ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

# distrobox-init's first-start packages, preinstalled from the shared list so a
# fresh box doesn't download them (lib/distrobox-deps; context passed by homelab).
COPY --from=distrobox-deps . /tmp/distrobox-deps/
RUN sh /tmp/distrobox-deps/apt.sh && rm -rf /tmp/distrobox-deps

# curl fetches the .deb below and lets distrobox-host-exec bootstrap host-spawn
# on a fresh box. git is a Recommends of the package (Codex runs git in local
# projects) and the shared $HOME dotfiles need it too. libsecret-1-0 lets
# Electron's safeStorage reach the host keyring over D-Bus instead of falling
# back to a plaintext store. libpulse0 gives audio (voice mode) through the
# host's PulseAudio/PipeWire socket. The Noto fonts cover emoji and CJK, which
# the package's own dependencies do not pull in.
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    git \
    libpulse0 \
    libsecret-1-0 \
    fonts-noto-core \
    fonts-noto-color-emoji \
    fonts-noto-cjk \
    && rm -rf /var/lib/apt/lists/*

# Refresh the download on each homelab build because the latest URL is mutable.
# Installing the .deb through APT resolves its dependencies and adds OpenAI's
# signed repository through the package's postinst.
ARG CACHE_BUST=0
ARG CHATGPT_RELEASE=latest
RUN echo "==> Installing ChatGPT ${CHATGPT_RELEASE} (cache-bust: ${CACHE_BUST})" \
    && arch="$(dpkg --print-architecture)" \
    && if [ "$CHATGPT_RELEASE" = latest ]; then \
         package_path="latest/chatgpt_${arch}.deb"; \
       else \
         printf '%s\n' "$CHATGPT_RELEASE" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { \
           echo 'Invalid CHATGPT_RELEASE: use latest or a three-part ChatGPT version' >&2; exit 1; \
         }; \
         package_path="pool/main/c/chatgpt/chatgpt_${CHATGPT_RELEASE}_${arch}.deb"; \
       fi \
    && curl --proto '=https' --tlsv1.2 -fSL --retry 3 -o /tmp/chatgpt.deb \
        "https://persistent.oaistatic.com/codex-app-prod/linux/deb/${package_path}" \
    && apt-get update \
    && apt-get install -y --no-install-recommends /tmp/chatgpt.deb \
    && version="$(dpkg-query -W -f='${Version}' chatgpt)" \
    && if [ "$CHATGPT_RELEASE" != latest ] && [ "$version" != "$CHATGPT_RELEASE" ]; then \
           echo "Requested ChatGPT ${CHATGPT_RELEASE}, but installed ${version}" >&2; exit 1; \
       fi \
    && mkdir -p /usr/share/homelab \
    && printf '%s\n' "$version" > /usr/share/homelab/release \
    && rm -f /tmp/chatgpt.deb \
    && rm -rf /var/lib/apt/lists/*
