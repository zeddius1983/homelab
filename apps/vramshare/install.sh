#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
VRAMSHARE_RELEASE=v2026.12.20.3
root=/opt/homelab/vramshare
command_path=/usr/local/bin/vramshare

case "${1:-install}" in
    uninstall)
        if [[ -d /etc/vramshare || -e /usr/local/sbin/vramshare-boot ]]; then
            echo 'Remove the boot installation first: sudo vramshare boot uninstall --yes' >&2
            exit 1
        fi
        if [[ -L "$command_path" && $(readlink "$command_path") == "$root/"*/vramshare ]]; then
            sudo rm -- "$command_path"
        fi
        if [[ -e "$root" || -L "$root" ]]; then
            sudo rm -rf -- "$root"
        fi
        exit 0
        ;;
    install) release=$VRAMSHARE_RELEASE ;;
    VRAMSHARE_RELEASE=*) release=${1#*=} ;;
    *) echo "Usage: $0 [install|uninstall|VRAMSHARE_RELEASE=<tag>]" >&2; exit 2 ;;
esac

# Only expose reviewed commits to the privileged boot installer.
case "$release" in
    v2026.12.20.3) revision=1a551b17ad8f333e691b7d688ad6444f2aa2f60e ;;
    v2026.12.20.2) revision=7da9fa2e1680cce306cf7169f3c03c89bb8920e7 ;;
    v2026.12.20) revision=5c753ab912035ad0db8f77a014ff9870f6799c44 ;;
    v2026.12.19.2) revision=f477c3c1424e0699c9afda04b01c88ada55f1e62 ;;
    v2026.12.19) revision=600d19eafa772de300206e85b968faf37a560241 ;;
    *) echo "Unsupported vramshare release: $release" >&2; exit 2 ;;
esac
checkout="$root/$release"

if [[ $(uname -s) != Linux ]]; then
    echo 'VRAMShare requires a Linux host.' >&2
    exit 1
fi
if ! command -v git >/dev/null; then
    echo 'Git is required to install VRAMShare. Install git on the host first.' >&2
    exit 1
fi
if [[ -e "$command_path" || -L "$command_path" ]]; then
    if [[ ! -L "$command_path" || $(readlink "$command_path") != "$root/"*/vramshare ]]; then
        echo "Refusing to overwrite existing $command_path" >&2
        exit 1
    fi
fi

# The upstream boot installer is executed with sudo. Store its pinned checkout
# and the controller in a root-owned directory, independent of homelab updates.
if [[ ! -d "$checkout" ]]; then
    work=$(mktemp -d)
    stage=''
    trap 'rm -rf -- "$work"; if [[ -n "$stage" ]]; then sudo rm -rf -- "$stage"; fi' EXIT
    git clone --depth 1 --branch "$release" https://github.com/Cinderella-Man/vramshare.git "$work/source"
    [[ $(git -C "$work/source" rev-parse HEAD) == "$revision" ]] || {
        echo "Unexpected upstream revision for $release" >&2
        exit 1
    }
    sudo install -d -m 755 "$root"
    stage=$(sudo mktemp -d "$root/.install.XXXXXX")
    sudo cp -R "$work/source/." "$stage/"
    sudo install -m 755 "$here/vramshare" "$stage/vramshare"
    sudo chmod -R a+rX,go-w "$stage"
    sudo chmod 755 "$stage"
    sudo mv -T -- "$stage" "$checkout"
    stage=''
else
    [[ $(git -c safe.directory="$checkout" -C "$checkout" rev-parse HEAD) == "$revision" ]] || {
        echo "Unexpected revision in $checkout" >&2
        exit 1
    }
    sudo install -m 755 "$here/vramshare" "$checkout/vramshare"
fi
sudo install -d -m 755 /usr/local/bin
printf '%s\n' "$release" | sudo tee "$checkout/release" >/dev/null
sudo ln -sfn -- "$checkout/vramshare" "$command_path"

# Only prune managed release directories after the new launcher is in place.
# User-created source checkouts and upstream boot artifacts live elsewhere.
for old_checkout in "$root"/v*; do
    [[ -d "$old_checkout" && ! -L "$old_checkout" && "$old_checkout" != "$checkout" ]] || continue
    [[ ${old_checkout##*/} =~ ^v[0-9]{4}\.[0-9]{2}\.[0-9]{2}(\.[0-9]+)?$ ]] || continue
    sudo rm -rf -- "$old_checkout"
done
