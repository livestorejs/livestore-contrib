#!/usr/bin/env bash
# The pinned core submodule (repos/livestore). Usage: submodule.sh init | check
#   init   check it out when it is missing; an existing checkout is left alone, so a deliberately
#          moved core checkout is never reset (`check` reports the drift instead)
#   check  fail when the checkout differs from the committed pin
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

case "${1:-}" in
  init)
    if [ ! -e repos/livestore/.git ]; then git submodule update --init repos/livestore; fi
    ;;
  check)
    pinned=$(git rev-parse HEAD:repos/livestore)
    actual=$(git -C repos/livestore rev-parse HEAD)
    if [ "$pinned" != "$actual" ]; then
      echo "repos/livestore is at $actual but the committed pin is $pinned." >&2
      echo "Run: git submodule update repos/livestore (or commit the new pin)." >&2
      exit 1
    fi
    echo "repos/livestore matches the committed pin ($pinned)"
    ;;
  *) echo "Usage: submodule.sh init|check" >&2; exit 1 ;;
esac
