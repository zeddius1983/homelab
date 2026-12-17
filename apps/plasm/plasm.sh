#!/usr/bin/env bash
set -euo pipefail
export PLASM_MODEL_DIR="${PLASM_MODEL_DIR:-$HOME/models/plasm}"
exec /opt/plasm/bin/qwen4_kfd "$@"
