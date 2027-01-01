#!/usr/bin/env bash
# Check every tracked (or untracked, not ignored) package.json/tsconfig.json outside examples/ and
# repos/ has a .genie.ts source.
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

# Enumerate via git (tracked + untracked-but-not-ignored) instead of walking node_modules.
missing=$(
  {
    git ls-files -- . ':(exclude)examples/' ':(exclude)repos/' ':(exclude)node_modules/'
    git ls-files --others --exclude-standard -- . ':(exclude)examples/' ':(exclude)repos/' ':(exclude)node_modules/'
  } | sort -u | while IFS= read -r f; do
    case "$f" in
      package.json | */package.json | tsconfig.json | */tsconfig.json)
        [ -f "$f.genie.ts" ] || echo "$f"
        ;;
    esac
  done
)
if [ -n "$missing" ]; then
  echo "Missing .genie.ts sources for:" >&2
  echo "$missing" >&2
  exit 1
fi
echo "All config files have .genie.ts sources"
