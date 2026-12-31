#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
export PATH="/opt/homebrew/bin:$HOME/.cargo/bin:$PATH"

if [ ! -d "$ROOT_DIR/vendor/tinyasr/src" ]; then
    echo "==> Cloning TinyASR source..."
    mkdir -p "$ROOT_DIR/vendor"
    git clone --depth 1 --filter=blob:none --no-checkout https://github.com/dkaraush/tinyasr.git "$ROOT_DIR/vendor/tinyasr"
    cd "$ROOT_DIR/vendor/tinyasr"
    git sparse-checkout set --no-cone '/*' '!/web' '!/models' '!/assets' '!/test*'
    git checkout
fi

cd "$ROOT_DIR/vendor/tinyasr"
echo "==> Building libtinyasr.a (release, c-api)..."
cargo build --release --features c-api

ls -lh target/release/libtinyasr.a
