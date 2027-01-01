#!/usr/bin/env bash
# Runs the GPUI desktop TodoMVC against a local sync server.
# Defaults match core's web example (examples/web-todomvc-sync-cf, `pnpm dev`), so the
# desktop app and the web app share one store. Override with STORE, URL, DATA or CLIENT.
set -euo pipefail
cd "$(dirname "$0")/todo-gpui"
store="${STORE:-rust-demo}"
url="${URL:-ws://localhost:60001/sync}"
data="${DATA:-$PWD/../.data/gpui${CLIENT:+-$CLIENT}}"
run=(cargo run --quiet --bin todo-gpui -- --url "$url" --store "$store" --data "$data")
command -v cargo >/dev/null || { echo 'cargo not found: install rustup (https://rustup.rs); rust/rust-toolchain.toml pins the toolchain.' >&2; exit 127; }
exec "${run[@]}"
