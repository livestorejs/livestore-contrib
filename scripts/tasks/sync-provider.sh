#!/usr/bin/env bash
# The moved sync-provider suites. Usage: sync-provider.sh electric | s2
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

case "${1:-}" in
  electric | s2) ;;
  *) echo "Usage: sync-provider.sh electric|s2" >&2; exit 1 ;;
esac
TEST_SYNC_PROVIDER=$1 pnpm --dir tests/sync-provider exec vitest run src/sync-provider.test.ts "src/$1-specific.test.ts"
