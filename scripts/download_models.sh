#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
MODELS_DIR="$ROOT_DIR/models"
mkdir -p "$MODELS_DIR"

BASE_URL="https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models"
FILES=(
    "en-fa.tzf.gz"
    "fa.tzf.gz"
    "silero_vad.onnx.gz"
    "tinylid.bin.gz"
)

for gz in "${FILES[@]}"; do
    out="${gz%.gz}"
    if [ ! -f "$MODELS_DIR/$out" ]; then
        if [ ! -f "$MODELS_DIR/$gz" ]; then
            echo "==> Downloading $gz..."
            curl -fL "$BASE_URL/$gz" -o "$MODELS_DIR/$gz"
        fi
        echo "==> Decompressing $gz -> $out..."
        gunzip -kf "$MODELS_DIR/$gz"
    else
        echo "==> $out already exists, skipping."
    fi
done

ls -lh "$MODELS_DIR"
