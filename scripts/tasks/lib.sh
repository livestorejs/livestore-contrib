# shellcheck shell=bash
# Sourced by every task script: strict mode, the workspace root as cwd, and the workspace's
# binaries (oxfmt, oxlint, effect-tsgo, the `tsgo` shim, ...) on PATH, so a task behaves the same
# from any shell or cwd. `WORKSPACE_ROOT` is exported because several test setups read it.
set -euo pipefail
WORKSPACE_ROOT=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
export WORKSPACE_ROOT
cd "$WORKSPACE_ROOT"
export PATH="$WORKSPACE_ROOT/scripts/bin:$WORKSPACE_ROOT/node_modules/.bin:$PATH"

# The release version core's checkout declares (`repos/livestore/release/version.json`).
core_release_version() {
  node -e 'process.stdout.write(String(require("./repos/livestore/release/version.json").version ?? ""))'
}

# Publishing uses npm trusted publishing (OIDC); refuse to run when a registry token is present.
refuse_registry_token() {
  if [ -n "${NODE_AUTH_TOKEN:-}" ] || [ -n "${NPM_TOKEN:-}" ]; then
    echo "$1" >&2
    exit 1
  fi
}
