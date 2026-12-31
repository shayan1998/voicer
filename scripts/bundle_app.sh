#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Voicer"
APP_BUNDLE="$ROOT_DIR/build/${APP_NAME}.app"
CONTENTS="$APP_BUNDLE/Contents"

echo "==> Building Swift release binary..."
cd "$ROOT_DIR"
swift build -c release

BIN_PATH="$ROOT_DIR/.build/release/${APP_NAME}"
if [ ! -f "$BIN_PATH" ]; then
    echo "Error: Binary not found at $BIN_PATH"
    exit 1
fi

echo "==> Packaging ${APP_NAME}.app..."
rm -rf "$APP_BUNDLE"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources/models"

cp "$BIN_PATH" "$CONTENTS/MacOS/${APP_NAME}"

# Copy uncompressed models into Resources/models
for f in en-fa.tzf fa.tzf silero_vad.onnx tinylid.bin; do
    if [ -f "$ROOT_DIR/models/$f" ]; then
        cp "$ROOT_DIR/models/$f" "$CONTENTS/Resources/models/$f"
    fi
done

cat > "$CONTENTS/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>Voicer</string>
    <key>CFBundleIdentifier</key>
    <string>com.voicer.macos</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Voicer</string>
    <key>CFBundleDisplayName</key>
    <string>Voicer</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>Voicer needs microphone access to transcribe your Persian and English speech locally using TinyASR.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

# Ad-hoc codesign so macOS Accessibility & Microphone permissions persist cleanly
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Done! App bundle created at: $APP_BUNDLE"
