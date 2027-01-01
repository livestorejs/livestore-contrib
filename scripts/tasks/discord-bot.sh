#!/usr/bin/env bash
# The Discord bot (apps/discord-bot) has its own dependency graph and lockfile. Every subcommand
# first installs that graph (a no-op when current). Usage: discord-bot.sh install | ts-check | lint | test | nix-check
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

install() { pnpm --dir apps/discord-bot install --frozen-lockfile; }

case "${1:-}" in
  install) install ;;
  # Strict Effect diagnostics; `check:effect` calls `tsgo` by name (the scripts/bin shim).
  ts-check) install && pnpm --dir apps/discord-bot check:effect ;;
  # Warnings denied and type-aware rules on; oxlint is a root devDependency.
  lint)
    install
    oxlint --import-plugin --deny-warnings --type-aware --tsconfig apps/discord-bot/tsconfig.json \
      apps/discord-bot/src apps/discord-bot/e2e/src apps/discord-bot/cf
    ;;
  # Unit, integration and the credential-free E2E suites.
  test) install && pnpm --dir apps/discord-bot test && pnpm --dir apps/discord-bot test:e2e ;;
  # Build and exercise the immutable bot package (apps/discord-bot/flake.nix). Needs Nix.
  nix-check) nix flake check "path:$WORKSPACE_ROOT/apps/discord-bot" ;;
  *) echo "Usage: discord-bot.sh install|ts-check|lint|test|nix-check" >&2; exit 1 ;;
esac
