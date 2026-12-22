import { githubLabels, type LabelDef } from '../genie/repo.ts'
import coreLabels from '../repos/livestore/.github/labels.json.genie.ts'

/**
 * Core's cross-cutting label axes (`type:*`, `state:*`, `origin:*`, the shared `area:*` baseline
 * and the snapshot trust label). Core's own product taxonomy (`adapter:*`, `syncing`, …) stays in
 * core.
 */
const sharedLabelPrefixes = ['type:', 'state:', 'origin:', 'area:'] as const
const commonLabels = coreLabels.data.labels.filter(
  (label) =>
    sharedLabelPrefixes.some((prefix) => label.name.startsWith(prefix)) || label.name === 'ci:publish-snapshot',
)

/** GitHub's default labels, replaced by the axes above (core also retires its `mq:*` labels). */
const deprecatedDefaults: readonly string[] = (coreLabels.data.deprecated ?? []).filter(
  (name) => name.startsWith('mq:') === false,
)

/** Issues on GitHub's default labels move to their `type:*` replacement. */
const legacyMigrations = (coreLabels.data.legacyMigrations ?? []).filter((migration) =>
  deprecatedDefaults.includes(migration.from),
)

const livestoreContribAreaLabels: readonly LabelDef[] = [
  {
    name: 'area:adapter',
    color: '1d76db',
    description: 'Runtime adapters such as Node and Expo · Set: manual',
  },
  {
    name: 'area:devtools',
    color: '1d76db',
    description: 'Devtools packages and shared devtools UI code · Set: manual',
  },
  {
    name: 'area:sync',
    color: '1d76db',
    description: 'Contrib sync providers such as Electric and S2 · Set: manual',
  },
  {
    name: 'area:framework',
    color: '1d76db',
    description: 'Framework integrations such as Solid and Svelte · Set: manual',
  },
  {
    name: 'area:graphql',
    color: '1d76db',
    description: 'GraphQL integration package · Set: manual',
  },
  {
    name: 'area:cli',
    color: '1d76db',
    description: 'Contrib command-line package and related workflows · Set: manual',
  },
  {
    name: 'area:examples',
    color: '1d76db',
    description: 'Example applications and reproduction projects · Set: manual',
  },
  {
    name: 'area:release',
    color: '1d76db',
    description: 'Release automation and package publishing · Set: manual',
  },
]

export default githubLabels({
  labels: [...commonLabels, ...livestoreContribAreaLabels],
  deprecated: deprecatedDefaults,
  legacyMigrations,
})
