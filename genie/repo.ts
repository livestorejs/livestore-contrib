/**
 * Contrib repository composition helpers.
 *
 * Core's generator (`repos/livestore/genie/`, reached through the core submodule) is the source of
 * truth for shared generator helpers. The exports below override core's with contrib repository
 * identity (catalog, workspace member, package defaults, refs, CI setup), so contrib's package
 * manifests keep importing `../../../genie/repo.ts`.
 */

import {
  checkoutStep,
  installNixStep,
  pnpmStateSetupStep,
  preparedCiRuntimeScriptsDir,
  preparePinnedDevenvStep,
  resolveDevenvStep,
  shellSingleQuote,
  withCiSourceRoot,
} from '../repos/livestore/genie/lib/ci-steps.ts'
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
 * Check out the pinned core submodule. A step rather than `submodules: true` on each checkout so
 * every job using the contrib setup, including the shared PR snapshot pack job whose checkout step
 * core's helper owns, gets the core checkout the same way.
 */
const checkoutCoreSubmoduleStep = {
  name: 'Check out pinned core submodule',
  shell: 'bash',
  run: withCiSourceRoot('git submodule update --init --depth 1 repos/livestore'),
} as const

/** CI helper scripts come from the pinned core checkout; contrib keeps no copies. */
const prepareLivestoreContribCiScriptsStep = {
  name: 'Prepare CI helper scripts',
  shell: 'bash',
  run: [
    'set -euo pipefail',
    `scripts_src=${shellSingleQuote('repos/livestore/genie/ci-scripts')}`,
    `scripts_dst=${shellSingleQuote(preparedCiRuntimeScriptsDir)}`,
    'if [ ! -d "$scripts_src" ]; then',
    '  echo "::error::CI helper script directory is missing from the core submodule: $scripts_src"',
    '  exit 1',
    'fi',
    'rm -rf "$scripts_dst"',
    'mkdir -p "$scripts_dst"',
    'cp -R "$scripts_src/." "$scripts_dst/"',
    'rm -f "$scripts_dst"/*.genie.ts',
    'chmod +x "$scripts_dst"/*.sh',
  ].join('\n'),
} as const

export const livestoreContribSetupStepsAfterCheckout = [
  installNixStep({
    extraConf:
      'extra-substituters = https://cache.nixos.org\nextra-trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=',
  }),
  checkoutCoreSubmoduleStep,
  prepareLivestoreContribCiScriptsStep,
  preparePinnedDevenvStep,
  pnpmStateSetupStep,
  resolveDevenvStep,
] as const

export const livestoreContribSetupSteps = [checkoutStep(), ...livestoreContribSetupStepsAfterCheckout] as const
