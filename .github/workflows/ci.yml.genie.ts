import { releaseTopologyPath } from '../../genie/pr-snapshot-paths.ts'
import {
  bashShellDefaults,
  contribNixStep,
  contribPlaywrightSteps,
  githubWorkflow,
  livestoreContribSetupSteps,
  livestoreContribSetupStepsAfterCheckout,
  namespaceRunner,
  runTask,
} from '../../genie/repo.ts'
import { prSnapshotPackJob } from '../../repos/livestore/genie/lib/pr-snapshot.ts'

/** A required PR job: the contrib setup, then the steps (each runs a root package.json script). */
const standardCIJob = (config: { name?: string; steps: unknown[] }) => ({
  name: config.name,
  'runs-on': namespaceRunner('${{ github.run_id }}'),
  defaults: bashShellDefaults,
  steps: [...livestoreContribSetupSteps, ...config.steps],
})

export default githubWorkflow({
  name: 'ci',

  on: {
    push: {
      branches: ['main'],
    },
    pull_request: {},
    workflow_dispatch: {},
  },

  permissions: {
    contents: 'read',
    'id-token': 'write',
  },

  env: {
    CI: 'true',
  },

  jobs: {
    'pr-minimal-dev': {
      name: 'pr/minimal-dev',
      'runs-on': 'ubuntu-latest',
      permissions: {
        contents: 'read',
      },
      steps: [
        // The image build copies the core submodule from the build context.
        { uses: 'actions/checkout@v6', with: { submodules: true } },
        { name: 'Build the development image', run: 'docker build --tag livestore-contrib-dev:ci .' },
      ],
    },

    // Runs fork-authored code with no secrets and a read-only token; everything it uploads is treated
    // as untrusted input by the release workflow.
    ...prSnapshotPackJob({
      topologyPath: releaseTopologyPath,
      setupStepsAfterCheckout: livestoreContribSetupStepsAfterCheckout,
      packCommand: runTask('release:snapshot:pack:git-sha'),
      runsOn: namespaceRunner('${{ github.run_id }}'),
    }),

    'pr-quality': standardCIJob({
      name: 'pr/quality',
      steps: [{ name: 'Run quality checks', run: runTask('ci:quality') }],
    }),

    'pr-types': standardCIJob({
      name: 'pr/types',
      steps: [{ name: 'Run type checks', run: runTask('ci:types') }],
    }),

    'pr-packages': standardCIJob({
      name: 'pr/packages',
      // Nix only builds the Discord bot's package flake (`discord-bot:nix:check`).
      steps: [contribNixStep, { name: 'Run package unit tests', run: runTask('ci:packages') }],
    }),

    'pr-examples-build': standardCIJob({
      name: 'pr/examples-build',
      steps: [{ name: 'Build contrib examples', run: runTask('ci:examples-build') }],
    }),

    'pr-node': standardCIJob({
      name: 'pr/node',
      steps: [{ name: 'Run node integration coverage', run: runTask('ci:node') }],
    }),

    'pr-scenarios': standardCIJob({
      name: 'pr/scenarios',
      steps: [...contribPlaywrightSteps, { name: 'Run scenario verification', run: runTask('ci:scenarios') }],
    }),
  },
})
