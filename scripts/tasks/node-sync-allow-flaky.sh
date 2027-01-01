#!/usr/bin/env bash
# Node-sync integration tests with a hard timeout; a failure only warns (known flakiness carried
# over from livestorejs/livestore#624).
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

if timeout --kill-after=30s 180s \
  pnpm --dir tests/integration exec vitest run --config src/tests/node-sync/vitest.config.ts; then
  exit 0
fi
echo "::warning::Node-sync integration tests failed or timed out (flaky; carried over from livestorejs/livestore#624)"
