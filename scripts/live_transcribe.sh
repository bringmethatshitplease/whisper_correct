#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [--device <index>] [--lang <code>] [--threads N] [--model <size>] [--preset <p>] [--flash|--no-flash] [--] [extra whisper-stream args]

Defaults: LANGUAGE=$LANGUAGE, THREADS=$THREADS, MODEL_SIZE=$MODEL_SIZE

Examples:
  $(basename "$0")                 # autodetect language, default model
  LANGUAGE=ru $(basename "$0")      # force Russian
  $(basename "$0") --device 1       # use specific mic device index
  $(basename "$0") --preset fast      # small model + низкая задержка
  $(basename "$0") --flash            # включить flash-attn без переменных окружения
  $(basename "$0") -- -fa             # альтернативно: пробросить флаг напрямую
EOF
}

DEVICE_IDX=""
PRESET=""
FORCE_FLASH=""
EXTRA_ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --device) DEVICE_IDX="$2"; shift 2 ;;
    --lang) LANGUAGE="$2"; shift 2 ;;
    --threads) THREADS="$2"; shift 2 ;;
    --model) MODEL_SIZE="$2"; shift 2 ;;
    --preset) PRESET="$2"; shift 2 ;;
    --flash) FORCE_FLASH=1; shift ;;
    --no-flash) FORCE_FLASH=0; shift ;;
    -h|--help) usage; exit 0 ;;
    --) shift; EXTRA_ARGS=("$@"); break ;;
    *) EXTRA_ARGS+=("$1"); shift ;;
  esac
done

ensure_dirs
ensure_bins_exist
apply_preset() {
  # Presets tune model + stream params for latency vs. accuracy
  # You can still override anything via env/flags.
  case "$PRESET" in
    fast)
      # Low latency: smaller model, shorter windows
      [[ -z "${MODEL_SIZE:-}" || "$MODEL_SIZE" == "medium" ]] && MODEL_SIZE="small"
      EXTRA_ARGS+=( --step 1000 --length 4000 --keep 200 -bs 1 -mt 64 -kc )
      ;;
    balanced)
      # Good balance for typical realtime on M-series
      [[ -z "${MODEL_SIZE:-}" ]] && MODEL_SIZE="small"
      EXTRA_ARGS+=( --step 1500 --length 6000 --keep 300 -bs 1 -mt 128 -kc )
      ;;
    accurate)
      # Higher accuracy; requires more headroom
      [[ -z "${MODEL_SIZE:-}" ]] && MODEL_SIZE="medium"
      EXTRA_ARGS+=( --step 2000 --length 8000 --keep 500 -bs 3 -mt 256 -kc )
      ;;
    "") : ;;
    *) note "Unknown preset '$PRESET' (use fast|balanced|accurate)" ;;
  esac

  # Optional flash attention via env var (if supported by Metal backend)
  # Управление flash-attn: приоритет у флага --flash/--no-flash, затем у env
  if [[ "${FORCE_FLASH}" == "1" ]]; then
    EXTRA_ARGS+=( -fa )
  elif [[ "${FORCE_FLASH}" == "0" ]]; then
    :
  elif [[ "${WHISPER_FLASH:-0}" == "1" ]]; then
    EXTRA_ARGS+=( -fa )
  fi
}

apply_preset

MODEL_PATH=$(ensure_model)

STREAM_BIN="$BUILD_DIR/bin/whisper-stream"
if [[ ! -x "$STREAM_BIN" ]]; then
  err "whisper-stream binary not found. Please re-run install script."
  exit 1
fi

CMD=("$STREAM_BIN" -m "$MODEL_PATH" -l "$LANGUAGE" -t "$THREADS")
if [[ -n "$DEVICE_IDX" ]]; then
  CMD+=( -c "$DEVICE_IDX" )
fi
if (( ${#EXTRA_ARGS[@]:-0} > 0 )); then
  CMD+=( "${EXTRA_ARGS[@]}" )
fi

bold "Starting live transcription (lang=$LANGUAGE, threads=$THREADS, model=$(basename "$MODEL_PATH"))"
note "Grant Terminal microphone access if prompted (System Settings > Privacy & Security > Microphone)."
"${CMD[@]}"
