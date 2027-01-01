#!/usr/bin/env bash
# Runs the terminal TodoMVC against a local sync server.
# Defaults match core's web example (examples/web-todomvc-sync-cf, `pnpm dev`), so the
# TUI and the web app share one store. Override with STORE, URL, DATA or CLIENT.
set -euo pipefail
cd "$(dirname "$0")/todo-tui"
store="${STORE:-rust-demo}"
url="${URL:-ws://localhost:60001/sync}"
data="${DATA:-$PWD/../.data/tui${CLIENT:+-$CLIENT}}"
run=(cargo run --quiet --bin todo -- --url "$url" --store "$store" --data "$data")
command -v cargo >/dev/null || { echo 'cargo not found: install rustup (https://rustup.rs); rust/rust-toolchain.toml pins the toolchain.' >&2; exit 127; }
exec "${run[@]}"
