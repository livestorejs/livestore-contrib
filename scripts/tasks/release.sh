#!/usr/bin/env bash
# Contrib release tasks: they render the release manifests with Genie and drive
# `release/simulate-publish.mjs`. Every mode first verifies the core submodule matches its pin.
#
# Usage: release.sh <mode>
#   surface-check     validate the release workflow surface (Genie release-mode no-diff, unit tests,
#                     publish simulation)
#   snapshot-dryrun   dry-run a snapshot publish (GIT_SHA, LIVESTORE_CORE_GIT_SHA and both release
#                     versions are optional overrides)
#   snapshot-pack     pack an exact-SHA PR snapshot without registry credentials
#                     (GIT_SHA, PR_NUMBER, SNAPSHOT_OUT_DIR)
#   snapshot-publish  publish snapshot packages for GIT_SHA
#   dev | stable      publish matching contrib and core versions (LIVESTORE_RELEASE_VERSION,
#                     LIVESTORE_CORE_RELEASE_VERSION, LIVESTORE_RELEASE_MANIFEST)
#   stable-dryrun     pack and dry-run a hypothetical stable release without publishing
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

mode=${1:-}
bash scripts/tasks/submodule.sh check

case "$mode" in
  surface-check)
    core_version=$(core_release_version)
    if [ -z "$core_version" ]; then
      echo "Missing core version in repos/livestore/release/version.json" >&2
      exit 1
    fi
    if [ -f release/release-plan.json ]; then
      echo "Contrib release plans are intentionally disabled until release planning is added." >&2
      exit 1
    fi
    LIVESTORE_RELEASE_VERSION="$core_version" LIVESTORE_CORE_RELEASE_VERSION="$core_version" \
      bun genie/generate.ts --check
    node --test release/*.unit.test.mjs
    node release/simulate-publish.mjs
    echo "Core version authority available: $core_version"
    echo "Package publish simulation passed."
    ;;

  snapshot-dryrun)
    git_sha=${GIT_SHA:-$(git rev-parse HEAD)}
    core_sha=${LIVESTORE_CORE_GIT_SHA:-$(git rev-parse HEAD:repos/livestore)}
    release_version=${LIVESTORE_RELEASE_VERSION:-0.0.0-snapshot-$git_sha}
    core_release_version=${LIVESTORE_CORE_RELEASE_VERSION:-0.0.0-snapshot-$core_sha}
    LIVESTORE_RELEASE_VERSION="$release_version" LIVESTORE_CORE_RELEASE_VERSION="$core_release_version" \
      bun genie/generate.ts
    node release/simulate-publish.mjs --version "$release_version" --core-version "$core_release_version" --dry-run
    ;;

  snapshot-pack)
    : "${GIT_SHA:?GIT_SHA is required}"
    : "${PR_NUMBER:?PR_NUMBER is required}"
    : "${SNAPSHOT_OUT_DIR:?SNAPSHOT_OUT_DIR is required}"
    # The producer half runs on fork-authored code with no registry credentials, so it must never
    # be able to publish. Refuse outright if a token is present rather than relying on --pack-only.
    refuse_registry_token "The snapshot pack job must not run with registry credentials present."
    # Main-branch core commits do not publish an exact-SHA snapshot. Use the release version
    # declared by the pinned core checkout, then let --verify-core prove that cohort is installable.
    core_release_version=$(core_release_version)
    if [ -z "$core_release_version" ]; then
      echo "repos/livestore/release/version.json is missing version" >&2
      exit 1
    fi
    release_version="0.0.0-snapshot-pr.$PR_NUMBER.$GIT_SHA"
    LIVESTORE_RELEASE_VERSION="$release_version" bun genie/generate.ts
    node release/simulate-publish.mjs \
      --version "$release_version" \
      --core-version "$core_release_version" \
      --verify-core \
      --pack-only \
      --out-dir "$SNAPSHOT_OUT_DIR"
    ;;

  snapshot-publish)
    : "${GIT_SHA:?GIT_SHA is required}"
    core_sha=${LIVESTORE_CORE_GIT_SHA:-$(git rev-parse HEAD:repos/livestore)}
    release_version=${LIVESTORE_RELEASE_VERSION:-0.0.0-snapshot-$GIT_SHA}
    core_release_version=${LIVESTORE_CORE_RELEASE_VERSION:-0.0.0-snapshot-$core_sha}
    refuse_registry_token "npm snapshot publishing must use trusted publishing; token auth is not allowed in this task."
    LIVESTORE_RELEASE_VERSION="$release_version" LIVESTORE_CORE_RELEASE_VERSION="$core_release_version" \
      bun genie/generate.ts
    node release/simulate-publish.mjs --version "$release_version" --core-version "$core_release_version" --verify-core --publish
    ;;

  dev | stable)
    : "${LIVESTORE_RELEASE_VERSION:?LIVESTORE_RELEASE_VERSION is required}"
    : "${LIVESTORE_CORE_RELEASE_VERSION:?LIVESTORE_CORE_RELEASE_VERSION is required}"
    : "${LIVESTORE_RELEASE_MANIFEST:?LIVESTORE_RELEASE_MANIFEST is required}"
    if [ "$mode" = dev ]; then
      semver_pattern='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)-dev\.(0|[1-9][0-9]*)$'
      npm_tag=dev
    else
      semver_pattern='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
      npm_tag=latest
    fi
    if [[ ! "$LIVESTORE_RELEASE_VERSION" =~ $semver_pattern ]]; then
      echo "LIVESTORE_RELEASE_VERSION must be a $mode semver (for example $([ "$mode" = dev ] && echo 0.5.0-dev.0 || echo 0.5.0))" >&2
      exit 1
    fi
    if [ "$LIVESTORE_RELEASE_VERSION" != "$LIVESTORE_CORE_RELEASE_VERSION" ]; then
      echo "Contrib and core $mode release versions must match exactly." >&2
      exit 1
    fi
    refuse_registry_token "npm $mode publishing must use trusted publishing; token auth is not allowed in this task."
    # The versions are already exported; Genie and simulate-publish read them from the environment.
    bun genie/generate.ts
    pnpm install --no-frozen-lockfile
    bun genie/generate.ts --check
    node release/simulate-publish.mjs \
      --version "$LIVESTORE_RELEASE_VERSION" \
      --core-version "$LIVESTORE_CORE_RELEASE_VERSION" \
      --tag "$npm_tag" \
      --verify-core \
      --publish \
      --manifest-out "$LIVESTORE_RELEASE_MANIFEST"
    ;;

  stable-dryrun)
    : "${LIVESTORE_RELEASE_VERSION:?LIVESTORE_RELEASE_VERSION is required}"
    : "${LIVESTORE_CORE_RELEASE_VERSION:?LIVESTORE_CORE_RELEASE_VERSION is required}"
    bun genie/generate.ts
    node release/simulate-publish.mjs \
      --version "$LIVESTORE_RELEASE_VERSION" \
      --core-version "$LIVESTORE_CORE_RELEASE_VERSION" \
      --tag latest --dry-run
    ;;

  *)
    echo "Usage: release.sh surface-check|snapshot-dryrun|snapshot-pack|snapshot-publish|dev|stable|stable-dryrun" >&2
    exit 1
    ;;
esac
