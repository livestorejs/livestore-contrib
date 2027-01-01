#!/usr/bin/env bash
# Format-check and lint each Rust example app (each is its own Cargo workspace in rust/examples).
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

for d in rust/examples/*/; do
  # GPUI 0.2.2 does not build on Linux (its xattr 0.2 needs a libc older than tokio allows), so only
  # macOS checks todo-gpui.
  if [ "$d" = rust/examples/todo-gpui/ ] && [ "$(uname)" != Darwin ]; then continue; fi
  (cd "$d" && cargo fmt --all --check && cargo clippy --all-targets --locked -- -D warnings)
done
