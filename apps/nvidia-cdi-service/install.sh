#!/usr/bin/env bash
#
# Install (or uninstall) the nvidia-cdi-service boot service on the HOST.
#
# The service runs `nvidia-ctk cdi generate` on every boot so /etc/cdi/nvidia.yaml
# always matches the currently-installed GPUs (add/remove/move a card, or a
# PCIe-switch re-enumeration, otherwise leaves the spec stale and CDI containers
# fail to start). It also suppresses the toolkit's
# `disable-device-node-modification` hook, which fails under distrobox.
#
# Invoked by `homelab setup nvidia-cdi-service` (runs on the host, so sudo has a
# real TTY). `homelab rm nvidia-cdi-service` calls `install.sh uninstall`.
#
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UNIT="nvidia-cdi-service.service"
DEST="/etc/systemd/system/${UNIT}"
OLD_UNIT="nvidia-cdi-regenerate.service"   # pre-rename name; migrate away from it

remove_old() {
    # Clean up the pre-rename unit if it's still installed (so we don't run two).
    if [[ -e "/etc/systemd/system/${OLD_UNIT}" ]]; then
        echo "==> Migrating: removing old ${OLD_UNIT}..."
        sudo systemctl disable --now "${OLD_UNIT}" 2>/dev/null || true
        sudo rm -f "/etc/systemd/system/${OLD_UNIT}"
    fi
}

uninstall() {
    echo "==> Disabling and removing ${UNIT}..."
    sudo systemctl disable --now "${UNIT}" 2>/dev/null || true
    sudo rm -f "${DEST}"
    remove_old
    local unit
    for unit in nvidia-cdi-refresh.path nvidia-cdi-refresh.service; do
        if [[ -L "/etc/systemd/system/${unit}" && "$(readlink "/etc/systemd/system/${unit}")" == "/dev/null" ]]; then
            echo "==> Unmasking upstream unit ${unit}..."
            sudo systemctl unmask "${unit}"
        fi
    done
    sudo systemctl daemon-reload
    echo "==> Removed. (Existing /etc/cdi/nvidia.yaml left in place.)"
}

if [[ "${1:-}" == "uninstall" ]]; then
    uninstall
    exit 0
fi

install_toolkit() {
    if command -v nvidia-ctk >/dev/null 2>&1; then
        return 0
    fi

    echo "==> 'nvidia-ctk' not found — installing nvidia-container-toolkit..."
    if command -v pacman >/dev/null 2>&1; then
        sudo pacman -S --noconfirm --needed nvidia-container-toolkit
    elif command -v apt-get >/dev/null 2>&1; then
        local keyring="/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg"
        local repo_list="/etc/apt/sources.list.d/nvidia-container-toolkit.list"
        sudo apt-get update
        sudo apt-get install -y --no-install-recommends ca-certificates curl gnupg2
        if [[ ! -f "$keyring" ]]; then
            curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey \
                | sudo gpg --dearmor -o "$keyring"
        fi
        if [[ ! -f "$repo_list" ]]; then
            curl -fsSL https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list \
                | sed "s#deb https://#deb [signed-by=${keyring}] https://#g" \
                | sudo tee "$repo_list" >/dev/null
        fi
        sudo apt-get update
        sudo apt-get install -y nvidia-container-toolkit
    elif command -v dnf >/dev/null 2>&1; then
        local repo_file="/etc/yum.repos.d/nvidia-container-toolkit.repo"
        if [[ ! -f "$repo_file" ]]; then
            curl -fsSL https://nvidia.github.io/libnvidia-container/stable/rpm/nvidia-container-toolkit.repo \
                | sudo tee "$repo_file" >/dev/null
        fi
        sudo dnf install -y nvidia-container-toolkit
    else
        echo "WARNING: 'nvidia-ctk' not found and no supported package manager (pacman/apt-get/dnf) detected." >&2
        echo "  Install 'nvidia-container-toolkit' manually for your distro." >&2
        echo "  The unit installs anyway; it self-skips at boot until nvidia-ctk exists." >&2
        echo "" >&2
    fi
}

install_toolkit

# Current nvidia-container-toolkit packages (notably on Debian/Ubuntu) ship and
# enable nvidia-cdi-refresh.{path,service}, which generates /var/run/cdi/nvidia.yaml
# without --disable-hook disable-device-node-modification. Because /var/run/cdi
# takes precedence over /etc/cdi in CDI spec resolution, that spec would shadow
# ours and reintroduce the Distrobox hook failure. Mask those units and remove
# any competing runtime spec before enabling nvidia-cdi-service.
disable_upstream_cdi_refresh() {
    local unit
    for unit in nvidia-cdi-refresh.path nvidia-cdi-refresh.service; do
        if systemctl list-unit-files "$unit" 2>/dev/null | grep -q "^${unit}"; then
            echo "==> Masking conflicting upstream unit ${unit}..."
            sudo systemctl disable --now "$unit" 2>/dev/null || true
            sudo systemctl mask "$unit"
        fi
    done
    if [[ -e /var/run/cdi/nvidia.yaml ]]; then
        echo "==> Removing competing /var/run/cdi/nvidia.yaml..."
        sudo rm -f /var/run/cdi/nvidia.yaml
    fi
}

disable_upstream_cdi_refresh
remove_old

echo "==> Installing ${UNIT} -> ${DEST}"
sudo install -m 644 "${HERE}/${UNIT}" "${DEST}"
sudo systemctl daemon-reload
sudo systemctl enable --now "${UNIT}"

echo ""
echo "==> Service status:"
systemctl --no-pager --full status "${UNIT}" 2>/dev/null | head -n 12 || true
echo ""
echo "==> Current CDI spec devices:"
grep -E '^\s*(- )?name:' /etc/cdi/nvidia.yaml 2>/dev/null | head || echo "  (no /etc/cdi/nvidia.yaml yet — check nvidia-ctk / driver)"
