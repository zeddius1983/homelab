#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
release=v2026.12.20.2
revision=7da9fa2e1680cce306cf7169f3c03c89bb8920e7
root=/opt/homelab/vramshare
checkout="$root/$release"
command_path=/usr/local/bin/vramshare

case "${1:-install}" in
    uninstall)
        if [[ -e /etc/vramshare/boot.conf || -e /usr/local/sbin/vramshare-boot ]]; then
            echo 'Remove the boot installation first: sudo vramshare boot uninstall --yes' >&2
            exit 1
        fi
        if [[ -L "$command_path" && $(readlink "$command_path") == "$root/"*/vramshare ]]; then
            sudo rm -- "$command_path"
        fi
        sudo rm -rf -- "$root"
        exit 0
        ;;
    install) ;;
    *) echo "Usage: $0 [install|uninstall]" >&2; exit 2 ;;
esac

if [[ $(uname -s) != Linux ]]; then
    echo 'VRAMShare requires a Linux host.' >&2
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
sudo ln -sfn -- "$checkout/vramshare" "$command_path"
