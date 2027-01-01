import {
  bashShellDefaults,
  githubWorkflow,
  livestoreContribSetupSteps,
  livestoreContribToolchainSteps,
  namespaceRunner,
  runTask,
  rustToolchainSteps,
} from '../../genie/repo.ts'

// The toolchain is pinned by rust/rust-toolchain.toml (under rust/**) and the build reads the pinned
// core, so those inputs trigger it too.
const paths = [
  'rust/**',
  '.github/workflows/rust.yml*',
  // The core submodule pin (a gitlink change shows up as this path).
  'repos/livestore',
]

// Build outputs are toolchain-specific; a toolchain bump starts a fresh cache.
const toolchainHash = "${{ hashFiles('rust/rust-toolchain.toml') }}"

export default githubWorkflow({
  name: 'rust',
  on: {
    push: { branches: ['main'], paths },
    pull_request: { paths },
    workflow_dispatch: {},
  },
  permissions: { contents: 'read' },
  env: {
    CI: 'true',
  },
  jobs: {
    rust: {
      name: 'rust/client',
      'runs-on': namespaceRunner('${{ github.run_id }}'),
      'timeout-minutes': 60,
      defaults: bashShellDefaults,
      steps: [
        // The live tests and the SQLite check use the workspace install (wrangler, bun scripts).
        ...livestoreContribSetupSteps,
        ...rustToolchainSteps,
        {
          name: 'Restore cargo cache',
          uses: 'actions/cache@v4',
          with: {
            path: '~/.cargo/registry\n~/.cargo/git\nrust/target',
            key: `cargo-\${{ runner.os }}-${toolchainHash}-\${{ hashFiles('rust/Cargo.lock') }}`,
            'restore-keys': `cargo-\${{ runner.os }}-${toolchainHash}-`,
          },
        },
        {
          name: 'Check and lint',
          run: ['rust:fmt', 'rust:check', 'rust:clippy', 'rust:doc'].map((task) => runTask(task)).join(' && '),
        },
        { name: 'Test', run: runTask('rust:test') },
        { name: 'SQLite matches core wa-sqlite', run: runTask('rust:sqlite-check') },
        { name: 'Live tests against the pinned core sync-cf worker', run: runTask('rust:test-live') },
      ],
    },
    examples: {
      name: 'rust/examples',
      'runs-on': namespaceRunner('${{ github.run_id }}-examples'),
      'timeout-minutes': 60,
      defaults: bashShellDefaults,
      steps: [
        // The examples need no workspace install.
        ...livestoreContribToolchainSteps,
        ...rustToolchainSteps,
        {
          name: 'Restore cargo cache',
          uses: 'actions/cache@v4',
          with: {
            path: '~/.cargo/registry\n~/.cargo/git\nrust/examples/*/target',
            key: `cargo-examples-\${{ runner.os }}-${toolchainHash}-\${{ hashFiles('rust/examples/*/Cargo.lock') }}`,
            'restore-keys': `cargo-examples-\${{ runner.os }}-${toolchainHash}-`,
          },
        },
        { name: 'Check, lint and build the examples', run: runTask('rust:examples') },
      ],
    },
  },
})
