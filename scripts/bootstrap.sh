#!/bin/sh
# Prepare a checkout for development: check the toolchain (Node 24, Bun, the exact pnpm from
# package.json#packageManager), check out the pinned core submodule (repos/livestore), run a frozen
# install and enable the repository's git hooks. It never installs tools globally. Browser tests
# additionally need `pnpm run setup:browsers`; the Rust client needs rustup (see rust/README.md).

set -eu

workspace_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
cd "$workspace_root"

# Fail before touching dependency state when the toolchain is incomplete.
command -v node >/dev/null 2>&1 || { echo 'LiveStore contrib development requires Node.js 24.' >&2; exit 1; }
node_major=$(node -p "process.versions.node.split('.')[0]")
[ "$node_major" = '24' ] || { echo "LiveStore contrib development requires Node.js 24; found $(node --version)." >&2; exit 1; }

required_bun=$(cat .bun-version)
command -v bun >/dev/null 2>&1 || { echo "LiveStore contrib development requires Bun $required_bun." >&2; exit 1; }
actual_bun=$(bun --version)
# CI and the Docker image run exactly .bun-version; another Bun usually works, so only warn.
[ "$actual_bun" = "$required_bun" ] || echo "Warning: CI uses Bun $required_bun; found $actual_bun." >&2

command -v pnpm >/dev/null 2>&1 || { echo 'LiveStore contrib development requires the pnpm version declared by package.json#packageManager.' >&2; exit 1; }
package_manager=$(node -p "require('./package.json').packageManager")
required_pnpm=${package_manager#pnpm@}
[ "$required_pnpm" != "$package_manager" ] || { echo "Unsupported packageManager: $package_manager" >&2; exit 1; }
actual_pnpm=$(pnpm --version)
# Exact pnpm parity keeps the committed lockfile interpretation deterministic.
[ "$actual_pnpm" = "$required_pnpm" ] || {
  echo "LiveStore contrib development requires pnpm $required_pnpm; found $actual_pnpm." >&2
  exit 1
}

echo "Toolchain: Node $(node --version), pnpm $actual_pnpm, Bun $actual_bun"

# pnpm omits lockfile importers for workspace members under symlinked directories, so core must be a
# real checkout (the git submodule), never a symlink to one elsewhere.
if [ -L repos/livestore ]; then
  echo 'repos/livestore is a symlink; use the core submodule checkout instead.' >&2
  exit 1
fi

# Core is the git submodule at repos/livestore. A git checkout initializes it at the committed pin
# (an existing checkout is left alone and only verified, so a deliberately moved pin is never
# reset); a source copy without .git, such as the Docker build context, must already contain it.
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  [ -e repos/livestore/.git ] || git submodule update --init repos/livestore
  core_pin=$(git rev-parse HEAD:repos/livestore)
  core_head=$(git -C repos/livestore rev-parse HEAD)
  if [ "$core_head" != "$core_pin" ]; then
    echo "repos/livestore is at $core_head but the committed pin is $core_pin; run: git submodule update repos/livestore" >&2
    exit 1
  fi
elif [ ! -f repos/livestore/package.json ]; then
  echo 'repos/livestore (the core submodule) is missing; copy the source tree with its submodule checked out.' >&2
  exit 1
fi

pnpm install --frozen-lockfile

# Pre-commit runs `pnpm run check`. Only set the hooks path when none is configured (or it is the
# retired devenv one), so a contributor's own hook setup wins. Skip outside a git checkout (the
# Docker image has none).
hooks_path=$(git config --get core.hooksPath 2>/dev/null || true)
if git rev-parse --git-dir >/dev/null 2>&1 && { [ -z "$hooks_path" ] || [ "$hooks_path" = .git-hooks ]; }; then
  git config core.hooksPath .githooks
  echo 'Enabled the pre-commit hook (.githooks/pre-commit); disable with: git config --unset core.hooksPath'
fi
