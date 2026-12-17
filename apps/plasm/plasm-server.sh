#!/usr/bin/env bash
set -euo pipefail
if [[ ! -x /opt/plasm/bin/qwen4_kfd_serve ]]; then
    gpu="$(cat /etc/plasm-gpu 2>/dev/null || echo unknown)"
    echo "Error: plasm-server is only available for the gfx1151 build (this box was built for '${gpu}')." >&2
    exit 1
fi
export PLASM_MODEL_DIR="${PLASM_MODEL_DIR:-$HOME/models/plasm}"
has_gguf=0
for arg in "$@"; do
    case "$arg" in
        --gguf|--gguf=*) has_gguf=1; break ;;
    esac
done
extra=()
if (( ! has_gguf )); then
    gguf="${PLASM_MODEL_DIR}/qwen4-35b-a3b/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf"
    if [[ ! -f "$gguf" ]]; then
        echo "Error: model shard not found at: $gguf" >&2
        echo "Set PLASM_MODEL_DIR or pass --gguf /path/to/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf" >&2
        exit 1
    fi
    extra+=(--gguf "$gguf")
fi
exec python3 -I /opt/plasm/arch/gfx1151/tools/serve/plasm_openai.py \
    --engine /opt/plasm/bin/qwen4_kfd_serve \
    --udata /opt/plasm/share/unicode-data.cpp \
    "${extra[@]}" \
    "$@"
