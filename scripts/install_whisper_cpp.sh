#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [--model <size>] [--no-deps]

Options:
  --model <size>   tiny|base|small|medium|large-v3 (default: $MODEL_SIZE)
  --no-deps        Skip Homebrew dependency installation checks

Environment overrides:
  MODEL_SIZE, THREADS
EOF
}

NO_DEPS=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --model) MODEL_SIZE="$2"; shift 2 ;;
    --no-deps) NO_DEPS=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown arg: $1"; usage; exit 1 ;;
  esac
done

ensure_dirs

maybe_install_deps() {
  [[ $NO_DEPS -eq 1 ]] && return 0
  if ! command -v brew >/dev/null 2>&1; then
    err "Homebrew not found. Install from https://brew.sh and re-run, or run with --no-deps."
    exit 1
  fi
  local pkgs=(cmake ffmpeg sdl2)
  for p in "${pkgs[@]}"; do
    if ! brew ls --versions "$p" >/dev/null 2>&1; then
      note "Installing dependency: $p"
      brew install "$p"
    else
      note "Dependency present: $p"
    fi
  done
}

maybe_install_deps
clone_whisper_cpp
build_whisper_cpp
MODEL_PATH=$(ensure_model)

bold "Installed whisper.cpp"
note "Repo: $WHISPER_DIR"
note "Build: $BUILD_DIR"
note "Model: $MODEL_PATH"
echo
bold "Next steps"
echo "- Live mic transcription:   scripts/live_transcribe.sh"
echo "- Transcribe file to subs:  scripts/transcribe_file.sh <file>"
echo
echo "Tip: Set MODEL_SIZE=small for faster realtime, or LANGUAGE=ru to force Russian."
