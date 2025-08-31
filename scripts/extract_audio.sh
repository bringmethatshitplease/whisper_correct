#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") <input_video_or_audio> [--out <wav_path>]

Extracts/normalizes audio to 16kHz mono WAV.
EOF
}

[[ $# -lt 1 ]] && usage && exit 1
INPUT="$1"; shift
OUT=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --out) OUT="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown arg: $1"; usage; exit 1 ;;
  esac
done

if [[ ! -f "$INPUT" ]]; then
  err "Input not found: $INPUT"; exit 1
fi

ensure_dirs
bn="$(basename "$INPUT")"
base_noext="${bn%.*}"
OUT="${OUT:-$REPO_ROOT/tmp/audio/${base_noext}.16k.wav}"
mkdir -p "$(dirname "$OUT")"

if ! command -v ffprobe >/dev/null 2>&1; then
  err "ffprobe not found. Install via: brew install ffmpeg"; exit 1
fi
audio_streams=$(ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$INPUT" || true)
if [[ -z "${audio_streams}" ]]; then
  err "No audio streams found in input. The recording appears to be silent."; exit 1
fi

ffmpeg -hide_banner -loglevel error -y -i "$INPUT" -vn -ac 1 -ar 16000 -acodec pcm_s16le "$OUT"
bold "WAV saved: $OUT"
