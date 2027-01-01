#!/usr/bin/env bash
# Check formatting and dead code of the repository's Nix files (the Discord bot's package flake).
# Needs nixfmt and deadnix on PATH, e.g. `nix shell nixpkgs#nixfmt nixpkgs#deadnix`.
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

git ls-files -z '*.nix' | xargs -0 nixfmt --check
git ls-files -z '*.nix' | xargs -0 deadnix --fail
