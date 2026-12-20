# open-iov-rs

<p>
  <img alt="Ubuntu: tested" src="https://img.shields.io/badge/-tested-brightgreen?logo=ubuntu&logoColor=E95420">
  <img alt="Linux Mint: untested" src="https://img.shields.io/badge/-untested-lightgrey?logo=linuxmint&logoColor=87CF3E">
  <img alt="CachyOS: untested" src="https://img.shields.io/badge/-untested-lightgrey?logo=cachyos&logoColor=00C2A0">
</p>

[Open-IOV](https://github.com/luke/open-iov-rs) creates NVIDIA mediated GPUs
for KVM guests with fixed VRAM slices. The Homelab app builds the host kernel
module from the upstream release bundle in Distrobox and exports its operator
CLI. Guests use the specified unmodified NVIDIA drivers.

**Experimental kernel software.** GPU takeover can crash the host or lose data.
Use a dedicated GPU and trusted guests. Upstream's formal verification covers
the isolation core and part of the FFI, with other components outside its proof
boundary. See the [upstream verification scope](https://github.com/luke/open-iov-rs/blob/v0.7.0-alpha.3/docs/VERIFICATION_SCOPE.md).

## Requirements

- x86_64 Linux 6.13+ with 4 KiB pages, matching kernel headers, KVM, VFIO/mdev
  support, and translated IOMMU operation. The Ubuntu/Mint and Arch/CachyOS
  images contain the corresponding GCC/Clang build tools. The Ubuntu 26.04 image
  carries GCC 13, 14 and 15 and the build selects the kernel's GCC major when
  available. Older stock kernels on Ubuntu/Mint may require a newer supported
  kernel.
- A dedicated discrete NVIDIA GPU. Upstream 0.7.0-alpha.3 reports successful
  runs on RTX 2080 SUPER Max-Q, RTX 3090 and RTX 5090; its
  [GPU matrix](https://github.com/luke/open-iov-rs/blob/v0.7.0-alpha.3/docs/SUPPORTED_GPUS.md)
  also lists experimental Turing, Ampere, Ada and Blackwell devices.
- Host GSP firmware matching this release, obtained from your distro or NVIDIA
  under its applicable license. The pinned discrete firmware version is
  `570.144`. Install the exact family files shown by `doctor BDF`.
  Homelab does not download or replace host firmware automatically.
- Working `distrobox-host-exec` (including host Flatpak), host sudo, GNU coreutils,
  kmod, flock and psmisc (`fuser` for detecting active VFIO users).
- An enrolled module signing key if the host enforces signatures. Build and
  install, then sign the installed `.ko` on the host using its kernel's
  `scripts/sign-file` and your enrolled key before loading.

DGX Spark/GB10 requires a separate ARM64 unified-memory integration and is
outside this app's initial scope.

The x86_64 module has been compile-verified against Ubuntu HWE
`7.0.0-44-generic`, Ubuntu `7.0.0-48-generic` and Arch `7.3.9-arch1-1` kernel
headers. The full setup and GPU lifecycle were tested on Ubuntu 26.04.1 with
an RTX 3080. Native CachyOS image build, box creation and CLI export passed.
CachyOS kernel compilation and Linux Mint runtime validation remain pending.

## Setup

```bash
homelab setup open-iov-rs
# Or choose an explicit compatible release:
homelab setup open-iov-rs IOV_RELEASE=v0.7.0-alpha.3
open-iov-rs doctor
open-iov-rs install
```

Setup exports the controller. It does not claim a GPU. The image verifies the
release archive against the published SHA256 manifest and includes the prebuilt
Rust object in the DKMS archive. The final module is compiled against the
running host kernel using read-only header mounts. No host Rust compiler or
DKMS is needed.

The picker follows the upstream 0.7.0 release track from alpha.2, whose release
bundles include a matching GPU matrix. The default is pinned to alpha.3.
Re-run `open-iov-rs install` after a kernel upgrade or an image rebuild; the
image version and host-installed version are reported separately.

## GPU lifecycle

Enable IOMMU translation and arrange the dedicated GPU as unbound or bound to
idle `vfio-pci` before using the controller. Stop every host workload or VM
using that GPU. GPU takeover disables ordinary host CUDA/display access on
that device. The controller rejects live NVIDIA/Nouveau bindings. Prepare the
device manually using your host's VFIO configuration. The boot VGA device requires explicit
headless operation: stop the display manager and all GPU consumers, prepare the
device, then pass `--allow-boot-vga`. This can remove access to the physical
console. Maintain SSH or out-of-band access. On the tested headless host,
we also released the firmware framebuffer console and unbound its
`simple-framebuffer` platform driver before detaching the NVIDIA PCI driver.
Identify the actual device and console on your host before doing this.

```bash
lspci -Dnn | grep -i NVIDIA
BDF=0000:81:00.0
open-iov-rs doctor "$BDF"
open-iov-rs load "$BDF"
# Prepared headless boot VGA alternative:
# open-iov-rs load "$BDF" --allow-boot-vga
open-iov-rs status "$BDF"
open-iov-rs create "$BDF" 4g
open-iov-rs create "$BDF" 4g
```

Create prints the UUID and the mdev sysfs path. Attach that path to a KVM/QEMU
guest using an existing VM configuration, for example:

```bash
-device pcie-root-port,id=rp1,slot=1
-device vfio-pci,bus=rp1,sysfsdev=/sys/bus/mdev/devices/<uuid>,display=off
```

Use the upstream-tested NVIDIA guest driver version (Linux `570.144`, Windows
`572.83` for the tested RTX 3090/5090). Guest display output requires a separate
display device. Available profiles depend on the GPU and remaining VRAM;
use `status` to see capacity. The guest kernel must also be compatible with
the pinned driver. Debian 6.1.0-59 backports a four-argument
`pci_resize_resource` API, which breaks compilation of NVIDIA 570.144. The
disposable test guests used Debian 6.1.0-33-cloud-amd64 with the original
three-argument API and the unmodified open NVIDIA kernel module.

Stop the VMs first, then release their slices and unload:

```bash
open-iov-rs remove <uuid-1>
open-iov-rs remove <uuid-2>
open-iov-rs unload "$BDF"
open-iov-rs restore "$BDF"
# For a previously unbound GPU, explicitly request the native driver:
# open-iov-rs restore "$BDF" nvidia
```

The controller records the initial binding and GPU identity for the current
boot. Restore requires a verified clean GSP teardown. Failed loads or uncertain
teardown require a reboot before another claim or restore. If an existing
driver override prevents binding, resolve that host VFIO configuration manually.
No forced unload or automatic reboot is performed. Once restored, the entire
physical GPU can be used by a VM via ordinary managed VFIO PCI passthrough.
The full-device and mediated-device modes are mutually exclusive.

## Hardware validation

On 20 December 2026, Homelab completed the following test on a headless
Ubuntu 26.04.1 host, kernel `7.0.0-48-generic`, with a 10 GiB RTX 3080
(`10de:2206`) and Open-IOV `v0.7.0-alpha.3`.

| Check | Result |
|---|---|
| GSP-RM boot and physical VRAM initialization | 9,926 MiB usable, BAR1 self-test passed |
| Two `pci-4g` mdevs | Distinct contiguous 4 GiB slices |
| Two concurrent Debian 12 KVM guests | Each reported RTX 3080, 4,096 MiB, NVIDIA 570.144 |
| Concurrent CUDA 10-second test | 10,153 and 10,141 verified PTX kernel launches with result readback |
| Live mdev unload guard | Refused while either slice existed |
| Guest shutdown and VRAM scrub | Both VFIO closes clean; both 4 GiB slices scrubbed in about 4.2 s each |
| GSP teardown and native driver restore | WPR2 clear, NVIDIA 620.73.04 reports full 10,240 MiB |

No matching IOMMU faults, vGPU failures or quarantine messages were observed
during these checks. This is a functional test on one GPU with trusted guests.
Windows guests, additional GPU models and kernel-upgrade validation remain open.

## Interaction with other Homelab apps

- `nvidia-p2p-driver` and the normal NVIDIA driver need native GPU ownership.
  Use a separate device for vGPU.
- `nvidia-cdi-service` may retain stale NVIDIA CDI entries until its next
  regeneration. Containers cannot use the GPU while Open-IOV owns it.
- `nvidia-acs-service` changes the PCIe ACS redirect behavior for direct P2P.
  Open-IOV requires translated IOMMU operation. The controller rejects active
  ACS service, IOMMU passthrough and ACS override kernel options. Disable the
  service and restore normal ACS behavior with a reboot before testing.
  An unprivileged `doctor` may have limited access to the journal. Privileged
  `load` checks the ACS service history again.
- Combined operation with `gpu-unlock` is untested.

## Persistence and removal

| Path | Contents |
|---|---|
| `/opt/open-iov-rs/` (image) | Verified release bundle and GPU matrix |
| `${XDG_DATA_HOME:-~/.local/share}/open-iov-rs/` | Temporary compilation and transfer workspace |
| `/var/lib/homelab/open-iov-rs/kernels/<kernel>/` | Root-owned module, operator script, GPU IDs, release and license |
| `/var/lib/homelab/open-iov-rs/session` | Current boot's PCI address, previous binding and teardown state |

The host module lives outside the normal module autoload tree and is loaded
explicitly. It is never activated at boot. A new kernel needs its own build.

```bash
open-iov-rs uninstall
homelab rm open-iov-rs
```

Uninstall refuses while a module or unfinished current-boot session exists.
`homelab rm` removes the box and export only; uninstall host artifacts first.
Guest disks, firmware and VM configurations are managed independently.

See [upstream deployment guide](https://github.com/luke/open-iov-rs/blob/v0.7.0-alpha.3/docs/PRODUCTION_GUIDE.md)
for additional VM configuration, firmware paths and diagnostics.
