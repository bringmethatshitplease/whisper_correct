#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") <input_audio_or_video> [--out <prefix>] [--lang <code>] [--threads N] [--model <size>] [--keep-wav] [--flash|--no-flash] [--] [extra whisper-cli args]

Converts the input to 16kHz mono WAV (unless --keep-wav) and produces TXT/SRT/VTT in ./out

Examples:
  $(basename "$0") input.mp4
  LANGUAGE=ru $(basename "$0") input.m4a --out meeting_2024_09
  MODEL_SIZE=large-v3 $(basename "$0") input.wav --keep-wav
  $(basename "$0") --flash input.m4a             # включить flash-attn без env
  $(basename "$0") input.m4a -- -fa               # альтернативно пробросить напрямую
EOF
}

[[ $# -lt 1 ]] && usage && exit 1

INPUT="$1"; shift
OUT_PREFIX=""
KEEP_WAV=0
EXTRA_ARGS=()
FORCE_FLASH=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --out) OUT_PREFIX="$2"; shift 2 ;;
    --lang) LANGUAGE="$2"; shift 2 ;;
    --threads) THREADS="$2"; shift 2 ;;
    --model) MODEL_SIZE="$2"; shift 2 ;;
    --keep-wav) KEEP_WAV=1; shift ;;
    --flash) FORCE_FLASH=1; shift ;;
    --no-flash) FORCE_FLASH=0; shift ;;
    -h|--help) usage; exit 0 ;;
    --) shift; EXTRA_ARGS=("$@"); break ;;
    *) echo "Unknown arg: $1"; usage; exit 1 ;;
  esac
done

if [[ ! -f "$INPUT" ]]; then
  err "Input file not found: $INPUT"
  exit 1
fi

ensure_dirs
ensure_bins_exist
MODEL_PATH=$(ensure_model)

CLI_BIN="$BUILD_DIR/bin/whisper-cli"
if [[ ! -x "$CLI_BIN" ]]; then
  err "whisper-cli binary not found. Please re-run install script."
  exit 1
fi

mkdir -p "$REPO_ROOT/out" "$REPO_ROOT/tmp/audio"

bn="$(basename "$INPUT")"
base_noext="${bn%.*}"
OUT_PREFIX="${OUT_PREFIX:-$REPO_ROOT/out/$base_noext}"
TMP_WAV="$REPO_ROOT/tmp/audio/${base_noext}.16k.wav"

if [[ $KEEP_WAV -eq 1 && "${INPUT##*.}" == "wav" ]]; then
  WAV_INPUT="$INPUT"
else
  # Check for audio streams first to provide a clear error if silent
  if ! command -v ffprobe >/dev/null 2>&1; then
    err "ffprobe not found. Install via: brew install ffmpeg"
    exit 1
  fi
  audio_streams=$(ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$INPUT" || true)
  if [[ -z "${audio_streams}" ]]; then
    err "No audio streams found in input. The recording appears to be silent."
    err "Tip: ensure microphone/system audio was captured, then retry."
    exit 1
  fi
  note "Extracting/normalizing audio with ffmpeg ..."
  ffmpeg -hide_banner -loglevel error -y -i "$INPUT" -vn -ac 1 -ar 16000 -acodec pcm_s16le "$TMP_WAV"
  WAV_INPUT="$TMP_WAV"
fi

bold "Transcribing: $bn (lang=$LANGUAGE, threads=$THREADS, model=$(basename "$MODEL_PATH"))"
CMD=("$CLI_BIN" -m "$MODEL_PATH" -f "$WAV_INPUT" -osrt -ovtt -otxt -of "$OUT_PREFIX" -l "$LANGUAGE" -t "$THREADS")

# Управление flash-attn: приоритет у флага --flash/--no-flash, затем у env
if [[ "${FORCE_FLASH}" == "1" ]]; then
  CMD+=( -fa )
elif [[ "${FORCE_FLASH}" == "0" ]]; then
  :
elif [[ "${WHISPER_FLASH:-0}" == "1" ]]; then
  CMD+=( -fa )
fi

if (( ${#EXTRA_ARGS[@]:-0} > 0 )); then
  CMD+=( "${EXTRA_ARGS[@]}" )
fi

"${CMD[@]}"

note "Output: ${OUT_PREFIX}.txt | .srt | .vtt"
