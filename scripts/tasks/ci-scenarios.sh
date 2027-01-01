#!/usr/bin/env bash
# The complete scenario verification aggregate (CI's pr/scenarios job): runner, host conformance and
# profile suites, both viewer builds and the Playwright viewer parity suite. Needs Chromium
# (`pnpm run setup:browsers`).
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

pnpm --dir tests/scenarios exec vitest run --config vitest.config.ts
pnpm --dir tests/scenarios viewer:build
pnpm --dir tests/scenarios storybook:build
pnpm --dir tests/scenarios viewer:parity
