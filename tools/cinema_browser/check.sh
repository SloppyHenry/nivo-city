#!/usr/bin/env bash
# Checks of the cinema browser crate (native/cinema_browser): rustfmt, clippy, tests.
# The first run downloads Chromium (CEF), so tools/check.sh does not call this.
set -euo pipefail
cd "$(dirname "$0")/../../native/cinema_browser"
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$PWD/target}"
cargo fmt --check
cargo clippy --release --quiet --all-targets -- -D warnings
cargo test --release --quiet
echo "    ok"
