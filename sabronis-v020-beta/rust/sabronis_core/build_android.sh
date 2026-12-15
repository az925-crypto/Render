#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
cd "${SCRIPT_DIR}"

if ! command -v cargo-ndk >/dev/null 2>&1; then
  echo "Installing cargo-ndk..."
  cargo install cargo-ndk
fi

rustup target add aarch64-linux-android
cargo ndk -t arm64-v8a -p 24 build --release
mkdir -p "${PROJECT_ROOT}/addons/sabronis_core/bin/android"
cp -f "target/aarch64-linux-android/release/libsabronis_core.so" \
      "${PROJECT_ROOT}/addons/sabronis_core/bin/android/libsabronis_core.arm64.so"
ls -lh "${PROJECT_ROOT}/addons/sabronis_core/bin/android/libsabronis_core.arm64.so"
echo "Built Android arm64-v8a GDExtension successfully!"
