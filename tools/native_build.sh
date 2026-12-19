#!/usr/bin/env bash
# Builds the Rust extension (native/rust) and puts the library into native/bin.
# Without cargo nothing is built; the game then uses the GDScript versions.
#   tools/native_build.sh           release for this machine
#   tools/native_build.sh --check   additionally rustfmt, clippy and Rust tests
set -euo pipefail
cd "$(dirname "$0")/../native/rust"
if ! command -v cargo >/dev/null; then
  echo "    übersprungen (cargo nicht installiert)"
  exit 0
fi
if [ "${1:-}" = "--check" ]; then
  cargo fmt --check
  cargo clippy --release --quiet --all-targets -- -D warnings
  cargo test --release --quiet
fi
cargo build --release --quiet
TARGET_DIR="$(cargo metadata --no-deps --format-version 1 | sed -n 's/.*"target_directory":"\([^"]*\)".*/\1/p' | sed 's/\\\\/\//g')"
TARGET_DIR="${TARGET_DIR:-target}"
mkdir -p ../bin
case "$(uname -s)" in
  Darwin) cp "$TARGET_DIR/release/libnivo_city_native.dylib" ../bin/ && codesign -f -s - ../bin/libnivo_city_native.dylib ;;
  Linux) cp "$TARGET_DIR/release/libnivo_city_native.so" "../bin/libnivo_city_native.$(uname -m | sed 's/aarch64/arm64/').so" ;;
  MINGW* | MSYS*) cp "$TARGET_DIR/release/nivo_city_native.dll" ../bin/ ;;
esac
echo "    ok"
