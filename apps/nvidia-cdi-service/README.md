# nvidia-cdi-service

<p>
  <img alt="Ubuntu: tested" src="https://img.shields.io/badge/-tested-brightgreen?logo=ubuntu&logoColor=E95420">
  <img alt="Linux Mint: tested" src="https://img.shields.io/badge/-tested-brightgreen?logo=linuxmint&logoColor=87CF3E">
  <img alt="CachyOS: tested" src="https://img.shields.io/badge/-tested-brightgreen?logo=cachyos&logoColor=00C2A0">
</p>

Boot-time systemd service that regenerates the **NVIDIA CDI spec**
(`/etc/cdi/nvidia.yaml`) on every boot so it always matches the currently-installed
GPUs.

This is a **host-only** app: it installs a systemd unit straight to the host and
builds **no container**.

## Why you want this

Distrobox/Podman apps in this repo request GPUs via CDI
(`--device nvidia.com/gpu=all` in their `create_flags`). That works only if
`/etc/cdi/nvidia.yaml` exists and lists the GPUs actually present. Two things
routinely invalidate it:

1. **The spec pins GPUs by UUID + device minors.** Add, remove, or move a card
   (or a PCIe switch re-enumerates) and resolving `nvidia.com/gpu=all` fails with
   `no such device`, so every CDI box refuses to start.
2. **Toolkit ≥ 1.19 emits a `disable-device-node-modification` hook** that fails
   under distrobox (`nvidia-cdi-hook (exit code: 1)`).

This service fixes both at every boot by running:

```
nvidia-ctk cdi generate \
    --disable-hook disable-device-node-modification \
    --output /etc/cdi/nvidia.yaml
```

Podman re-reads the spec on every container `start`, so a fresh spec is enough —
no box recreation is ever needed.

## Requirements

- systemd on the host (Arch/CachyOS, Debian/Ubuntu/Mint, or Fedora).
- **NVIDIA Container Toolkit** (`nvidia-ctk`) — **installed automatically** during `homelab setup nvidia-cdi-service` if missing:
  - Arch / CachyOS: `pacman -S nvidia-container-toolkit`
  - Debian / Ubuntu / Mint: adds NVIDIA's official `libnvidia-container` APT repo + keyring, then installs `nvidia-container-toolkit`
  - Fedora: adds NVIDIA's official `libnvidia-container` RPM repo, then installs `nvidia-container-toolkit`

The unit has `ConditionPathExists=/usr/bin/nvidia-ctk`, so it self-skips at boot on unsupported distros until the toolkit is installed manually.

## Install

```bash
homelab setup nvidia-cdi-service
```

Runs `install.sh` on the host: installs `nvidia-container-toolkit` if missing, copies the unit to `/etc/systemd/system`, `daemon-reload`, and `enable --now`. You'll be prompted for sudo.

## Remove

```bash
homelab rm nvidia-cdi-service
```

Disables and deletes the unit (leaves `nvidia-container-toolkit` and the current `/etc/cdi/nvidia.yaml` in place).

## Files

| Path | What |
|---|---|
| `/etc/systemd/system/nvidia-cdi-service.service` | the boot unit |
| `/etc/cdi/nvidia.yaml` | the spec it regenerates (read by Podman/distrobox) |

## Verify

```bash
systemctl status nvidia-cdi-service
journalctl -u nvidia-cdi-service -b
grep name: /etc/cdi/nvidia.yaml
```

## Related

- `nvidia-acs-service` — boot-time PCIe ACS fix for multi-GPU P2P over a switch.
- `nvidia-p2p-driver` — build/install the GeForce P2P-patched kernel module.
