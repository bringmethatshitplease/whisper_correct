Whisper Local (macOS) — Offline Transcription

What this repo gives you
- Offline transcription using whisper.cpp with Metal acceleration on macOS.
- Live mic transcription in terminal (realtime-ish).
- File/video transcription to TXT/SRT/VTT.
- Defaults: language autodetect with easy override to Russian.

Requirements
- macOS (Apple Silicon recommended; tested path targets M-series).
- Homebrew + packages: `cmake`, `ffmpeg`, `sdl2`.

Quick start
1) Install and build whisper.cpp (+download a model):
   - `bash scripts/install_whisper_cpp.sh` (defaults: MODEL_SIZE=medium)
   - Choose faster model for live: `MODEL_SIZE=small bash scripts/install_whisper_cpp.sh`
   - Or highest quality model: `MODEL_SIZE=large-v3 bash scripts/install_whisper_cpp.sh`
   Note: Build includes Metal and SDL2 to enable the live `whisper-stream` binary.

2) Live transcription (microphone):
   - `bash scripts/live_transcribe.sh` (language autodetect)
   - Force Russian: `LANGUAGE=ru bash scripts/live_transcribe.sh`
   - Select mic device index: `bash scripts/live_transcribe.sh --device 1`
   - Presets:
     - Fast: `bash scripts/live_transcribe.sh --preset fast` (small model, low latency)
     - Balanced: `bash scripts/live_transcribe.sh --preset balanced`
     - Accurate: `bash scripts/live_transcribe.sh --preset accurate` (more compute)
   Under the hood this uses `vendor/whisper.cpp/build/bin/whisper-stream`.
   Note: If prompted, allow Terminal microphone access in System Settings → Privacy & Security → Microphone.

3) Transcribe file → subtitles:
   - `bash scripts/transcribe_file.sh path/to/input.mp4`
   - Output goes to `./out/<basename>.{txt,srt,vtt}`
   - Force Russian: `LANGUAGE=ru bash scripts/transcribe_file.sh input.m4a`
   - Keep existing WAV (skip re-encode): `bash scripts/transcribe_file.sh input.wav --keep-wav`

Config (env vars)
- `MODEL_SIZE` (tiny|base|small|medium|large-v3). Default: `medium`.
- `LANGUAGE` (auto|ru|en|...). Default: `auto` (autodetect).
- `THREADS` (int). Default: number of CPU cores.
- `WHISPER_FLASH` (0|1). If `1`, adds `-fa` to enable flash attention when supported by the Metal backend (can speed up on newer M-series).

Where things live
- Whisper sources: `vendor/whisper.cpp`
- Build artifacts: `vendor/whisper.cpp/build`
- Models: `vendor/whisper.cpp/models`
- Outputs: `out/`
- Temp WAVs: `tmp/audio/`

Tips for Mac M4 24GB
- Live/transcription speed balance: `small` or `medium` for realtime; `large-v3` for max quality (slower, uses more RAM).
- You can switch models any time: set `MODEL_SIZE=...` on any command.

Realtime optimization tips
- Prefer smaller models for live: `small` (or `base` for very low latency). `medium` is often borderline unless you increase step/length.
- Use presets or tune `whisper-stream` flags:
  - `--step` 1000–2000 ms: how often to run.
  - `--length` 4000–8000 ms: window size. Bigger improves context, costs compute.
  - `--keep` ~200–500 ms: overlap to avoid word splits.
  - `-kc` to keep context between chunks (stabilizes text).
  - `-bs 1` for greedy (fast). Increase for accuracy at cost of latency.
  - `-fa` to enable flash attention (set `WHISPER_FLASH=1`) if supported.
- If you see “cannot process audio fast enough, dropping audio …”:
  - Reduce model: `MODEL_SIZE=small`.
  - Increase `--step` or decrease `--length`.
  - Ensure GPU is used (Metal is on by default in our build). Try `-fa`.
  - Limit language to skip auto-detect: set `LANGUAGE=en` (or your target).
  - Close other heavy apps to free GPU/CPU.

Batch transcription optimization
- Use `--` to pass extra flags to `whisper-cli`, e.g. flash attention: `scripts/transcribe_file.sh input.m4a -- -fa`.
- Consider quantized models to reduce encoder time (see whisper.cpp quantize tools: q5_0/q8_0). Quality may slightly drop.
   - Example (after build): `vendor/whisper.cpp/build/bin/quantize vendor/whisper.cpp/models/ggml-medium.bin vendor/whisper.cpp/models/ggml-medium-q5_0.bin q5_0`
   - Then run with `MODEL_SIZE=medium` but point `--model` directly if needed.

Troubleshooting
- Missing Homebrew: install from https://brew.sh then re-run install script.
- Missing dependencies: `brew install cmake ffmpeg sdl2`.
- Microphone not working: check input device index with `--device` and grant mic permission.
- Model download script varies across whisper.cpp versions. Our scripts try both ggml/gguf downloaders. If download fails, run the appropriate script inside `vendor/whisper.cpp/models` manually.

License
- This repo contains only wrapper scripts/README. `whisper.cpp` is cloned into `vendor/` and retains its own license.
