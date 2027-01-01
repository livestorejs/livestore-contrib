# Development Setup

Contrib has one development setup: Node.js 24, Bun, the exact pnpm version, and
`./scripts/bootstrap.sh`. Contributors and CI run the same tasks, defined once as
root `package.json` scripts (`pnpm run <task>`). The shared contract is the core
[developer-environment spec](https://github.com/livestorejs/livestore/blob/main/context/03-delivery/01-composition/01-developer-environment/spec.md)
([requirements](https://github.com/livestorejs/livestore/blob/main/context/03-delivery/01-composition/01-developer-environment/requirements.md#requirements),
in particular LS.DEL.COMP.DEV-R09).

## Prerequisites

Use each tool's official installation guidance. The bootstrap verifies versions
and exits before installing anything if the checkout does not meet them.

| Tool | Requirement | Official installation | Verify |
| --- | --- | --- | --- |
| Git | Available on `PATH` | [Git downloads](https://git-scm.com/downloads) | `git --version` |
| Node.js | Major version 24 | [Node.js download](https://nodejs.org/en/download) | `node --version` |
| Bun | Exact version in `.bun-version` (CI and Docker use it; another version only warns) | [Bun installation](https://bun.sh/docs/installation) | `bun --version` |
| pnpm | Exact version in `package.json#packageManager` | [pnpm installation](https://pnpm.io/installation) | `pnpm --version` |

JavaScript tools (oxfmt, oxlint, effect-tsgo) are root `devDependencies`, pinned
by `pnpm-lock.yaml`. A few capabilities need more; the task table names them.

| Extra tool | Needed by | Version | Install |
| --- | --- | --- | --- |
| rustup | Rust client tasks (`rust:*`, `check:rust`) | toolchain pinned by `rust/rust-toolchain.toml` (1.99.1 with clippy and rustfmt); rustup installs it on first use | [rustup](https://rustup.rs) |
| libclang | Rust client (bindgen generates rusqlite's `session` bindings) | any current release | Linux: `libclang-dev`; macOS: Xcode Command Line Tools |
| Python 3 | `rust:sqlite-check`, `rust:test-live`, `rust/scripts/gen-parity.py` | any 3.x | system package |
| Chromium | scenario viewer parity (`ci:scenarios`) | the Playwright revision the lockfile pins | `pnpm run setup:browsers` |
| Nix | `discord-bot:nix:check` (builds `apps/discord-bot/flake.nix`) | flakes enabled | [Nix download](https://nixos.org/download/) |
| nixfmt, deadnix | `lint:nix` | from nixpkgs | `nix shell nixpkgs#nixfmt nixpkgs#deadnix` |

## Bootstrap

From a fresh, exclusively owned checkout:

```bash
git clone --recurse-submodules https://github.com/livestorejs/livestore-contrib
cd livestore-contrib
./scripts/bootstrap.sh
```

The script verifies the toolchain, checks out the core git submodule at
`repos/livestore` (`git submodule update --init`) when it is missing, verifies
it matches the committed pin, performs a frozen workspace install, and enables
the pre-commit hook (`.githooks/pre-commit`, which runs `pnpm run check`) unless
you configured your own `core.hooksPath`. It does not install or upgrade host
tools, and it refuses a core checkout that has moved off the pin rather than
resetting it. Setup establishes dependency readiness only; type checks and tests
stay explicit tasks.

The optional `.envrc` (direnv) puts the workspace binaries on `PATH`, sets
`MONOREPO_ROOT` for the Expo examples' Metro config, and loads git-ignored
`.envrc.local` overrides. Nothing requires direnv.

## Tasks

| Task | Command | Extra prerequisite |
| --- | --- | --- |
| Type check and lint (pre-commit gate) | `pnpm run check` | — |
| Type check | `pnpm run ts:check` (also `ts:check:strict`, `ts:watch`, `ts:emit`) | — |
| Lint: formatting, oxlint, generated files, lockfile, workspace shape | `pnpm run lint` | — |
| Fix formatting and lint issues, then regenerate | `pnpm run lint:fix` | — |
| Regenerate files after a `.genie.ts` edit | `pnpm run genie` | — |
| Check generated files are current | `pnpm run genie:check` | — |
| Check the core submodule pin | `pnpm run submodule:check` | — |
| Check the intent layer (`context/`) | `pnpm run context:check` | — |
| Package unit tests | `pnpm run test:unit` (also `test:unit:cli`, `:svelte`, `:sync-s2`) | — |
| Node adapter integration tests | `pnpm run test:integration:node-misc`, `test:integration:node-sync` | — |
| Sync-provider suites | `pnpm run test:sync-provider electric` (or `s2`) | a reachable Electric or S2 backend |
| Build the examples CI covers | `pnpm run examples:build` | — |
| Scenario suites, viewer builds and parity | `pnpm run ci:scenarios` (see [tests/scenarios](../../tests/scenarios/README.md)) | Chromium |
| Discord bot checks | `pnpm run discord-bot:lint`, `discord-bot:ts:check`, `discord-bot:test` | — |
| Discord bot package build | `pnpm run discord-bot:nix:check` | Nix |
| Nix file formatting | `pnpm run lint:nix` | nixfmt, deadnix |
| Rust client checks | `pnpm run check:rust` (see [rust/README.md](../../rust/README.md)) | rustup, libclang, Python 3 |
| Release surface, snapshot dry run | `pnpm run release:surface:check`, `release:snapshot:dryrun` | — |
| Every PR check | `pnpm run check:all` | Nix and Chromium |

`ci:quality`, `ci:types`, `ci:packages`, `ci:examples-build`, `ci:node` and
`ci:scenarios` are the exact aggregates the required `pr/*` CI jobs run.
Multi-line task logic lives in `scripts/tasks/*.sh`.

Move the core pin only intentionally, and commit the `repos/livestore` gitlink
together with the regenerated files and lockfile:

```bash
git -C repos/livestore fetch origin <sha> && git -C repos/livestore checkout <sha>
pnpm run genie && pnpm install
```

## Optional Docker environment

The root Dockerfile is the finite cold-start oracle CI builds (`pr/minimal-dev`).
Compose exposes the same image as an interactive shell without prescribing
application ports:

```bash
docker compose build
LOCAL_UID="$(id -u)" LOCAL_GID="$(id -g)" docker compose run --rm dev
./scripts/bootstrap.sh
```

Compose maps the caller's numeric ownership and uses a temporary writable home.
It bind-mounts the checkout, so do not let host and container setup processes
write the same checkout concurrently. Use a separate checkout when ownership
would otherwise be ambiguous.
