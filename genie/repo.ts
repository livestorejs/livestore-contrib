/**
 * Contrib repository composition helpers.
 *
 * Core's generator (`repos/livestore/genie/`, reached through the core submodule) is the source of
 * truth for shared generator helpers. The exports below override core's with contrib repository
 * identity (catalog, workspace member, package defaults, refs, CI setup), so contrib's package
 * manifests keep importing `../../../genie/repo.ts`.
 */

import { readFileSync } from 'node:fs'

import { checkoutStep, installNixStep } from '../repos/livestore/genie/lib/ci-steps.ts'
import {
  playwrightSteps,
  pnpmInstallSteps,
  toolchainSteps,
  workspacePathStep,
} from '../repos/livestore/genie/lib/ci-toolchain.ts'
import { jsonArtifact } from '../repos/livestore/genie/lib/core.ts'
import type { PnpmPackageClosureConfig, WorkspaceIdentity } from '../repos/livestore/genie/lib/package-json.ts'
import {
  livestorePackageDefaults as coreLivestorePackageDefaults,
  utilsEffectPeerDeps,
} from '../repos/livestore/genie/repo.ts'
import { catalog as contribCatalog } from './external.ts'
import { CONTRIB_REPO_NAME, packageJson as contribPackageJson } from './workspace.ts'

export * from '../repos/livestore/genie/repo.ts'
export { checkoutStep }
export { runTask } from '../repos/livestore/genie/lib/ci-toolchain.ts'
export { githubLabels, type LabelDef } from '../repos/livestore/genie/lib/config-files.ts'
export { jsonArtifact, textFileArtifact, type GenieOutput } from '../repos/livestore/genie/lib/core.ts'
export { CONTRIB_REPO_NAME }

export const workspaceMember = (
  memberPath: string,
  pnpmPackageClosure: PnpmPackageClosureConfig = {},
): WorkspaceIdentity => ({
  repoName: CONTRIB_REPO_NAME,
  memberPath,
  pnpmPackageClosure,
})

export const catalog = contribCatalog

export const packageJson = contribPackageJson

/** Resolve contrib-owned Effect development and peer dependencies from the composed catalog. */
export const effectDevDeps = (...additionalDeps: Parameters<typeof contribCatalog.pick>) =>
  contribCatalog.pick(...utilsEffectPeerDeps, ...additionalDeps)

export const getUtilsPeerDeps = () => contribCatalog.peers(...utilsEffectPeerDeps)

export const githubRepositorySettings = <const TSettings extends Record<string, unknown>>(settings: TSettings) =>
  jsonArtifact({ data: settings })

/** Solid JSX configuration */
export const solidJsx = { jsx: 'preserve' as const, jsxImportSource: 'solid-js' }

export const livestorePackageDefaults = {
  ...coreLivestorePackageDefaults,
  repository: { type: 'git', url: 'git+https://github.com/livestorejs/livestore-contrib.git' },
}

export const refs = {
  adapterCloudflare: { path: '../../../repos/livestore/packages/@livestore/adapter-cloudflare' },
  adapterExpo: { path: '../adapter-expo' },
  adapterNode: { path: '../adapter-node' },
  adapterWeb: { path: '../../../repos/livestore/packages/@livestore/adapter-web' },
  cli: { path: '../cli' },
  common: { path: '../../../repos/livestore/packages/@livestore/common' },
  commonCf: { path: '../../../repos/livestore/packages/@livestore/common-cf' },
  devtoolsExpo: { path: '../devtools-expo' },
  effectPlaywright: { path: '../../../repos/livestore/packages/@livestore/effect-playwright' },
  frameworkToolkit: { path: '../../../repos/livestore/packages/@livestore/framework-toolkit' },
  graphql: { path: '../graphql' },
  livestore: { path: '../../../repos/livestore/packages/@livestore/livestore' },
  peerDeps: { path: '../../../repos/livestore/packages/@livestore/peer-deps' },
  react: { path: '../../../repos/livestore/packages/@livestore/react' },
  solid: { path: '../solid' },
  sqliteWasm: { path: '../../../repos/livestore/packages/@livestore/sqlite-wasm' },
  svelte: { path: '../svelte' },
  syncCf: { path: '../../../repos/livestore/packages/@livestore/sync-cf' },
  syncElectric: { path: '../sync-electric' },
  syncS2: { path: '../sync-s2' },
  utils: { path: '../../../repos/livestore/packages/@livestore/utils' },
  utilsDev: { path: '../../../repos/livestore/packages/@livestore/utils-dev' },
  waSqlite: { path: '../../../repos/livestore/packages/@livestore/wa-sqlite' },
  webmesh: { path: '../../../repos/livestore/packages/@livestore/webmesh' },
} as const

