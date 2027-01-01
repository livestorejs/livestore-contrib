# Project Instructions

## Repository Shape

This repository is the contrib companion to `livestorejs/livestore`.

- Architecture & contract source of truth: the core **intent layer** at
  `repos/livestore/context/` (see [`livestorejs/livestore`](https://github.com/livestorejs/livestore/tree/main/context)); this repo hosts its own realization intent under `context/` (see Intent Layer below)
- Progress tracker: `livestorejs/livestore#1265`
- Core is pinned as the git submodule `repos/livestore`; its packages are workspace members of
  this repo's pnpm install. `git submodule update --init` checks it out (`./scripts/bootstrap.sh`
  does this for you)
- Generated config files are rendered by `genie/generate.ts` on top of core's generator library
  (`repos/livestore/genie/lib/`)
- Scenario runner contributor guide: [`tests/scenarios/README.md`](./tests/scenarios/README.md)

## Intent Layer (`context/`)

`context/` is this repo's **realization intent layer** (a VRS tree): one node per contrib package, describing how it realizes a core pluggable dimension (adapter, sync provider, framework integration, devtools surface, query surface). Read [`context/spec.md`](./context/spec.md) for the contrib conventions.

- The **core** intent layer (`repos/livestore/context/`, source: [`livestorejs/livestore`](https://github.com/livestorejs/livestore/tree/main/context)) is the source of truth for the contracts these nodes refine. Reference core contracts by their `LS.*` ID + link — never restate them here. Contrib IDs use the `LSC.*` namespaces and never enter the core ID table.
- When a package's behavior, deviation, or open question changes, update its `context/` node. Confirmed divergence from a core contract → the node's `.delta/`; consequential choices → `.decisions/`.
- A dependency-free enforcement suite mirrors core's: `pnpm run context:check` (`bun tests/intent-layer/check.ts`) (LSC ID uniqueness, namespace↔dir, `refines:` resolution, links, decision shape, maturity vocabulary). Run it and keep it green when editing `context/`. It also resolves `refines: LS.*` against the submodule-pinned core intent layer when that pin carries `context/`.

## Development Environment

There is one setup, defined by the core
[developer-environment spec](https://github.com/livestorejs/livestore/blob/main/context/03-delivery/01-composition/01-developer-environment/spec.md)
(LS.DEL.COMP.DEV-R09). Provide Node.js 24, Bun (the version in `.bun-version`),
and the exact pnpm version declared by `package.json#packageManager`, then run:

```bash
./scripts/bootstrap.sh
```

The script verifies the toolchain, checks out the pinned core submodule, runs a
frozen install, and enables the pre-commit hook (`.githooks/pre-commit`, which
runs `pnpm run check`); it never installs tools globally. After that, every task
runs from any shell as `pnpm run <task>`. A few tasks need an extra tool (Rust:
rustup and libclang; scenario parity: `pnpm run setup:browsers`; the Discord
bot package build: Nix). The optional root `Dockerfile`/`compose.yaml` provide
the same toolchain in a container. See
[contributor-docs/development/setup.md](./contributor-docs/development/setup.md)
for the full task table.

## Tasks

Tasks are root `package.json` scripts, generated from `package.json.genie.ts`;
CI runs the same ones. Multi-line task logic lives in `scripts/tasks/*.sh`.

```bash
pnpm run check      # type check + lint (the pre-commit gate)
pnpm run check:all  # every PR check (CI aggregates, release dry runs)
```

`pnpm run lint` validates formatting, oxlint, generated files, the root
`pnpm-lock.yaml`, and the contrib/core composed workspace shape; `pnpm run
lint:fix` fixes and regenerates first. `repos/livestore` must be a real checkout
(the submodule), not a symlink, so pnpm can own the core package closure in the
lockfile.

Useful focused checks:

```bash
pnpm run ts:check
pnpm run genie:check
pnpm run submodule:check
pnpm run release:surface:check
pnpm run ci:quality   # also ci:types, ci:packages, ci:examples-build, ci:node, ci:scenarios
```

Rust client (`rust/`, a Cargo workspace outside every JS tool; the toolchain is
pinned by `rust/rust-toolchain.toml`):

```bash
pnpm run check:rust
```

Regenerate config files after editing a `.genie.ts` source with
`pnpm run genie`. Move the core pin with `git -C repos/livestore checkout <sha>`
and commit the `repos/livestore` gitlink together with any regenerated files.

## GitHub Issues And Pull Requests

- Describe PRs in terms of the problem, approach, validation, trade-offs, and follow-ups.
- Link relevant work back to `livestorejs/livestore#1265`.
- Use existing labels only.

## Secrets

Keep sensitive environment variables in local ignored files such as `.envrc.local`. Never commit credentials or machine-local paths.
