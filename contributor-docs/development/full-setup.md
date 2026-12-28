# Full Setup (Nix + devenv)

Full Setup is the hermetic path for generated sources, browsers, native
platforms, releases, infrastructure, and repository-wide parity. The shared
boundary is defined by the core [developer-environment spec](https://github.com/livestorejs/livestore/blob/main/context/03-delivery/01-composition/01-developer-environment/spec.md)
and [requirements R02-R06](https://github.com/livestorejs/livestore/blob/main/context/03-delivery/01-composition/01-developer-environment/requirements.md#requirements).

## Prerequisites

| Tool | Requirement | Official installation | Verify |
| --- | --- | --- | --- |
| Nix | Supported installation | [Nix download](https://nixos.org/download/) | `nix --version` |
| devenv | Available on `PATH` | [devenv installation](https://devenv.sh/getting-started/) | `devenv version` |

## Clone and enter the environment

```bash
git clone --recurse-submodules https://github.com/livestorejs/livestore-contrib
cd livestore-contrib
devenv shell
```

A plain `git clone` works too: shell entry checks out the pinned core submodule
(`repos/livestore`) when it is missing and installs dependencies. The shell pins
its own pnpm (`nix/pnpm.nix`), so one entry is enough. TypeScript and repository
validation remain explicit. For reproducible
preparation without entering an interactive shell, run:

```bash
devenv tasks run setup:strict --mode before
```

## Common tasks

| Task | Command |
| --- | --- |
| Run the full repository check | `devenv tasks run check:all --mode before` |
| Run the fast development check | `devenv tasks run check:quick --mode before` |
| Regenerate generated projections | `devenv tasks run genie:run --mode before` |
| Check generated projections | `devenv tasks run genie:check --mode before` |
| Check the core submodule pin | `devenv tasks run submodule:check --mode before` |

Move the core pin only intentionally, and commit the `repos/livestore` gitlink
together with the regenerated files and lockfile:

```bash
git -C repos/livestore fetch origin <sha> && git -C repos/livestore checkout <sha>
devenv tasks run genie:run pnpm:install --mode before
```

For ordinary TypeScript work that does not require these capabilities, prefer
[Minimal Setup](./minimal-setup.md).
