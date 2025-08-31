#!/usr/bin/env bash
set -euo pipefail

# Resolve repo paths
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="${SCRIPT_DIR%/scripts}"
VENDOR_DIR="$REPO_ROOT/vendor"
WHISPER_DIR="$VENDOR_DIR/whisper.cpp"
BUILD_DIR="$WHISPER_DIR/build"
MODELS_DIR="$WHISPER_DIR/models"

# Defaults (can be overridden by env)
MODEL_SIZE=${MODEL_SIZE:-medium}        # tiny|base|small|medium|large-v3
LANGUAGE=${LANGUAGE:-auto}              # e.g. auto|ru|en|...
THREADS=${THREADS:-$(sysctl -n hw.ncpu 2>/dev/null || echo 4)}

bold() { printf "\033[1m%s\033[0m\n" "$*"; }
# Log informational messages to stderr so command substitutions don't capture them
note() { printf "[whisper] %s\n" "$*" >&2; }
err()  { printf "[whisper][error] %s\n" "$*" >&2; }

ensure_dirs() {
  # Do NOT pre-create "$MODELS_DIR" because it resides inside the cloned repo.
  mkdir -p "$VENDOR_DIR" "$REPO_ROOT/out" "$REPO_ROOT/tmp"
}

clone_whisper_cpp() {
  if [[ ! -d "$WHISPER_DIR/.git" ]]; then
    note "Cloning whisper.cpp into vendor/ ..."
    git clone --depth 1 https://github.com/ggerganov/whisper.cpp "$WHISPER_DIR"
  fi
}

build_whisper_cpp() {
  note "Configuring + building whisper.cpp (Metal + SDL2) ..."
  cmake -S "$WHISPER_DIR" -B "$BUILD_DIR" \
    -DWHISPER_BUILD_EXAMPLES=ON \
    -DWHISPER_METAL=ON \
    -DWHISPER_SDL2=ON \
    -DCMAKE_BUILD_TYPE=Release
  cmake --build "$BUILD_DIR" -j
}

# Determine expected model filenames (prefer ggml; fallback gguf mapping if repo uses it)
model_filename_candidates() {
  case "$MODEL_SIZE" in
    tiny)      echo "ggml-tiny.bin ggml-tiny.gguf" ;;
    base)      echo "ggml-base.bin ggml-base.gguf" ;;
    small)     echo "ggml-small.bin ggml-small.gguf" ;;
    medium)    echo "ggml-medium.bin ggml-medium.gguf" ;;
    large|large-v2) echo "ggml-large.bin ggml-large.gguf" ;;
    large-v3)  echo "ggml-large-v3.bin ggml-large-v3.gguf" ;;
    *) err "Unknown MODEL_SIZE '$MODEL_SIZE'"; exit 1 ;;
  esac
}

detect_model_path() {
  local cands; cands=$(model_filename_candidates)
  for f in $cands; do
    if [[ -f "$MODELS_DIR/$f" ]]; then
      printf "%s" "$MODELS_DIR/$f"
      return 0
    fi
  done
  return 1
}

download_model() {
  note "Downloading model ($MODEL_SIZE) via whisper.cpp scripts ..."
  if [[ -x "$MODELS_DIR/download-ggml-model.sh" ]]; then
    (cd "$MODELS_DIR" && bash ./download-ggml-model.sh "$MODEL_SIZE") 1>&2
  elif [[ -x "$MODELS_DIR/download-gguf-model.sh" ]]; then
    (cd "$MODELS_DIR" && bash ./download-gguf-model.sh "$MODEL_SIZE") 1>&2
  elif [[ -x "$WHISPER_DIR/models/download-ggml-model.sh" ]]; then
    (cd "$WHISPER_DIR/models" && bash ./download-ggml-model.sh "$MODEL_SIZE") 1>&2
  elif [[ -x "$WHISPER_DIR/models/download-gguf-model.sh" ]]; then
    (cd "$WHISPER_DIR/models" && bash ./download-gguf-model.sh "$MODEL_SIZE") 1>&2
  else
    err "Model download scripts not found. Open whisper.cpp/models and run the appropriate downloader manually."
    exit 1
  fi
}

ensure_model() {
  if ! mp=$(detect_model_path); then
    download_model
    mp=$(detect_model_path || true)
  fi
  if [[ -z "${mp:-}" ]]; then
    err "Model '$MODEL_SIZE' not found after download."
    exit 1
  fi
  printf "%s\n" "$mp"
}

ensure_bins_exist() {
  local cli_bin="$BUILD_DIR/bin/whisper-cli"
  local stream_bin="$BUILD_DIR/bin/whisper-stream"
  if [[ ! -x "$cli_bin" || ! -x "$stream_bin" ]]; then
    build_whisper_cpp
  fi
}
