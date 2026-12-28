/**
 * Contrib config generator runner.
 *
 *   bun genie/generate.ts          regenerate every `*.genie.ts` target
 *   bun genie/generate.ts --check  fail (listing stale files) if any target is out of date
 *
 * Runs core's `runGenie` (`repos/livestore/genie/lib/runner.ts`) over this repository's root, so
 * contrib renders with the same contract as core. Sources under `repos/` belong to the core
 * checkout and are never rendered here; `target/` holds Rust build output.
 */

import path from 'node:path'
import { fileURLToPath } from 'node:url'

import { runGenie } from '../repos/livestore/genie/lib/runner.ts'

await runGenie({
  root: path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..'),
  check: process.argv.includes('--check'),
  regenerateHint: 'devenv tasks run genie:run',
  extraSkippedDirs: ['target'],
})
