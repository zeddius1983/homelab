FROM --platform=linux/amd64 docker.io/ubuntu:24.04

# distrobox-init's first-start packages, preinstalled from the shared list so a
# fresh box doesn't download them (lib/distrobox-deps; context passed by homelab).
COPY --from=distrobox-deps . /tmp/distrobox-deps/
RUN sh /tmp/distrobox-deps/apt.sh && rm -rf /tmp/distrobox-deps

RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates curl git xz-utils \
        libxcb1 libxcb-xinerama0 libxcb-cursor0 libxcb-keysyms1 libxcb-image0 \
        libxcb-shm0 libxcb-icccm4 libxcb-render-util0 libxcb-randr0 \
        libxkbcommon0 libxkbcommon-x11-0 \
        libsm6 libice6 libxext6 libxrender1 libfontconfig1 \
        mesa-utils vulkan-tools \
        libgl1 libgl1-mesa-dri libglx-mesa0 \
        libegl1 libegl-mesa0 libgles2 libopengl0 \
        libdrm2 \
    && rm -rf /var/lib/apt/lists/*

# Telegram's CDN can have the Linux archive before it appears on GitHub.
# Record the version from the downloaded archive's filename for "latest".
ARG CACHE_BUST=0
ARG TELEGRAM_RELEASE=latest
RUN set -eu; \
    echo "==> Installing Telegram Desktop ${TELEGRAM_RELEASE} (cache-bust: ${CACHE_BUST})"; \
    archive=/tmp/tdesktop.tar.xz; \
    if [ "$TELEGRAM_RELEASE" = latest ]; then \
        url="$(curl -fsSL --retry 3 -o "$archive" -w '%{url_effective}' https://telegram.org/dl/desktop/linux)"; \
        version="$(printf '%s\n' "${url##*/}" | sed -nE 's/^td-setup-linux-x64-([0-9]+\.[0-9]+\.[0-9]+)\.tar\.xz$/\1/p')"; \
        test -n "$version" || { echo "Cannot determine Telegram release from $url" >&2; exit 1; }; \
    else \
        printf '%s\n' "$TELEGRAM_RELEASE" | grep -Eq '^v[0-9]+\.[0-9]+\.[0-9]+$' \
            || { echo "Expected a Telegram release tag such as v7.5.2" >&2; exit 1; }; \
        version="${TELEGRAM_RELEASE#v}"; \
        url="https://td.telegram.org/linux-x64/td-setup-linux-x64-$version"; \
        curl -fsSL --retry 3 -o "$archive" "$url.tar.xz" \
            || curl -fsSL --retry 3 -o "$archive" "$url-beta.tar.xz"; \
    fi; \
    mkdir -p /opt/Telegram /usr/share/homelab; \
    tar -xf "$archive" -C /opt/Telegram --strip-components=1; \
    test -x /opt/Telegram/Telegram; \
    printf 'v%s\n' "$version" > /usr/share/homelab/release; \
    rm "$archive"

# A wrapper rather than a symlink: it stops Telegram writing a host menu entry
# that points into this box (see the script). It lives in /usr/bin because
# `command -pv`, which resolves exports, does not search /usr/local/bin.
# telegram-box-scheme.desktop is the box-only handler that keeps Telegram from
# taking over the host's tg:// links (see the script).
COPY telegram-desktop /usr/bin/telegram-desktop
COPY telegram-box-scheme.desktop /usr/share/applications/telegram-box-scheme.desktop
RUN chmod 0755 /usr/bin/telegram-desktop \
    && chmod 0644 /usr/share/applications/telegram-box-scheme.desktop
