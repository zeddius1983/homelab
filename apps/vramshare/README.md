# vramshare

<p>
  <img alt="Ubuntu: untested" src="https://img.shields.io/badge/-untested-lightgrey?logo=ubuntu&logoColor=E95420">
  <img alt="Linux Mint: untested" src="https://img.shields.io/badge/-untested-lightgrey?logo=linuxmint&logoColor=87CF3E">
  <img alt="CachyOS: untested" src="https://img.shields.io/badge/-untested-lightgrey?logo=cachyos&logoColor=00C2A0">
</p>

[VRAMShare](https://github.com/Cinderella-Man/vramshare) enables direct memory
transfers across GPUs that cannot use ordinary CUDA peer access, including
mixed-generation NVIDIA cards and some NVIDIA + AMD or Intel GPU combinations.
It is experimental kernel software. Performance and correctness depend on GPU,
PCIe topology, driver and workload. Use a console or SSH and test every pair
before enabling it at boot.

## Setup

```bash
homelab setup vramshare
vramshare doctor
vramshare boot version
```

The dashboard shows release notes and defaults to `v2026.12.20.3`. Each
offered tag is checked against its pinned commit. To select a previous release
from the command line, run:

```bash
homelab help vramshare
homelab setup vramshare VRAMSHARE_RELEASE=v2026.12.20.2
```

Switching replaces the host tools and prunes the previous packaged checkout.
To update an existing boot installation, follow the persistent boot instructions
below after switching tools.

Setup requires Git and sudo. It installs the tools and upstream boot installer
without changing the running driver, BIOS, bootloader or initramfs. The doctor
requires Python 3, pciutils and the installed NVIDIA driver. It identifies
NVIDIA pairs and recommends the appropriate route. AMD and Intel pairing
instructions are linked below.

Upstream's main setup target is Ubuntu 26.04, with NVIDIA driver branches
580, 590, 595, 615 and 620. Install matching NVIDIA kernel sources (closed
or open as appropriate), running kernel headers, a matching compiler, make,
patch, binutils, kmod and zstd on the host. Vulkan copy tests require a C++
compiler and Vulkan development headers. Consult the [upstream guide](https://github.com/Cinderella-Man/vramshare/blob/v2026.12.20.3/docs/guide.md)
for BIOS, IOMMU passthrough, BAR sizing, driver and Secure Boot prerequisites.
Tool installation and removal have been tested in an Ubuntu 26.04 container.
GPU module compilation and runtime validation remain pending.

## Build and test

```bash
vramshare build "$HOME/vramshare-build"
```

The upstream builder compiles `nvidia-drm.ko` against the running kernel and
matching NVIDIA driver sources, checks the module's version and symbol CRCs,
and writes its build log and manifest to the output directory. Review the
upstream guide's temporary module-loading procedure (step 7), including
stopping the display manager. After loading, verify with:

```bash
cat /sys/module/nvidia_drm/parameters/peer_vidmem_dmabuf
vramshare doctor --test
```

A successful peer copy test is required before proceeding to persistent boot
installation. A reboot returns to the stock driver after the temporary test.

## Persistent boot install (Ubuntu-family)

Follow the [boot installation prerequisites](https://github.com/Cinderella-Man/vramshare/blob/v2026.12.20.3/docs/boot-install.md),
including removing NVIDIA from the early initramfs if necessary and arranging
module signing if Secure Boot is enforced. Then:

```bash
sudo vramshare boot install --dry-run
sudo vramshare boot install --yes
# Reboot when ready.
sudo vramshare boot check
vramshare doctor --test
```

Upstream installs an override for `nvidia-drm`, retains the stock module, and
adds apt/kernel hooks and a boot guard that checks driver compatibility. The
persistent path uses Ubuntu's host packaging conventions. CachyOS may need
its own source/toolchain and boot integration. Restore stock NVIDIA modules
before using this alongside Homelab's `nvidia-p2p-driver` or other driver
patches. The same GPU cannot simultaneously be owned by `open-iov-rs`.

## Mixed vendors and AI workloads

Create a writable checkout of the packaged release for optional builds. Its
Git origin is the upstream GitHub repository, so submodule URLs resolve there:

```bash
vramshare source "$HOME/vramshare-src"
cd "$HOME/vramshare-src"
# AMD helper, when following the AMD guide:
make -C tools/amd
# Or Intel Xe helper, when following the Arc guide:
make -C tools/intel
```

Use the respective upstream guide for loading, checking and unloading these
kernel helpers, and for each workload's required libraries:

- [AMD Radeon](https://github.com/Cinderella-Man/vramshare/blob/v2026.12.20.3/docs/amd.md)
- [Intel Arc](https://github.com/Cinderella-Man/vramshare/blob/v2026.12.20.3/docs/arc.md)
- [NCCL fork](https://github.com/Cinderella-Man/vramshare/blob/v2026.12.20.3/docs/nccl.md) for llama.cpp, PyTorch and vLLM
- [CUDA layer](https://github.com/Cinderella-Man/vramshare/blob/v2026.12.20.3/docs/cuda-layer.md) for programs using stock NCCL

Initialize the relevant upstream Git submodule when building the NCCL fork or
patched llama.cpp. For example, `git submodule update --init tools/nccl-vramshare`.
Build userspace components in the environment where the workload runs and use
the upstream per-process library settings. Existing Homelab AI app images
require separate workload-specific integration to use these libraries.

## Remove

```bash
sudo vramshare boot uninstall --dry-run
sudo vramshare boot uninstall --yes  # if persistent boot install was performed
homelab rm vramshare
```

Unload any optional AMD or Intel helper after stopping its consumers, or reboot.
Reboot after boot uninstall to restore stock NVIDIA driver behavior. Upstream
stores boot configuration in `/etc/vramshare`, module overrides in
`/lib/modules/<kernel>/updates/vramshare`, its recovery copies in
`/var/backups/vramshare` and its installed boot tool in `/usr/local/sbin`.
Homelab removes its managed source under `/opt/homelab/vramshare` and the
`/usr/local/bin/vramshare` launcher. Re-running setup prunes older managed
release checkouts after switching the launcher. User-created source and build
directories are retained. Local upstream docs are available at `$(vramshare path)/docs`.
