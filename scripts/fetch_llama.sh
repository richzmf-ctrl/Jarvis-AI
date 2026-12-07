#!/usr/bin/env bash
# Fetches the llama.cpp iOS XCFramework (Metal-enabled) into Vendor/llama.xcframework.
# 1) Tries the official prebuilt release asset for the pinned tag.
# 2) Falls back to building it from source with llama.cpp's build-xcframework.sh (macOS + Xcode required).
set -euo pipefail
TAG="${LLAMA_TAG:-b13044}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/Vendor"
mkdir -p "$DEST"
if [ -d "$DEST/llama.xcframework" ]; then echo "llama.xcframework already present"; exit 0; fi
TMP="$(mktemp -d)"
URL="https://github.com/ggml-org/llama.cpp/releases/download/${TAG}/llama-${TAG}-xcframework.zip"
echo "Downloading $URL"
if curl -fL --retry 3 -o "$TMP/llama.zip" "$URL"; then
  unzip -q "$TMP/llama.zip" -d "$TMP/x"
  FW="$(find "$TMP/x" -type d -name 'llama.xcframework' | head -1)"
  cp -R "$FW" "$DEST/"
else
  echo "Prebuilt XCFramework unavailable; building llama.cpp ${TAG} from source (ios-device only)"
  git clone --depth 1 --branch "$TAG" https://github.com/ggml-org/llama.cpp "$TMP/llama.cpp"
  (cd "$TMP/llama.cpp" && ./build-xcframework.sh ios-device)
  cp -R "$TMP/llama.cpp/build-apple/llama.xcframework" "$DEST/"
fi
echo "Installed:"; ls "$DEST/llama.xcframework"
echo "$TAG" > "$DEST/LLAMA_TAG"