/**
 * Toolchain CI installs. `.bun-version` is contrib's single Bun pin (the Dockerfile and
 * `scripts/bootstrap.sh` check against it); Node 24 runs vitest, Playwright, wrangler and npm
 * publishing. pnpm is the exact `package.json#packageManager`.
 */
export const ciToolchain = {
  node: '24',
  bun: readFileSync(new URL('../.bun-version', import.meta.url), 'utf8').trim(),
} as const

/**
 * Check out the pinned core submodule. A step rather than `submodules: true` on each checkout so
 * every job using the contrib setup, including the shared PR snapshot pack job whose checkout step
 * core's helper owns, gets the core checkout the same way.
 */
const checkoutCoreSubmoduleStep = {
  name: 'Check out pinned core submodule',
  run: 'git submodule update --init --depth 1 repos/livestore',
} as const

/**
 * Setup steps for contrib CI jobs after checkout: the core submodule, Node, Bun, the exact pnpm, the
 * cached pnpm store (keyed by the root and Discord bot lockfiles), a frozen install and the workspace
 * binaries on PATH. No Nix: jobs run root package.json scripts, as contributors do.
 */
export const livestoreContribSetupStepsAfterCheckout = [
  checkoutCoreSubmoduleStep,
  ...toolchainSteps(ciToolchain),
  ...pnpmInstallSteps({ lockfiles: ['pnpm-lock.yaml', 'apps/discord-bot/pnpm-lock.yaml'] }),
  workspacePathStep(['scripts/bin', 'node_modules/.bin']),
] as const

export const livestoreContribSetupSteps = [checkoutStep(), ...livestoreContribSetupStepsAfterCheckout] as const

/** Checkout, the core submodule and the toolchain, without a workspace install (for `pnpm run` alone). */
export const livestoreContribToolchainSteps = [
  checkoutStep(),
  checkoutCoreSubmoduleStep,
  ...toolchainSteps(ciToolchain),
] as const

/**
 * Chromium for the scenario viewer's Playwright suites, from the Playwright version the workspace
 * installs (`pnpm run setup:browsers` locally).
 */
export const contribPlaywrightSteps = playwrightSteps({
  playwrightVersion: contribCatalog['@playwright/test'],
  installFrom: 'tests/scenarios',
})

/**
 * Nix, only for `discord-bot:nix:check`: it builds the Discord bot's immutable package from
 * `apps/discord-bot/flake.nix`, which has no non-Nix equivalent.
 */
export const contribNixStep = installNixStep({
  extraConf:
    'extra-substituters = https://cache.nixos.org\nextra-trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=',
})

/**
 * The Rust toolchain `rust/rust-toolchain.toml` pins (rustup is preinstalled on the runner images;
 * install it if not), plus libclang, which bindgen needs to generate rusqlite's `session` bindings.
 */
export const rustToolchainSteps = [
  {
    name: 'Install Rust toolchain',
    'working-directory': 'rust',
    run: [
      'if ! command -v rustup >/dev/null; then',
      "  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path --default-toolchain none",
      '  echo "$HOME/.cargo/bin" >> "$GITHUB_PATH"',
      '  export PATH="$HOME/.cargo/bin:$PATH"',
      'fi',
      'rustup toolchain install',
      'cargo --version',
    ].join('\n'),
  },
  {
    name: 'Install libclang',
    run: 'sudo apt-get update && sudo apt-get install --yes --no-install-recommends libclang-dev',
  },
] as const
