#!/usr/bin/env bash
# Checks of the map server crate (native/map_mcp): rustfmt, clippy, tests.
#   tools/map_mcp/check.sh [update]   "update" rewrites the sample map of the tests
set -euo pipefail
cd "$(dirname "$0")/../../native/map_mcp"
# Own folder below the target of the game library: it is ignored by git and by syncs.
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$PWD/../rust/target}/map_mcp"
cargo fmt --check
cargo clippy --release --quiet --all-targets -- -D warnings
if [ "${1:-}" = "update" ]; then
	export NIVO_MAP_MCP_UPDATE=1
fi
cargo test --release --quiet
cargo build --release --quiet
echo "    ok"
