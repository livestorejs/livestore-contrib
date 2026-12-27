# Contrib Intent Layer — Spec

This document specifies the composition of the contrib intent layer. Core
conventions (node shape, maturity markers, `refines:` style, review smells)
are defined in the
[core intent layer](https://github.com/livestorejs/livestore/blob/main/context/spec.md)
and apply here unchanged; this file defines only what differs.

## Status

Draft.

## Node Layout

One node per contrib package, grouped by the core dimension it realizes, plus
nodes for independently deployed contrib-owned applications:

```
context/
  adapters/        realize core 02-system/04-runtime/ (adapter contract)
    node/  expo/
  sync/            realize core 02-system/03-sync/ (provider contract)
    electric/  s2/
  integrations/    realize core 02-system/08-integrations/
    solid/  svelte/
  query-surfaces/  realize core 05-store/01-reactivity/ (query-kind contract)
    graphql/
  devtools/        realize core 02-system/07-devtools/ (surface contract)
    expo/
  verification/    realize core 02-system/09-verification/
    scenarios/     private scenario runner/viewer realization
  cli/             standalone tool; realizes no core dimension
  clients/         native clients in other languages; realize core 02-system/ end to end
    rust/
      01-schema/  02-sqlite/  03-leader/  04-sync-cf/  05-store/
  applications/    independently deployed applications
    discord-bot/
      01-runtime/  02-threading/  03-docs-assistant/  04-operations/  05-cli/
  release/         realizes core 03-delivery/02-release/ (snapshot publishing)
```

Every contrib package has a node. `cli` realizes no core dimension and lives at
the top level. `clients/rust/` is a composite node for the Rust client (`rust/`, not a pnpm
package): it realizes several core dimensions at once, so its numbered children
split it by part rather than by dimension. `applications/discord-bot/` is a composite application node, not
a package realization or a second intent-layer root; its numbered children own
runtime, feature, and operational contracts. `release/` is not a package: it describes how contrib realizes
the core delivery contract for snapshot publishing, which spans every
publishable package rather than any one of them. `graphql` is a query-surface (a new live-query kind), not a
framework binding, so it lives under `query-surfaces/` and refines the core
reactivity contract rather than the integration contract (LSC-DQ1, resolved).

## ID Scheme

Contrib IDs use the `LSC` prefix, mirroring the core style. Contrib IDs never
enter the core namespace table; core contracts are referenced by their `LS.*`
IDs with links (see below).

| Namespace             | Node                      |
| --------------------- | ------------------------- |
| `LSC-*`               | root                      |
| `LSC.ADAPT.NODE-*`    | `adapters/node/`          |
| `LSC.ADAPT.EXPO-*`    | `adapters/expo/`          |
| `LSC.SYNC.ELECTRIC-*` | `sync/electric/`          |
| `LSC.SYNC.S2-*`       | `sync/s2/`                |
| `LSC.INT.SOLID-*`     | `integrations/solid/`     |
| `LSC.INT.SVELTE-*`    | `integrations/svelte/`    |
| `LSC.QS.GQL-*`        | `query-surfaces/graphql/` |
| `LSC.DT.EXPO-*`       | `devtools/expo/`          |
| `LSC.VER.SCEN-*`      | `verification/scenarios/` |
| `LSC.CLI-*`           | `cli/`                    |
| `LSC.CLIENT.RUST-*`   | `clients/rust/`           |
| `LSC.CLIENT.RUST.SCHEMA-*` | `clients/rust/01-schema/` |
| `LSC.CLIENT.RUST.SQLITE-*` | `clients/rust/02-sqlite/` |
| `LSC.CLIENT.RUST.LEAD-*` | `clients/rust/03-leader/` |
| `LSC.CLIENT.RUST.CF-*` | `clients/rust/04-sync-cf/` |
| `LSC.CLIENT.RUST.STORE-*` | `clients/rust/05-store/` |
| `LSC.APP.DISCORD-*`   | `applications/discord-bot/` |
| `LSC.APP.DISCORD.RT-*` | `applications/discord-bot/01-runtime/` |
| `LSC.APP.DISCORD.THREAD-*` | `applications/discord-bot/02-threading/` |
| `LSC.APP.DISCORD.DOCS-*` | `applications/discord-bot/03-docs-assistant/` |
| `LSC.APP.DISCORD.OPS-*` | `applications/discord-bot/04-operations/` |
| `LSC.APP.DISCORD.CLI-*` | `applications/discord-bot/05-cli/` |
| `LSC.REL-*`           | `release/`                |

Realization sub-nodes (if any) extend their namespace with one more segment and
live under the parent's directory. IDs are sequential per namespace.

## Relationship to Core

- Core contracts constrain realizations here; a contrib node states
  deviations explicitly rather than silently diverging.
- Application nodes consume or automate core product surfaces. They link to
  those contracts directly but do not enter plugin-realization registries.
- The core registries
  (`context/02-system/<dimension>/realizations.md`) list every realization;
  when a node is added here, the corresponding registry row links it.
- Conformance suites live in core (`02-system/09-verification/`); a contrib
  realization's conformance status is tracked in the core registry.

## Enforcement

The mechanical invariants above are enforced by a Vitest suite at
`tests/intent-layer/` (checks in `src/checks.ts`). It mirrors the core suite —
ID uniqueness, namespace↔directory mapping (parsed from the ID Scheme table
above), `refines:` target resolution, relative-link integrity, spec `Status`
headers, absence of contrib-local `vision.md` files and empty companion dirs,
decision-record shape, and the maturity vocabulary — and adds the
**cross-repo** half: a `refines:` marker may
target a core `LS.*` ID, resolved against the submodule-pinned core intent layer
at `repos/livestore/context/`. When the pinned core rev predates the intent
layer, the cross-repo half is skipped with a logged notice (the LSC-local checks
still run); it activates once contrib pins a core rev carrying `context/`.
