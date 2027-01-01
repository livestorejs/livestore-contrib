#!/usr/bin/env bash
# Remove build artifacts (dist, tsbuildinfo) outside node_modules and the core checkout.
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

find . \( -name node_modules -o -name .git -o -name .devenv -o -name repos \) -prune -o \
  \( -type d -name dist -o -name '*.tsbuildinfo' \) -print0 |
  xargs -0 rm -rf
