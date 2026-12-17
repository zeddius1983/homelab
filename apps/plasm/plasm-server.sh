#!/usr/bin/env bash
set -euo pipefail
if [[ ! -x /opt/plasm/bin/qwen4_kfd_serve ]]; then
    gpu="$(cat /etc/plasm-gpu 2>/dev/null || echo unknown)"
    echo "Error: plasm-server is only available for the gfx1151 build (this box was built for '${gpu}')." >&2
    exit 1
fi

model_dir_set=0
[[ -n "${PLASM_MODEL_DIR:-}" ]] && model_dir_set=1

gguf_arg=""
show_help=0
args=("$@")
for ((i = 0; i < ${#args[@]}; i++)); do
    case "${args[i]}" in
        -h|--help) show_help=1 ;;
        --gguf)
            if (( i + 1 < ${#args[@]} )); then
                gguf_arg="${args[i+1]}"
                ((++i))
            fi ;;
        --gguf=*)
            gguf_arg="${args[i]#--gguf=}" ;;
    esac
done

extra=()
if (( show_help )); then
    [[ -z "$gguf_arg" ]] && extra=(--gguf /dev/null)
elif [[ -n "$gguf_arg" ]]; then
    if (( ! model_dir_set )); then
        gguf_dir="$(dirname "$gguf_arg")"
        if [[ "$(basename "$gguf_dir")" == "qwen4-35b-a3b" ]]; then
            export PLASM_MODEL_DIR
            PLASM_MODEL_DIR="$(dirname "$gguf_dir")"
        else
            echo "Error: --gguf only sets tokenizer metadata; the engine loads weights from \$PLASM_MODEL_DIR/qwen4-35b-a3b/." >&2
            echo "Set PLASM_MODEL_DIR explicitly, or pass a shard inside a qwen4-35b-a3b/ directory." >&2
            exit 1
        fi
    fi
else
    export PLASM_MODEL_DIR="${PLASM_MODEL_DIR:-$HOME/models/plasm}"
    gguf="${PLASM_MODEL_DIR}/qwen4-35b-a3b/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf"
    if [[ ! -f "$gguf" ]]; then
        echo "Error: model shard not found at: $gguf" >&2
        echo "Set PLASM_MODEL_DIR to the directory containing qwen4-35b-a3b/." >&2
        exit 1
    fi
    extra+=(--gguf "$gguf")
fi

exec python3 -I /opt/plasm/bin/plasm_serve.py \
    --engine /opt/plasm/bin/qwen4_kfd_serve \
    --udata /opt/plasm/share/unicode-data.cpp \
    "${extra[@]}" \
    "$@"
