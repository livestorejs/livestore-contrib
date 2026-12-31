#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "$0")/.."

# This stays contrib-owned: a raw checkout must check out the pinned core submodule before pnpm can install.
for tool in bun git node pnpm; do
  command -v "$tool" >/dev/null || {
    echo "Minimal Setup requires $tool on PATH." >&2
    exit 1
  }
done

node_major="$(node -p 'process.versions.node.split(".")[0]')"
if [ "$node_major" != 24 ]; then
  echo "Minimal Setup requires Node.js major version 24 (found $(node --version))." >&2
  exit 1
fi

package_manager="$(bun -e 'console.log(require("./package.json").packageManager)')"
if [[ ! "$package_manager" =~ ^pnpm@[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "package.json#packageManager must pin pnpm exactly (found $package_manager)." >&2
  exit 1
fi

expected_pnpm_version="${package_manager#pnpm@}"
actual_pnpm_version="$(pnpm --version)"
if [ "$actual_pnpm_version" != "$expected_pnpm_version" ]; then
  echo "Minimal Setup requires pnpm $expected_pnpm_version (found $actual_pnpm_version)." >&2
  exit 1
fi

echo "Minimal Setup: Git $(git --version | cut -d' ' -f3), Node $(node --version), pnpm $actual_pnpm_version, Bun $(bun --version)"

if [ -L repos/livestore ]; then
  echo "repos/livestore is a symlink; use a separate checkout for Minimal Setup." >&2
  exit 1
fi

# Core is the git submodule at repos/livestore. A git checkout initializes it at the committed pin
# (an existing checkout is left alone and only verified); a source copy without .git, such as the
# Docker build context, must already contain it.
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  if [ ! -e repos/livestore/.git ]; then
    git submodule update --init repos/livestore
  fi
  core_pin="$(git rev-parse HEAD:repos/livestore)"
  core_head="$(git -C repos/livestore rev-parse HEAD)"
  if [ "$core_head" != "$core_pin" ]; then
    echo "repos/livestore is at $core_head but the committed pin is $core_pin; run: git submodule update repos/livestore" >&2
    exit 1
  fi
elif [ ! -f repos/livestore/package.json ]; then
  echo "repos/livestore (the core submodule) is missing; copy the source tree with its submodule checked out." >&2
  exit 1
fi

pnpm install --frozen-lockfile
echo "Minimal Setup ready. Run a focused task from contributor-docs/development/minimal-setup.md."
