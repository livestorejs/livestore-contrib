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
  /**
   * The repository's task registry: contributors and CI run the same `pnpm run <task>`. Logic longer
   * than one line lives in `scripts/tasks/*.sh` (which put the workspace binaries on PATH and run
   * from the repository root). pnpm runs these from the root, so `$PWD` is the workspace root.
   */
  scripts: {
    'setup:browsers': 'pnpm --dir tests/scenarios exec playwright install chromium',
    check: 'pnpm run ts:check && pnpm run lint',
    'check:all': `scripts/tasks/run-all.sh ${[
      'ts:check',
      'lint',
      'submodule:check',
      'ci:quality',
      'ci:types',
      'ci:packages',
      'ci:examples-build',
      'ci:node',
      'test:integration:node-sync:allow-flaky',
      'release:surface:check',
      'release:snapshot:dryrun',
    ].join(' ')}`,
    'check:rust': `scripts/tasks/run-all.sh ${[
      'rust:fmt',
      'rust:check',
      'rust:clippy',
      'rust:doc',
      'rust:test',
      'rust:sqlite-check',
      'rust:test-live',
      'rust:examples',
    ].join(' ')}`,
    lint: 'scripts/tasks/lint.sh',
    'lint:fix': 'scripts/tasks/lint.sh --fix',
    'lint:nix': 'scripts/tasks/lint-nix.sh',
    genie: 'bun genie/generate.ts',
    'genie:check': 'bun genie/generate.ts --check',
    'context:check': 'bun tests/intent-layer/check.ts',
    'submodule:init': 'scripts/tasks/submodule.sh init',
    'submodule:check': 'scripts/tasks/submodule.sh check',
    'workspace:shape-check': 'scripts/tasks/workspace-shape-check.sh',
    'build:clean': 'scripts/tasks/build-clean.sh',
    // TypeScript type-checks contrib's `tsconfig.check.json`, not core's dev solution.
    'ts:check': '"$(effect-tsgo get-exe-path)" --build tsconfig.check.json',
    'ts:check:strict': '"$(effect-tsgo get-exe-path)" --build --force tsconfig.check.json',
    'ts:watch': '"$(effect-tsgo get-exe-path)" --build --watch tsconfig.check.json',
    'ts:emit': '"$(effect-tsgo get-exe-path)" --build tsconfig.emit.json --noCheck',
    // CI aggregates, one per required pr/* job.
    'ci:quality': 'pnpm run lint && pnpm run discord-bot:lint && pnpm run submodule:check',
    'ci:types': 'pnpm run ts:check && pnpm run discord-bot:ts:check',
    'ci:packages': 'pnpm run test:unit && pnpm run discord-bot:test && pnpm run discord-bot:nix:check',
    'ci:examples-build': 'pnpm run examples:build',
    'ci:node': 'pnpm run test:integration:node-misc',
    'ci:scenarios': 'scripts/tasks/ci-scenarios.sh',
    'test:unit': 'pnpm run test:unit:cli && pnpm run test:unit:svelte && pnpm run test:unit:sync-s2',
    'test:unit:cli': 'pnpm --dir packages/@livestore/cli exec vitest run --config vitest.config.ts',
    'test:unit:svelte':
      'WORKSPACE_ROOT="$PWD" pnpm --dir packages/@livestore/svelte exec vitest run --config tests/vitest.config.ts',
    'test:unit:sync-s2': 'pnpm --dir packages/@livestore/sync-s2 exec vitest run --config vitest.config.ts',
    'test:integration:node': 'pnpm run test:integration:node-misc && pnpm run test:integration:node-sync:allow-flaky',
    'test:integration:node-misc':
      'WORKSPACE_ROOT="$PWD" pnpm --dir tests/integration exec vitest run --config src/tests/node-misc/vitest.config.ts',
    'test:integration:node-sync':
      'WORKSPACE_ROOT="$PWD" pnpm --dir tests/integration exec vitest run --config src/tests/node-sync/vitest.config.ts',
    'test:integration:node-sync:allow-flaky': 'scripts/tasks/node-sync-allow-flaky.sh',
    'test:sync-provider': 'scripts/tasks/sync-provider.sh',
    'test:scenarios': 'pnpm --dir tests/scenarios exec vitest run --config vitest.config.ts',
    'test:scenarios:viewer-build': 'pnpm --dir tests/scenarios viewer:build',
    'test:scenarios:storybook-build': 'pnpm --dir tests/scenarios storybook:build',
    'test:scenarios:viewer-parity': 'pnpm --dir tests/scenarios viewer:parity',
    'scenario:run': 'pnpm --dir tests/scenarios scenario:run',
    'scenario:viewer': 'pnpm --dir tests/scenarios viewer',
    'scenario:storybook': 'pnpm --dir tests/scenarios storybook',
    'examples:build':
      'pnpm --filter "./examples/cf-chat" --filter "./examples/cf-chat-solid" --filter "./examples/web-*" run build',
    'discord-bot:install': 'scripts/tasks/discord-bot.sh install',
    'discord-bot:ts:check': 'scripts/tasks/discord-bot.sh ts-check',
    'discord-bot:lint': 'scripts/tasks/discord-bot.sh lint',
    'discord-bot:test': 'scripts/tasks/discord-bot.sh test',
    'discord-bot:nix:check': 'scripts/tasks/discord-bot.sh nix-check',
    'release:surface:check': 'scripts/tasks/release.sh surface-check',
    'release:snapshot:dryrun': 'scripts/tasks/release.sh snapshot-dryrun',
    'release:snapshot:pack:git-sha': 'scripts/tasks/release.sh snapshot-pack',
    'release:snapshot:git-sha': 'scripts/tasks/release.sh snapshot-publish',
    'release:dev': 'scripts/tasks/release.sh dev',
    'release:stable': 'scripts/tasks/release.sh stable',
    'release:stable:dryrun': 'scripts/tasks/release.sh stable-dryrun',
    // The Rust client (`rust/`, a Cargo workspace outside every JS tool); `rust/rust-toolchain.toml`
    // pins the toolchain, which rustup installs on first use.
    'rust:fmt': 'cd rust && cargo fmt --all --check',
    'rust:check': 'cd rust && cargo check --workspace --all-targets --locked',
    'rust:clippy': 'cd rust && cargo clippy --workspace --all-targets --locked -- -D warnings',
    'rust:doc': "cd rust && RUSTDOCFLAGS='-D warnings' cargo doc --workspace --no-deps --locked",
    'rust:test': 'cd rust && cargo test --workspace --locked',
    'rust:sqlite-check': 'rust/scripts/check-sqlite-build.sh',
    'rust:test-live': 'rust/scripts/test-live.sh',
    'rust:examples': 'scripts/tasks/rust-examples.sh',
  },
  /**
   * Repo-wide CLI tools are plain npm devDependencies (the same versions core pins), so contributors,
   * CI and the Docker image run the exact same lockfile-pinned binaries.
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
