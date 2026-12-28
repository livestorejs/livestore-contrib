import { readFileSync } from 'node:fs'

import { coreOwnedPackageNames, rootWorkspaceExtraMembers as rootExampleWorkspaceMembers } from './genie/internal.ts'
import { catalog, packageJson } from './genie/repo.ts'
import adapterExpoPkg from './packages/@livestore/adapter-expo/package.json.genie.ts'
import adapterNodePkg from './packages/@livestore/adapter-node/package.json.genie.ts'
import cliPkg from './packages/@livestore/cli/package.json.genie.ts'
import devtoolsExpoPkg from './packages/@livestore/devtools-expo/package.json.genie.ts'
import graphqlPkg from './packages/@livestore/graphql/package.json.genie.ts'
import solidPkg from './packages/@livestore/solid/package.json.genie.ts'
import sveltePkg from './packages/@livestore/svelte/package.json.genie.ts'
import syncElectricPkg from './packages/@livestore/sync-electric/package.json.genie.ts'
import syncS2Pkg from './packages/@livestore/sync-s2/package.json.genie.ts'
import testsIntegrationPkg from './tests/integration/package.json.genie.ts'
import testsScenariosPkg from './tests/scenarios/package.json.genie.ts'
import testsSyncProviderPkg from './tests/sync-provider/package.json.genie.ts'

export const rootWorkspacePackages = [
  adapterExpoPkg,
  adapterNodePkg,
  cliPkg,
  devtoolsExpoPkg,
  graphqlPkg,
  solidPkg,
  sveltePkg,
  syncElectricPkg,
  syncS2Pkg,
  testsIntegrationPkg,
  testsScenariosPkg,
  testsSyncProviderPkg,
] as const

const materializedCorePackageClosureMemberPaths = [
  ...new Set(
    rootWorkspacePackages.flatMap(
      (pkg) =>
        (
          JSON.parse(readFileSync(`${pkg.meta.workspace.memberPath}/package.json`, 'utf8')) as {
            $genie?: { workspaceClosureDirs?: readonly string[] }
          }
        ).$genie?.workspaceClosureDirs?.filter((path) => path.startsWith('repos/livestore/packages/@livestore/')) ?? [],
    ),
  ),
].toSorted()

export const rootWorkspaceExtraMembers = [
  ...rootExampleWorkspaceMembers,
  ...materializedCorePackageClosureMemberPaths,
] as const

const rootWorkspace = packageJson.aggregateFromPackages({
  packages: rootWorkspacePackages,
  name: 'livestore-contrib-workspace',
  repoName: 'livestore-contrib',
  extraMembers: rootWorkspaceExtraMembers,
})

const rootWorkspaceExtraFields = {
  scripts: {
    format: 'oxfmt .',
    lint: 'oxlint --import-plugin',
  },
  /**
   * Repo-wide CLI tools are plain npm devDependencies (the same versions core pins), so the Nix dev
   * shell and the Minimal Setup run the exact same lockfile-pinned binaries.
   */
  devDependencies: {
    '@effect/tsgo': '0.46.0',
    // Node types for the generator project (`genie/tsconfig.json`), as in core's root.
    ...catalog.pick('@types/node'),
    oxfmt: '0.75.0',
    oxlint: '1.82.0',
    'oxlint-tsgolint': '7.0.2001',
  },
} as const

const rootWorkspaceWithScripts = {
  ...rootWorkspace,
  data: {
    ...rootWorkspace.data,
    ...rootWorkspaceExtraFields,
  },
  stringify: (ctx: Parameters<typeof rootWorkspace.stringify>[0]) => {
    const generated = JSON.parse(rootWorkspace.stringify(ctx))
    return `${JSON.stringify(
      {
        ...generated,
        $genie: {
          ...generated.$genie,
          coreOwnedPackageNames,
        },
        scripts: {
          ...generated.scripts,
          ...rootWorkspaceExtraFields.scripts,
        },
        devDependencies: rootWorkspaceExtraFields.devDependencies,
      },
      null,
      2,
    )}\n`
  },
} satisfies typeof rootWorkspace

export const rootWorkspaceMemberPaths = rootWorkspaceWithScripts.data.workspaces

export default rootWorkspaceWithScripts
