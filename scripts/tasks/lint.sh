#!/usr/bin/env bash
# The repository's lint gate (CI's pr/quality job, with discord-bot:lint and submodule:check):
# formatting, oxlint, generated-file freshness and coverage, the lockfile and the workspace shape.
# With --fix, formatting, lint fixes and regeneration run first, then the remaining checks. Every
# check runs, so one pass lists every failure.
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

# The lint surface (oxfmt/oxlint walk these and apply their own ignore patterns).
paths=(
  apps packages tests/scenarios .github genie release
  .oxfmtrc.json .oxlintrc.json
  package.json.genie.ts pnpm-workspace.yaml.genie.ts tsconfig.check.json.genie.ts tsconfig.emit.json.genie.ts
)
# The root config is passed explicitly so its `jsPlugins` (core's vendored rules) always load.
oxlint=(oxlint -c .oxlintrc.json --import-plugin)

if [ "${1:-}" = --fix ]; then
  checks=(
    "oxfmt ${paths[*]}"
    "${oxlint[*]} --fix ${paths[*]}"
    "bun genie/generate.ts"
  )
else
  checks=(
    "oxfmt --check ${paths[*]}"
    "${oxlint[*]} ${paths[*]}"
    "bun genie/generate.ts --check"
  )
fi
checks+=(
  "bash scripts/tasks/genie-coverage.sh"
  "pnpm install --lockfile-only --frozen-lockfile --ignore-scripts"
  "bash scripts/tasks/workspace-shape-check.sh"
)

failed=()
for check in "${checks[@]}"; do
  echo "::group::$check"
  # Word splitting of $check is intended: each entry is one command line.
  # shellcheck disable=SC2086
  if ! $check; then failed+=("$check"); fi
  echo "::endgroup::"
done

if [ "${#failed[@]}" -gt 0 ]; then
  printf 'Lint failed:\n' >&2
  printf '  - %s\n' "${failed[@]}" >&2
  exit 1
fi
