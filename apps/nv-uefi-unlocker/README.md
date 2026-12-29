# nv-uefi-unlocker

<p>
  <img alt="Ubuntu: untested" src="https://img.shields.io/badge/-untested-lightgrey?logo=ubuntu&logoColor=E95420">
  <img alt="Linux Mint: untested" src="https://img.shields.io/badge/-untested-lightgrey?logo=linuxmint&logoColor=87CF3E">
  <img alt="CachyOS: untested" src="https://img.shields.io/badge/-untested-lightgrey?logo=cachyos&logoColor=00C2A0">
</p>

[nv-uefi-unlocker](https://github.com/physicsdolphin/nv-uefi-unlocker/blob/v2.2.1/README.en.md)
runs before the operating system starts to unlock tensor throughput on supported
NVIDIA GPUs. The existing [gpu-unlock](../gpu-unlock/README.md) runs later, in
the Linux kernel. Use one unlock method at a time.

## Install

On x86_64 Linux with Bash 4+, GNU coreutils, util-linux, curl and unzip, run as your regular user.
Include `~/.local/bin` in your PATH.

```bash
homelab setup nv-uefi-unlocker
nv-uefi-unlocker --help
```

The dashboard offers release notes and a version picker. Plain CLI setup uses
v2.2.1. To select a different verified bundle, run:

```bash
homelab help nv-uefi-unlocker
homelab setup nv-uefi-unlocker NV_UEFI_RELEASE=v2.2.0
```

The picker also offers v2.3.0-rc6 as an explicit pre-release. Switching versions
changes the tools used for future builds. Existing boot media keeps its own copy.

The unlock takes effect when you boot
the generated EFI program and confirm the unlock.

## Install on an internal disk

The unlock clears when the GPU loses power. Install the loader once and select
it on each boot where you want the unlock. It can hand off to Limine after
confirmation. Your regular boot entry remains available for a normal boot.

Mount an **empty, writable FAT32 data partition** separate from the system
EFI partition. Use `lsblk -o NAME,FSTYPE,PARTTYPE,MOUNTPOINTS` to identify its
mount point. For example, with an RTX 3080 and a data volume mounted at
`/mnt/unlocker`, run from a writable directory on your Linux filesystem.

```bash
nv-uefi-unlocker install /mnt/unlocker 30
```

This builds the folder, checks the mount again, then copies the files to the
selected volume. Homelab accepts GPT Microsoft Basic Data or MBR FAT32
partitions. It leaves partitioning and firmware boot order to you. Restart,
select the volume in the one-time UEFI boot menu and confirm with Space or
Enter. Some firmware only lists removable media for this boot path.

## Prepare a boot folder

Run **one** of these commands from a writable directory.

```bash
nv-uefi-unlocker prepare      # detect local GPUs with nvidia-smi or lspci
nv-uefi-unlocker prepare 30   # RTX 30 series, including RTX 3080
```

Other choices are `16` (experimental GTX 16), `20`, `40` and `all` (RTX 20/30/40).
The builder fetches and verifies GPU-specific inputs as needed. Each successful
run prints the path to a fresh `nv-uefi-boot.XXXXXX` folder in the current directory.

A USB stick is optional. For a one-time trial, copy the folder's **contents**
to an empty FAT32 USB drive so `EFI/BOOT/BOOTX64.EFI` sits under the drive root.
Select it from the firmware's one-time boot menu. The loader waits for confirmation.
Upstream also documents an internal FAT32 data partition separate from the system
EFI partition. Check [compatibility and boot instructions](https://github.com/physicsdolphin/nv-uefi-unlocker/blob/v2.2.1/README.en.md)
for your GPU and Secure Boot configuration before booting.

## Storage and removal

`homelab rm nv-uefi-unlocker` removes the launcher in `~/.local/bin` and the
managed releases under `~/.local/share/nv-uefi-unlocker/`. Prepared folders,
copies on boot media and downloaded inputs in
`${XDG_CACHE_HOME:-~/.cache}/nv-uefi-unlocker/` are yours to keep or delete.
