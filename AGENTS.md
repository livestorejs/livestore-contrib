# Project Instructions

## Repository Shape

This repository is the contrib companion to `livestorejs/livestore`.

- Architecture & contract source of truth: the core **intent layer** at
  `repos/livestore/context/` (see [`livestorejs/livestore`](https://github.com/livestorejs/livestore/tree/main/context)); this repo hosts its own realization intent under `context/` (see Intent Layer below)
- Progress tracker: `livestorejs/livestore#1265`
- Core is pinned as the git submodule `repos/livestore`; its packages are workspace members of
  this repo's pnpm install. `git submodule update --init` checks it out (the Minimal Setup script
  and the devenv shell do this for you)
- Generated config files are rendered by `genie/generate.ts` on top of core's generator library
  (`repos/livestore/genie/lib/`); the dev shell pins pnpm in `nix/pnpm.nix` (a copy of core's, so a fresh clone has pnpm before the submodule is checked out)
- Scenario runner contributor guide: [`tests/scenarios/README.md`](./tests/scenarios/README.md)

## Intent Layer (`context/`)

`context/` is this repo's **realization intent layer** (a VRS tree): one node per contrib package, describing how it realizes a core pluggable dimension (adapter, sync provider, framework integration, devtools surface, query surface). Read [`context/spec.md`](./context/spec.md) for the contrib conventions.

- The **core** intent layer (`repos/livestore/context/`, source: [`livestorejs/livestore`](https://github.com/livestorejs/livestore/tree/main/context)) is the source of truth for the contracts these nodes refine. Reference core contracts by their `LS.*` ID + link — never restate them here. Contrib IDs use the `LSC.*` namespaces and never enter the core ID table.
- When a package's behavior, deviation, or open question changes, update its `context/` node. Confirmed divergence from a core contract → the node's `.delta/`; consequential choices → `.decisions/`.
- A dependency-free enforcement suite mirrors core's: `bun tests/intent-layer/check.ts` (LSC ID uniqueness, namespace↔dir, `refines:` resolution, links, decision shape, maturity vocabulary). Run it and keep it green when editing `context/`. It also resolves `refines: LS.*` against the submodule-pinned core intent layer when that pin carries `context/`.

## Development Environment

The two supported setups and their validation boundary are defined by the core
[developer-environment spec](https://github.com/livestorejs/livestore/blob/main/context/03-delivery/01-composition/01-developer-environment/spec.md)
and [requirements R02-R06](https://github.com/livestorejs/livestore/blob/main/context/03-delivery/01-composition/01-developer-environment/requirements.md#requirements).

Use Minimal Setup for ordinary host-native work. It requires Git, Bun, Node.js
24, and the exact pnpm version pinned by `package.json`:

```bash
./scripts/minimal-setup.sh
```

Use Full Setup (Nix + devenv) when the task needs generated sources, release
tooling, browsers, or native platforms:

```bash
devenv shell
```

If tools are not directly available in `$PATH`, enter the dev environment first.
The contributor guides describe [Minimal Setup](./contributor-docs/development/minimal-setup.md)
and [Full Setup](./contributor-docs/development/full-setup.md).

## Common Checks

Use the full repository check before pushing:

```bash
devenv tasks run check:all --mode before
```

This validates generated files, linting, TypeScript, the core submodule pin,
the root `pnpm-lock.yaml`, and the contrib/core composed workspace shape.
`repos/livestore` must be a real checkout (the submodule), not a symlink, so pnpm
can own the core package closure in the lockfile.

Useful focused checks:

```bash
devenv tasks run check:quick --mode before
devenv tasks run genie:check --mode before
devenv tasks run submodule:check --mode before
devenv tasks run pnpm:install --mode before
devenv tasks run release:surface:check --mode before
```

Rust client (`rust/`, a Cargo workspace outside every JS tool):

```bash
devenv tasks run check:rust --mode before
```

Regenerate config files after editing a `.genie.ts` source with
`devenv tasks run genie:run` (or `bun genie/generate.ts` after an install).
Move the core pin with `git -C repos/livestore checkout <sha>` and commit the
`repos/livestore` gitlink together with any regenerated files.

## GitHub Issues And Pull Requests

- Describe PRs in terms of the problem, approach, validation, trade-offs, and follow-ups.
- Link relevant work back to `livestorejs/livestore#1265`.
- Use existing labels only.
- Automation PRs: `@schickling-assistant` opens the PR and `@schickling` gives the code-owner review. GitHub never counts an author's own approval, so the account that opens a PR must not be the one approving it.

## Secrets

Keep sensitive environment variables in local ignored files such as `.envrc.local`. Never commit credentials or machine-local paths.
