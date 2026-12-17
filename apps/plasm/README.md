# Plasm (pl.asm) — Phase-Locked ASM

<p>
  <img alt="Ubuntu: tested" src="https://img.shields.io/badge/-tested-brightgreen?logo=ubuntu&logoColor=E95420">
  <img alt="Linux Mint: tested" src="https://img.shields.io/badge/-tested-brightgreen?logo=linuxmint&logoColor=87CF3E">
  <img alt="CachyOS: untested" src="https://img.shields.io/badge/-untested-lightgrey?logo=cachyos&logoColor=00C2A0">
</p>

[Plasm (`ROCm/plasm`)](https://github.com/ROCm/plasm) — Phase-Locked ASM `/dev/kfd` AI inference engine for AMD silicon. Runs static, zero-libc x86-64 + AMDGPU assembly engines directly against `/dev/kfd` with no ROCm userspace needed at runtime.

## Install

```bash
homelab setup plasm
```

The setup wizard lets you choose:

- **`PLASM_GPU`** — GPU architecture target:
  - `gfx1151` *(default)*: AMD Strix Halo (Radeon 8060S, RDNA 3.5) — builds both the chunked-prefill CLI engine and persistent OpenAI server (`plasm-server`) with configurable context up to 1M tokens.
  - `gfx1201`: AMD RDNA4 (Radeon AI PRO R9700 / RX 9070 XT) — builds the native `gfx1201` KFD engine (fixed 2K dense KV cache).
- **`PLASM_MAX_SEQ`** — maximum context window for `gfx1151` (ignored on `gfx1201`):
  - `16384` (16K, ~0.8 GiB KV store)
  - `65536` *(default)* (64K, ~3.1 GiB KV store)
  - `262144` (256K, ~12.4 GiB KV store)
  - `1048576` (1M, ~48.6 GiB KV store — requires large GTT)

Scripted example:

```bash
homelab setup plasm PLASM_GPU=gfx1151 PLASM_MAX_SEQ=262144
```

## Model setup

Plasm currently runs the **Qwen4-35B-A3B** `UD-Q4_K_M` GGUF (~21.7 GiB). Place the two shards under `$PLASM_MODEL_DIR` (defaults to `~/models/plasm`):

```text
~/models/plasm/qwen4-35b-a3b/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf
~/models/plasm/qwen4-35b-a3b/Qwen4-35B-A3B-UD-Q4_K_M-00002-of-00002.gguf
```

## Exported commands

| Command | Description |
|---|---|
| `plasm` | One-shot CLI engine (`qwen4_kfd`) |
| `plasm-server` | OpenAI-compatible HTTP server (`127.0.0.1:18563`, `gfx1151` only) |

### Examples

```bash
# One-shot prompt (uses PLASM_MODEL_DIR or ~/models/plasm)
plasm "Explain in two short sentences what a GPU is."

# Custom model directory
PLASM_MODEL_DIR=/mnt/models plasm --model-dir /mnt/models "Hello" 256

# Start OpenAI-compatible server on 127.0.0.1:18563 (gfx1151, logs per-request metrics)
plasm-server

# Custom bind address / port with verbose request-start logging
plasm-server --host 0.0.0.0 --port 8000 --verbose
```

## Notes

- **GTT memory on Strix Halo (`gfx1151`):** Host GTT must hold the 21.7 GiB model weights plus ~48.6 KB per context token (e.g. configure `amdgpu.gttsize` / `ttm.pages_limit` on the kernel command line).
- **Queue-start fault (`exit 3`) on `gfx1151`:** Upstream notes that ~1 in 24 engine starts hits a CPF permission fault on queue creation and exits with status `3`; restarting the command recovers it.
- **Inspecting what a box was built as:** `distrobox enter plasm-box -- cat /etc/plasm-gpu /etc/plasm-max-seq`.
