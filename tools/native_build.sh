#!/usr/bin/env bash
# Baut die Rust-Erweiterung (native/rust) und legt die Bibliothek nach native/bin.
# Ohne cargo wird nichts gebaut; das Spiel nutzt dann die GDScript-Fassungen.
#   tools/native_build.sh           Release für diesen Rechner
#   tools/native_build.sh --check   zusätzlich rustfmt, clippy und Rust-Tests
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
mkdir -p ../bin
case "$(uname -s)" in
  Darwin) cp target/release/libnivo_city_native.dylib ../bin/ ;;
  Linux) cp target/release/libnivo_city_native.so "../bin/libnivo_city_native.$(uname -m | sed 's/aarch64/arm64/').so" ;;
  MINGW* | MSYS*) cp target/release/nivo_city_native.dll ../bin/ ;;
esac
echo "    ok"
