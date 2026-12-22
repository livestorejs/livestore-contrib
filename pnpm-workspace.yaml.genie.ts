import { catalog, contribCoreReleaseVersion } from './genie/external.ts'
import { commonPnpmPolicySettings, pnpmWorkspaceYaml, repoPnpmAllowBuilds } from './genie/repo.ts'
import { rootWorkspaceExtraMembers, rootWorkspacePackages } from './package.json.genie.ts'

/** Contrib replaces core's peer allowances with its own `contribPeerDependencyRules` below. */
const { peerDependencyRules: _corePeerDependencyRules, ...contribPnpmPolicySettings } = commonPnpmPolicySettings

/**
 * Dedupe the Effect v4 family to the catalog inherited from core across the
 * workspace. Overriding also rewrites the recorded peer ranges to exact
 * versions in the lockfile.
 */
const effectDedupeOverrides = catalog.pick(
  'effect',
  '@effect/ai-openai',
  '@effect/platform-browser',
  '@effect/platform-bun',
  '@effect/platform-node',
  '@effect/platform-node-shared',
  '@effect/opentelemetry',
  '@effect/vitest',
  'vitest',
)

/** Validate the examples against the composed source cohort without changing their copyable manifests. */
const workspacePackageOverrides = {
  '@livestore/adapter-cloudflare': 'link:repos/livestore/packages/@livestore/adapter-cloudflare',
  '@livestore/adapter-expo': 'link:packages/@livestore/adapter-expo',
  '@livestore/adapter-node': 'link:packages/@livestore/adapter-node',
  '@livestore/adapter-web': 'link:repos/livestore/packages/@livestore/adapter-web',
  '@livestore/cli': 'link:packages/@livestore/cli',
  '@livestore/common': 'link:repos/livestore/packages/@livestore/common',
  '@livestore/common-cf': 'link:repos/livestore/packages/@livestore/common-cf',
  '@livestore/devtools-expo': 'link:packages/@livestore/devtools-expo',
  '@livestore/effect-playwright': 'link:repos/livestore/packages/@livestore/effect-playwright',
  '@livestore/framework-toolkit': 'link:repos/livestore/packages/@livestore/framework-toolkit',
  '@livestore/graphql': 'link:packages/@livestore/graphql',
  '@livestore/livestore': 'link:repos/livestore/packages/@livestore/livestore',
  '@livestore/peer-deps': 'link:repos/livestore/packages/@livestore/peer-deps',
  '@livestore/react': 'link:repos/livestore/packages/@livestore/react',
  '@livestore/solid': 'link:packages/@livestore/solid',
  '@livestore/sqlite-wasm': 'link:repos/livestore/packages/@livestore/sqlite-wasm',
  '@livestore/svelte': 'link:packages/@livestore/svelte',
  '@livestore/sync-cf': 'link:repos/livestore/packages/@livestore/sync-cf',
  '@livestore/sync-electric': 'link:packages/@livestore/sync-electric',
  '@livestore/sync-s2': 'link:packages/@livestore/sync-s2',
  '@livestore/utils': 'link:repos/livestore/packages/@livestore/utils',
  '@livestore/utils-dev': 'link:repos/livestore/packages/@livestore/utils-dev',
  '@livestore/wa-sqlite': 'link:repos/livestore/packages/@livestore/wa-sqlite',
  '@livestore/webmesh': 'link:repos/livestore/packages/@livestore/webmesh',
} as const

/** Published core cohort consumed transitively by the deliberately external DevTools artifact. */
const coreDevReleaseCohort = [
  `@livestore/adapter-web@${contribCoreReleaseVersion}`,
  `@livestore/common-cf@${contribCoreReleaseVersion}`,
  `@livestore/common@${contribCoreReleaseVersion}`,
  `@livestore/devtools-vite@${contribCoreReleaseVersion}`,
  `@livestore/sqlite-wasm@${contribCoreReleaseVersion}`,
  `@livestore/utils@${contribCoreReleaseVersion}`,
  `@livestore/wa-sqlite@${contribCoreReleaseVersion}`,
  `@livestore/webmesh@${contribCoreReleaseVersion}`,
] as const

/**
 * Peer ranges the workspace knowingly resolves outside of. `ioredis`: Effect v4's
 * `@effect/platform-node` peers `ioredis: ^5.7.0` while it resolves transitively; nothing in contrib
 * depends on it directly.
 */
const contribPeerDependencyRules = {
  allowedVersions: {
    ioredis: '>=5.6.1',
    /**
     * The catalog and existing examples pin Vite 7.3.1, while published DevTools 0.5.1
     * requires Vite ^8.2.2. Keep both dependency trees rather than claiming the catalog
     * satisfies that peer; the examples-build CI lane verifies the actual consuming applications.
     */
    vite: '>=7.3.1',
    /**
     * The catalog carries a newer OpenTelemetry line than `@effect/opentelemetry` declares peers for.
     * The overrides above collapse the workspace onto the catalog's versions, which is what makes the
     * exporter types line up; these ranges accept that resolution rather than the older peer floor.
     */
    '@opentelemetry/api': '>=1.9.0',
    '@opentelemetry/core': '>=2.2.0',
    '@opentelemetry/resources': '>=2.2.0',
    '@opentelemetry/sdk-trace-base': '>=2.2.0',
  },
}

export default pnpmWorkspaceYaml.root({
  packages: rootWorkspacePackages,
  repoName: 'livestore-contrib',
  extraMembers: rootWorkspaceExtraMembers,
  ...contribPnpmPolicySettings,
  minimumReleaseAgeExclude: [
    ...contribPnpmPolicySettings.minimumReleaseAgeExclude,
    ...(contribCoreReleaseVersion.includes('-dev.') === true ? coreDevReleaseCohort : []),
  ],
  peerDependencyRules: contribPeerDependencyRules,
  injectWorkspacePackages: false,
  allowBuilds: repoPnpmAllowBuilds,
  strictPeerDependencies: false,
  linkWorkspacePackages: true,
  overrides: {
    ...effectDedupeOverrides,
    ...workspacePackageOverrides,
    /**
     * Force one copy of the OpenTelemetry tracing packages, at the versions the catalog pins.
     * Two copies otherwise resolve side by side, and their `InMemorySpanExporter` types are
     * structurally distinct, so tests handing an exporter across a package boundary fail to
     * typecheck for a reason unrelated to the code.
     */
    '@opentelemetry/api': '1.9.1',
    '@opentelemetry/core': '2.8.0',
    '@opentelemetry/resources': '2.8.0',
    '@opentelemetry/sdk-trace-base': '2.8.0',
  },
})
