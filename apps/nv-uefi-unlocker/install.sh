#!/usr/bin/env bash
set -euo pipefail

NV_UEFI_RELEASE=v2.2.1
case "${1:-install}" in
    install|uninstall) action=${1:-install}; version=$NV_UEFI_RELEASE ;;
    NV_UEFI_RELEASE=*) action=install; version=${1#*=} ;;
    *) echo "Expected NV_UEFI_RELEASE=<tag> or uninstall" >&2; exit 2 ;;
esac
case "$version" in
    v2.2.1) digest=581fb4106a884c38f5a3b5049dab4aef88f32c3c396c35744068806eac19584e ;;
    v2.2.0) digest=46d47c32264dc99466fb19db41e95e4853b242227a1670c8b6f0f7e56a737297 ;;
    v2.3.0-rc6) digest=d5791793de5dd36eee5cfc8e539c4330c2cea7a3aad8136addcc870b05dabb7c ;;
    *) echo "Unsupported nv-uefi-unlocker release: $version" >&2; exit 2 ;;
esac
name=nv-uefi-unlocker
root="$HOME/.local/share/$name"
bin="$HOME/.local/bin/$name"
bundle="$root/$version"
url="https://github.com/physicsdolphin/$name/releases/download/$version/$name-$version.zip"

if [[ -L "$bin" ]]; then
    target=$(readlink "$bin")
    previous=${target%/*}
    if [[ "$target" != "$root/"*/"$name" || ! ${previous##*/} =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-rc[0-9]+)?$ ||
          "${previous%/*}" != "$root" || -L "$previous" || ! -f "$previous/.homelab" ]]; then
        echo "Refusing to replace unrelated link $bin" >&2
        exit 1
    fi
elif [[ -e "$bin" ]]; then
    echo "Refusing to replace existing $bin" >&2
    exit 1
fi

if [[ "$action" == uninstall ]]; then
    if [[ -L "$bin" ]]; then rm -- "$bin"; fi
    for dir in "$root"/v*; do
        [[ ${dir##*/} =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-rc[0-9]+)?$ ]] || continue
        if [[ -f "$dir/.homelab" && ! -L "$dir" ]]; then rm -rf -- "$dir"; fi
    done
    exit 0
fi

if [[ $(uname -sm) != "Linux x86_64" ]]; then
    echo 'The bundled asset builder requires x86_64 Linux.' >&2
    exit 1
fi
for tool in curl sha256sum unzip; do
    command -v "$tool" >/dev/null || { echo "Missing dependency: $tool" >&2; exit 1; }
done

mkdir -p "$root" "${bin%/*}"
work=$(mktemp -d "$root/.setup.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
if [[ ! -e "$bundle" && ! -L "$bundle" ]]; then
    curl -fsSL --retry 3 "$url" -o "$work/release.zip"
    echo "$digest  $work/release.zip" | sha256sum -c -
    unzip -q "$work/release.zip" make-usbroot.sh assets-x86_64-linux EFI/BOOT/BOOTX64.EFI LICENSE -d "$work/bundle"
    chmod +x "$work/bundle/assets-x86_64-linux"
    touch "$work/bundle/.homelab"
    mv "$work/bundle" "$bundle"
elif [[ ! -f "$bundle/.homelab" || -L "$bundle" ]]; then
    echo "Refusing to overwrite unmanaged $bundle" >&2
    exit 1
fi

install -m 755 "$(dirname "$0")/$name" "$bundle/$name"
# Switch only after the selected bundle has been verified and staged.
echo "$version" > "$bundle/release"
ln -s "$bundle/$name" "$work/$name"
mv -Tf -- "$work/$name" "$bin"
echo "Installed $name $version"
