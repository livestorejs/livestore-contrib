#!/usr/bin/env bash
# Run each named root task (`pnpm run <task>`) in order and report every failure at the end, so one
# pass lists them all. Usage: run-all.sh <task>...
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

failed=()
for task in "$@"; do
  echo "::group::pnpm run $task"
  if ! pnpm run "$task"; then failed+=("$task"); fi
  echo "::endgroup::"
done

if [ "${#failed[@]}" -gt 0 ]; then
  printf 'Failed tasks:\n' >&2
  printf '  - %s\n' "${failed[@]}" >&2
  exit 1
fi
