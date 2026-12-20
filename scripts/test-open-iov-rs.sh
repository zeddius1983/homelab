#!/usr/bin/env bash
# No GPU or privileged operations. Exercise the version-specific matrix and
# the decisions that guard driver restoration after teardown.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/apps/open-iov-rs/image-setup"
source "$root/apps/open-iov-rs/open-iov-rs-host"

test_ids() {
    local ids
    ids="$(gpu_ids <<'MATRIX'
## 1. Verified on Real Hardware
| 10de:2e12 | DGX Spark |
## 2. Admitted / Experimental — Turing Family
### TU104
| 10de:1ed3 | RTX 2080 |
### TU117
`10de:1f82`, `10de:1f83` (GTX 1650)
## 3. Admitted / Experimental — Ampere Family
| 10de:2204 | RTX 3090 |
## 4. Admitted / Experimental — Ada Lovelace Family
| 10de:2684 | RTX 4090 |
## 5. Admitted / Experimental — Blackwell Family
| 10de:2b85 | RTX 5090 |
## 6. Not Currently Supported
| 10de:ffff | unsupported |
MATRIX
)"
    [[ "$(family_for_id 0x1ed3 "$ids")" == tu102 ]]
    [[ "$(family_for_id 0x1f82 "$ids")" == tu116 ]]
    [[ "$(family_for_id 0x2204 "$ids")" == ga102 ]]
    [[ "$(family_for_id 0x2684 "$ids")" == ad102 ]]
    [[ "$(family_for_id 0x2b85 "$ids")" == gb202 ]]
    [[ -z "$(family_for_id 0x2e12 "$ids")" ]]
    [[ -z "$(family_for_id 0xffff "$ids")" ]]
    ids="$(gpu_ids <<'MATRIX'
## 2. Admitted / Experimental — Ampere Family
| 10de:2204 | RTX 3090 |
## 3. Admitted / Experimental — Ada Lovelace Family
| 10de:2684 | RTX 4090 |
## 4. Admitted / Experimental — Blackwell Family
| 10de:2b85 | RTX 5090 |
MATRIX
)"
    [[ "$(family_for_id 0x2204 "$ids")" == ga102 ]]
    [[ "$(family_for_id 0x2684 "$ids")" == ad102 ]]
    [[ "$(family_for_id 0x2b85 "$ids")" == gb202 ]]
}

test_ids
declare -F load_gpu >/dev/null
declare -F unload_gpu >/dev/null
valid_bdf 0000:81:00.0
if valid_bdf '../../etc/passwd'; then exit 1; fi
for chip in '' 'GB202 ' 'TU10x '; do
    clean_teardown "vgpu_rs: M3.1 ${chip}teardown CLEAN (WPR2_HI=0x00000000)"
done
if clean_teardown 'vgpu_rs: M3.1 teardown CLEAN (WPR2_HI=0x00000001)'; then exit 1; fi
if clean_teardown ''; then exit 1; fi
if clean_teardown $'vgpu_rs: M3.1 teardown CLEAN (WPR2_HI=0x00000000)\nvgpu_rs: M3.1 GB202 teardown FAILED'; then exit 1; fi

# Exercise restoration with isolated state and a fake device, without touching
# real PCI sysfs or the module loader.
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
state="$work"
session="$state/session"
mkdir "$work/device"
echo 0x2204 > "$work/device/device"
echo 1 > "$work/device/boot_vga"
systemctl() { return 0; }
if (check_boot_vga "$work/device" ""); then exit 1; fi
if (check_boot_vga "$work/device" --allow-boot-vga); then exit 1; fi
systemctl() { return 1; }
check_boot_vga "$work/device" --allow-boot-vga
echo 0 > "$work/device/boot_vga"
check_boot_vga "$work/device" ""
boot_id() { echo test-boot; }
device_path() { echo "$work/device"; }
loaded() { return 1; }
driver() { echo unbound; }

write_session 0000:81:00.0 0x2204 unbound pending
if ( restore_gpu 0000:81:00.0 ); then exit 1; fi
[[ -f "$session" ]]
write_session 0000:81:00.0 0x2204 unbound clean
if ( restore_gpu 0000:82:00.0 ); then exit 1; fi
[[ -f "$session" ]]
restore_gpu 0000:81:00.0
[[ ! -e "$session" ]]
echo 'Open-IOV matrix and lifecycle guard tests passed.'
