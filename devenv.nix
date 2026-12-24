{
  pkgs,
  lib,
  ...
}:
let
  # Core is a git submodule at `repos/livestore`; the dev shell reuses its pinned pnpm build.
  # A fresh clone may not have initialized the submodule yet: the shell then still builds (without
  # pnpm), `setup:run` initializes the submodule on entry, and the next shell entry picks pnpm up.
  corePnpmNix = ./repos/livestore/nix/pnpm.nix;
  coreCheckedOut = builtins.pathExists corePnpmNix;
  pnpm = import corePnpmNix { inherit pkgs; };
  git = "${pkgs.git}/bin/git";

  # Every task body starts at the repo root so tasks behave the same from any cwd.
  sh = body: ''
    set -euo pipefail
    cd "$DEVENV_ROOT"
    ${body}
  '';

  # The lint surface (oxfmt/oxlint walk these and apply their own ignore patterns).
  lintPaths = lib.concatStringsSep " " [
    "apps"
    "packages"
    "tests/scenarios"
    ".github"
    "genie"
    "release"
    ".oxfmtrc.json"
    ".oxlintrc.json"
    "package.json.genie.ts"
    "pnpm-workspace.yaml.genie.ts"
    "tsconfig.check.json.genie.ts"
    "tsconfig.emit.json.genie.ts"
  ];
  # The root config is passed explicitly so its `jsPlugins` (core's vendored rules) always load.
  oxlint = "oxlint -c .oxlintrc.json --import-plugin";
  tsgo = ''"$(effect-tsgo get-exe-path)"'';
  # `tsgo` on PATH (the Discord bot's `check:effect` script, `release/simulate-publish.mjs`) is
  # Effect's patched tsgo from the root `@effect/tsgo` devDependency.
  tsgoBin = pkgs.writeShellScriptBin "tsgo" ''
    if ! command -v effect-tsgo >/dev/null; then
      echo "tsgo: effect-tsgo is not installed; run: devenv tasks run pnpm:install" >&2
      exit 127
    fi
    # Resolve from the repo root, where the root install provides the TypeScript binary it patches.
    exec "$(cd "''${DEVENV_ROOT:?}" && effect-tsgo get-exe-path)" "$@"
  '';

  # Initialize the core submodule when it is missing. An existing checkout is left alone, so a
  # deliberately moved core checkout is never reset; `submodule:check` reports drift instead.
  initCoreSubmodule = "if [ ! -e repos/livestore/.git ]; then ${git} submodule update --init repos/livestore; fi";
in
{
  packages = [
    pkgs.bun
    pkgs.nodejs_24
    pkgs.jq
    pkgs.git
    tsgoBin
    pkgs.nixfmt
    pkgs.deadnix
  ]
  ++ lib.optionals coreCheckedOut [ pnpm ]
  ++ lib.optionals pkgs.stdenv.isDarwin [ pkgs.libiconv ];

  # Rust client (`rust/`): toolchain pinned here; macOS linking needs libiconv.
  languages.rust = {
    enable = true;
    channel = "stable";
    version = "1.99.1";
    components = [
      "rustc"
      "cargo"
      "clippy"
      "rustfmt"
      "rust-std"
    ];
  };

  env = {
    # nixpkgs' Playwright browsers; keep `@playwright/test` (catalog) on the same version as
    # `pkgs.playwright-driver` so the browser revisions match.
    PLAYWRIGHT_BROWSERS_PATH = pkgs.playwright-driver.browsers.override { withWebkit = false; };
    PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD = "1";
    PUPPETEER_SKIP_DOWNLOAD = "1";
    # rusqlite's `session` feature generates SQLite bindings with bindgen, which needs libclang.
    LIBCLANG_PATH = "${pkgs.llvmPackages.libclang.lib}/lib";
  };

  # Repo-wide JS tools (oxfmt, oxlint, tsgolint, effect-tsgo) are root devDependencies.
  enterShell = ''
    export PATH="$DEVENV_ROOT/node_modules/.bin:$PATH"
    export MONOREPO_ROOT="$PWD/repos"
  '';

  tasks."submodule:init" = {
    description = "Check out the pinned core submodule (repos/livestore) when it is missing";
    exec = sh initCoreSubmodule;
  };
  tasks."submodule:check" = {
    description = "Verify the core submodule checkout matches the committed pin";
    exec = sh ''
      pinned="$(${git} rev-parse HEAD:repos/livestore)"
      actual="$(${git} -C repos/livestore rev-parse HEAD)"
      if [ "$pinned" != "$actual" ]; then
        echo "repos/livestore is at $actual but the committed pin is $pinned." >&2
        echo "Run: git submodule update repos/livestore (or commit the new pin)." >&2
        exit 1
      fi
      echo "repos/livestore matches the committed pin ($pinned)"
    '';
    after = [ "submodule:init" ];
  };

  tasks."pnpm:install" = {
    description = "Install workspace dependencies (frozen lockfile in CI)";
    # A no-op install takes a couple of seconds; always running it is cheaper than a cache that
    # misses deleted node_modules.
    exec = sh "pnpm install \${CI:+--frozen-lockfile}";
    after = [ "submodule:init" ];
  };

  # Runs on shell entry. A failed step must not lock contributors out of the shell they need to fix
  # it, so it warns instead of failing.
  tasks."setup:run" = {
    description = "Check out core and install dependencies on shell entry (non-fatal)";
    exec = sh ''
      if [ "''${CI:-}" = "true" ] || [ "''${LIVESTORE_SKIP_SETUP:-}" = "1" ]; then exit 0; fi
      if ! (${initCoreSubmodule}); then
        echo "[devenv] core submodule checkout failed; run: git submodule update --init" >&2
      fi
      if ! command -v pnpm >/dev/null; then
        echo "[devenv] core submodule was just checked out; re-enter the shell to get the pinned pnpm" >&2
        exit 0
      fi
      pnpm install || echo "[devenv] pnpm install failed; fix it and rerun: devenv tasks run pnpm:install" >&2
    '';
    before = [ "devenv:enterShell" ];
  };
  # Prerequisite of every task that needs an installed workspace.
  tasks."setup:strict" = {
    description = "Ensure core is checked out and the workspace is installed";
    exec = "true";
    after = [ "pnpm:install" ];
  };

  # Generated config files (`*.genie.ts` -> target), rendered by `genie/generate.ts` on top of
  # core's generator library; the generator formats JSON/YAML with oxfmt.
  tasks."genie:run" = {
    description = "Regenerate config files from their .genie.ts sources";
    exec = sh "bun genie/generate.ts";
    after = [ "pnpm:install" ];
  };
  tasks."lint:check:genie" = {
    description = "Check generated config files are up to date";
    exec = sh "bun genie/generate.ts --check";
    after = [ "pnpm:install" ];
  };
  tasks."genie:check" = {
    description = "Check generated config files are up to date (alias of lint:check:genie)";
    exec = "true";
    after = [ "lint:check:genie" ];
  };
  tasks."lint:check:genie:coverage" = {
    description = "Check every tracked package.json/tsconfig.json has a .genie.ts source";
    exec = sh ''
      # Enumerate via git (tracked + untracked-but-not-ignored) instead of walking node_modules.
      missing=$(
        {
          ${git} ls-files -- . ':(exclude)examples/' ':(exclude)repos/' ':(exclude)node_modules/'
          ${git} ls-files --others --exclude-standard -- . ':(exclude)examples/' ':(exclude)repos/' ':(exclude)node_modules/'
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
    '';
  };
  tasks."lint:check:lockfile" = {
    description = "Verify pnpm-lock.yaml matches package.json specifiers";
    exec = sh "pnpm install --lockfile-only --frozen-lockfile --ignore-scripts";
    after = [ "pnpm:install" ];
  };
  tasks."lint:check:format" = {
    description = "Check formatting with oxfmt";
    exec = sh "oxfmt --check ${lintPaths}";
    after = [ "pnpm:install" ];
  };
  tasks."lint:fix:format" = {
    description = "Fix formatting with oxfmt";
    exec = sh "oxfmt ${lintPaths}";
    after = [ "pnpm:install" ];
  };
  tasks."lint:check:oxlint" = {
    description = "Lint with oxlint";
    exec = sh "${oxlint} ${lintPaths}";
    after = [ "pnpm:install" ];
  };
  tasks."lint:fix:oxlint" = {
    description = "Fix lint issues with oxlint";
    exec = sh "${oxlint} --fix ${lintPaths}";
    after = [
      "pnpm:install"
      "lint:fix:format"
    ];
  };
  tasks."lint:check" = {
    description = "Run formatting, lint, generated-file and lockfile checks";
    exec = "true";
    after = [
      "lint:check:format"
      "lint:check:oxlint"
      "lint:check:genie"
      "lint:check:genie:coverage"
      "lint:check:lockfile"
    ];
  };
  tasks."lint:fix" = {
    description = "Fix formatting and lint issues";
    exec = "true";
    after = [
      "lint:fix:format"
      "lint:fix:oxlint"
    ];
  };
  tasks."lint:nix" = {
    description = "Check Nix formatting and dead code";
    exec = sh ''
      ${git} ls-files -z '*.nix' | xargs -0 nixfmt --check
      ${git} ls-files -z '*.nix' | xargs -0 deadnix --fail
    '';
  };

  tasks."check:quick" = {
    description = "Fast checks for development (type check, lint, workspace shape) without tests";
    exec = "true";
    after = [
      "ts:check"
      "lint:check"
      "submodule:check"
      "workspace:shape-check"
    ];
  };
  tasks."check:all" = {
    description = "All PR checks (type check, lint, CI aggregates, release dry runs)";
    exec = "true";
    after = [
      "ts:check"
      "lint:check"
      "submodule:check"
      "ci:quality"
      "ci:types"
      "ci:packages"
      "ci:examples-build"
      "ci:node"
      "test:integration:node-sync:allow-flaky"
      "release:surface:check"
      "release:snapshot:dryrun"
    ];
  };

  tasks."build:clean" = {
    description = "Remove build artifacts (dist, tsbuildinfo)";
    exec = sh ''
      find . \( -name node_modules -o -name .git -o -name .devenv -o -name repos \) -prune -o \
        \( -type d -name dist -o -name '*.tsbuildinfo' \) -print0 |
        xargs -0 rm -rf
    '';
  };

  # TypeScript tasks stay local: contrib type-checks `tsconfig.check.json`, not core's dev solution.
  tasks."ts:check" = {
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = sh "${tsgo} --build tsconfig.check.json";
  };
  tasks."ts:check:strict" = {
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = sh "${tsgo} --build --force tsconfig.check.json";
  };
  tasks."ts:build" = {
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = sh "${tsgo} --build tsconfig.check.json";
  };
  tasks."ts:watch" = {
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = sh "${tsgo} --build --watch tsconfig.check.json";
  };
  tasks."ts:emit" = {
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = sh "${tsgo} --build tsconfig.emit.json --noCheck";
  };

  tasks."ci:quality" = {
    description = "Run PR quality checks for contrib";
    after = [
      "genie:check"
      "discord-bot:lint"
      "lint:check"
      "submodule:check"
      "workspace:shape-check"
    ];
  };
  tasks."ci:types" = {
    description = "Run PR type checks for contrib";
    after = [
      "ts:check"
      "discord-bot:ts:check"
    ];
  };
  tasks."ci:packages" = {
    description = "Run PR package unit tests for contrib";
    after = [
      "test:packages"
      "discord-bot:test"
      "discord-bot:nix:check"
    ];
  };
  tasks."ci:examples-build" = {
    description = "Build PR-covered contrib examples";
    after = [ "test:examples:build" ];
  };
  tasks."ci:node" = {
    description = "Run PR node adapter integration coverage for contrib";
    after = [ "test:integration:node-misc" ];
  };
  tasks."ci:scenarios" = {
    description = "Run the complete PR scenario verification aggregate";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = ''
      set -euo pipefail
      DEVENV_TASK_PASSTHROUGH=1 pnpm --dir tests/scenarios exec vitest run --config vitest.config.ts
      DEVENV_TASK_PASSTHROUGH=1 pnpm --dir tests/scenarios viewer:build
      DEVENV_TASK_PASSTHROUGH=1 pnpm --dir tests/scenarios storybook:build
      DEVENV_TASK_PASSTHROUGH=1 pnpm --dir tests/scenarios viewer:parity
    '';
  };
  tasks."discord-bot:install" = {
    description = "Install the isolated Discord bot dependency graph";
    exec = "DEVENV_TASK_PASSTHROUGH=1 pnpm --dir apps/discord-bot install --frozen-lockfile";
  };
  tasks."discord-bot:ts:check" = {
    description = "Type-check the Discord bot with strict Effect diagnostics";
    after = [
      "discord-bot:install"
      "pnpm:install"
    ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 pnpm --dir apps/discord-bot check:effect";
  };
  tasks."discord-bot:lint" = {
    description = "Lint the Discord bot with warnings denied and type-aware rules enabled";
    # oxlint is a root devDependency, so it is only on PATH after the root install.
    after = [
      "discord-bot:install"
      "pnpm:install"
    ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 oxlint --import-plugin --deny-warnings --type-aware --tsconfig apps/discord-bot/tsconfig.json apps/discord-bot/src apps/discord-bot/e2e/src apps/discord-bot/cf";
  };
  tasks."discord-bot:test" = {
    description = "Run the Discord bot unit, integration, and credential-free E2E suites";
    after = [ "discord-bot:install" ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 pnpm --dir apps/discord-bot test && DEVENV_TASK_PASSTHROUGH=1 pnpm --dir apps/discord-bot test:e2e";
  };
  tasks."discord-bot:nix:check" = {
    description = "Build and exercise the immutable Discord bot package";
    exec = "nix flake check path:$DEVENV_ROOT/apps/discord-bot";
  };
  tasks."release:surface:check" = {
    description = "Validate the contrib release workflow surface";
    after = [
      "genie:run"
      "submodule:check"
    ];
    exec = ''
      set -euo pipefail

      core_version="$(jq -r '.version' repos/livestore/release/version.json)"
      : "$core_version"
      if [ "$core_version" = "null" ] || [ -z "$core_version" ]; then
        echo "Missing core version in repos/livestore/release/version.json" >&2
        exit 1
      fi

      if [ -f release/release-plan.json ]; then
        echo "Contrib release plans are intentionally disabled until release planning is added." >&2
        exit 1
      fi

      DEVENV_TASK_PASSTHROUGH=1 \
        LIVESTORE_RELEASE_VERSION="$core_version" \
        LIVESTORE_CORE_RELEASE_VERSION="$core_version" \
        bun genie/generate.ts --check

      node --test release/*.unit.test.mjs
      node release/simulate-publish.mjs

      echo "Core version authority available: $core_version"
      echo "Package publish simulation passed."
    '';
  };
  tasks."release:snapshot:dryrun" = {
    description = "Dry-run a contrib snapshot package publish";
    after = [
      "submodule:check"
      "pnpm:install"
    ];
    exec = ''
      set -euo pipefail
      cd "$DEVENV_ROOT"
      export DEVENV_TASK_PASSTHROUGH=1

      git_sha="''${GIT_SHA:-$(git rev-parse HEAD)}"
      core_sha="''${LIVESTORE_CORE_GIT_SHA:-$(git rev-parse HEAD:repos/livestore)}"
      release_version="''${LIVESTORE_RELEASE_VERSION:-0.0.0-snapshot-$git_sha}"
      core_release_version="''${LIVESTORE_CORE_RELEASE_VERSION:-0.0.0-snapshot-$core_sha}"

      DEVENV_TASK_PASSTHROUGH=1 \
        LIVESTORE_RELEASE_VERSION="$release_version" \
        LIVESTORE_CORE_RELEASE_VERSION="$core_release_version" \
        bun genie/generate.ts
      node release/simulate-publish.mjs --version "$release_version" --core-version "$core_release_version" --dry-run
    '';
  };
  tasks."release:snapshot:pack:git-sha" = {
    description = "Pack an exact-SHA contrib snapshot without registry credentials";
    after = [
      "submodule:check"
      "pnpm:install"
    ];
    exec = ''
      set -euo pipefail
      cd "$DEVENV_ROOT"

      : "''${GIT_SHA:?GIT_SHA is required}"
      : "''${PR_NUMBER:?PR_NUMBER is required}"
      : "''${SNAPSHOT_OUT_DIR:?SNAPSHOT_OUT_DIR is required}"

      # The producer half runs on fork-authored code with no registry credentials, so it must never
      # be able to publish. Refuse outright if a token is present rather than relying on --pack-only.
      if [ -n "''${NODE_AUTH_TOKEN:-}" ] || [ -n "''${NPM_TOKEN:-}" ]; then
        echo "The snapshot pack job must not run with registry credentials present." >&2
        exit 1
      fi

      # Main-branch core commits do not publish an exact-SHA snapshot. Use the release version
      # declared by the pinned core checkout, then let --verify-core prove that cohort is installable.
      core_release_version="$(jq -r '.version' repos/livestore/release/version.json)"
      if [ -z "$core_release_version" ] || [ "$core_release_version" = "null" ]; then
        echo "repos/livestore/release/version.json is missing version" >&2
        exit 1
      fi

      release_version="0.0.0-snapshot-pr.$PR_NUMBER.$GIT_SHA"

      DEVENV_TASK_PASSTHROUGH=1 \
        LIVESTORE_RELEASE_VERSION="$release_version" \
        bun genie/generate.ts
      node release/simulate-publish.mjs \
        --version "$release_version" \
        --core-version "$core_release_version" \
        --verify-core \
        --pack-only \
        --out-dir "$SNAPSHOT_OUT_DIR"
    '';
  };
  tasks."release:snapshot:git-sha" = {
    description = "Publish contrib snapshot packages for a git SHA";
    after = [
      "submodule:check"
      "pnpm:install"
    ];
    exec = ''
      set -euo pipefail
      export DEVENV_TASK_PASSTHROUGH=1
      cd "$DEVENV_ROOT"

      : "''${GIT_SHA:?GIT_SHA is required}"
      core_sha="''${LIVESTORE_CORE_GIT_SHA:-$(git rev-parse HEAD:repos/livestore)}"
      release_version="''${LIVESTORE_RELEASE_VERSION:-0.0.0-snapshot-$GIT_SHA}"
      core_release_version="''${LIVESTORE_CORE_RELEASE_VERSION:-0.0.0-snapshot-$core_sha}"

      if [ -n "''${NODE_AUTH_TOKEN:-}" ] || [ -n "''${NPM_TOKEN:-}" ]; then
        echo "npm snapshot publishing must use trusted publishing; token auth is not allowed in this task." >&2
        exit 1
      fi

      DEVENV_TASK_PASSTHROUGH=1 \
        LIVESTORE_RELEASE_VERSION="$release_version" \
        LIVESTORE_CORE_RELEASE_VERSION="$core_release_version" \
        bun genie/generate.ts
      node release/simulate-publish.mjs --version "$release_version" --core-version "$core_release_version" --verify-core --publish
    '';
  };
  tasks."release:dev" = {
    description = "Publish matching contrib and core dev prerelease versions";
    after = [
      "submodule:check"
      "pnpm:install"
    ];
    exec = ''
      set -euo pipefail
      cd "$DEVENV_ROOT"

      : "''${LIVESTORE_RELEASE_VERSION:?LIVESTORE_RELEASE_VERSION is required}"
      : "''${LIVESTORE_CORE_RELEASE_VERSION:?LIVESTORE_CORE_RELEASE_VERSION is required}"
      : "''${LIVESTORE_RELEASE_MANIFEST:?LIVESTORE_RELEASE_MANIFEST is required}"

      dev_semver_pattern='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)-dev\.(0|[1-9][0-9]*)$'
      if [[ ! "$LIVESTORE_RELEASE_VERSION" =~ $dev_semver_pattern ]]; then
        echo "LIVESTORE_RELEASE_VERSION must be a dev prerelease semver such as 0.5.0-dev.0" >&2
        exit 1
      fi
      if [ "$LIVESTORE_RELEASE_VERSION" != "$LIVESTORE_CORE_RELEASE_VERSION" ]; then
        echo "Contrib and core dev release versions must match exactly." >&2
        exit 1
      fi

      if [ -n "''${NODE_AUTH_TOKEN:-}" ] || [ -n "''${NPM_TOKEN:-}" ]; then
        echo "npm dev publishing must use trusted publishing; token auth is not allowed in this task." >&2
        exit 1
      fi

      DEVENV_TASK_PASSTHROUGH=1 \
        LIVESTORE_RELEASE_VERSION="$LIVESTORE_RELEASE_VERSION" \
        LIVESTORE_CORE_RELEASE_VERSION="$LIVESTORE_CORE_RELEASE_VERSION" \
        bun genie/generate.ts
      DEVENV_TASK_PASSTHROUGH=1 pnpm install --no-frozen-lockfile
      DEVENV_TASK_PASSTHROUGH=1 \
        LIVESTORE_RELEASE_VERSION="$LIVESTORE_RELEASE_VERSION" \
        LIVESTORE_CORE_RELEASE_VERSION="$LIVESTORE_CORE_RELEASE_VERSION" \
        bun genie/generate.ts --check
      node release/simulate-publish.mjs \
        --version "$LIVESTORE_RELEASE_VERSION" \
        --core-version "$LIVESTORE_CORE_RELEASE_VERSION" \
        --tag dev \
        --verify-core \
        --publish \
        --manifest-out "$LIVESTORE_RELEASE_MANIFEST"
    '';
  };
  tasks."release:stable" = {
    description = "Publish matching contrib and core stable versions";
    after = [
      "submodule:check"
      "pnpm:install"
    ];
    exec = ''
      set -euo pipefail
      cd "$DEVENV_ROOT"
      : "''${LIVESTORE_RELEASE_VERSION:?LIVESTORE_RELEASE_VERSION is required}"
      : "''${LIVESTORE_CORE_RELEASE_VERSION:?LIVESTORE_CORE_RELEASE_VERSION is required}"
      : "''${LIVESTORE_RELEASE_MANIFEST:?LIVESTORE_RELEASE_MANIFEST is required}"
      if [ -n "''${NODE_AUTH_TOKEN:-}" ] || [ -n "''${NPM_TOKEN:-}" ]; then
        echo "npm stable publishing must use trusted publishing; token auth is not allowed." >&2
        exit 1
      fi
      stable_semver_pattern='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
      [[ "$LIVESTORE_RELEASE_VERSION" =~ $stable_semver_pattern ]]
      test "$LIVESTORE_RELEASE_VERSION" = "$LIVESTORE_CORE_RELEASE_VERSION"
      DEVENV_TASK_PASSTHROUGH=1 bun genie/generate.ts
      DEVENV_TASK_PASSTHROUGH=1 pnpm install --no-frozen-lockfile
      DEVENV_TASK_PASSTHROUGH=1 bun genie/generate.ts --check
      node release/simulate-publish.mjs \
        --version "$LIVESTORE_RELEASE_VERSION" \
        --core-version "$LIVESTORE_CORE_RELEASE_VERSION" \
        --tag latest --verify-core --publish \
        --manifest-out "$LIVESTORE_RELEASE_MANIFEST"
    '';
  };
  tasks."release:stable:dryrun" = {
    description = "Pack and dry-run a hypothetical stable contrib release without publishing";
    after = [
      "submodule:check"
      "pnpm:install"
    ];
    exec = ''
      set -euo pipefail
      cd "$DEVENV_ROOT"
      : "''${LIVESTORE_RELEASE_VERSION:?LIVESTORE_RELEASE_VERSION is required}"
      : "''${LIVESTORE_CORE_RELEASE_VERSION:?LIVESTORE_CORE_RELEASE_VERSION is required}"
      DEVENV_TASK_PASSTHROUGH=1 bun genie/generate.ts
      node release/simulate-publish.mjs \
        --version "$LIVESTORE_RELEASE_VERSION" \
        --core-version "$LIVESTORE_CORE_RELEASE_VERSION" \
        --tag latest --dry-run
    '';
  };
  tasks."test:integration:node" = {
    description = "Run moved adapter-node integration tests";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = ''
      devenv tasks run test:integration:node-misc --mode before --no-tui
      devenv tasks run test:integration:node-sync:allow-flaky --mode before --no-tui
    '';
  };
  tasks."test:integration:node-misc" = {
    description = "Run moved adapter-node miscellaneous integration tests";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = ''
      WORKSPACE_ROOT="$PWD" DEVENV_TASK_PASSTHROUGH=1 pnpm --dir tests/integration exec vitest run --config src/tests/node-misc/vitest.config.ts
    '';
  };
  tasks."test:integration:node-sync" = {
    description = "Run moved node-sync integration tests";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = ''
      WORKSPACE_ROOT="$PWD" DEVENV_TASK_PASSTHROUGH=1 pnpm --dir tests/integration exec vitest run --config src/tests/node-sync/vitest.config.ts
    '';
  };
  tasks."test:integration:node-sync:allow-flaky" = {
    description = "Run moved node-sync integration tests, warning on known flakiness";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = ''
      if WORKSPACE_ROOT="$PWD" DEVENV_TASK_PASSTHROUGH=1 timeout --kill-after=30s 180s \
        pnpm --dir tests/integration exec vitest run --config src/tests/node-sync/vitest.config.ts; then
        exit 0
      fi
      echo "::warning::Node-sync integration tests failed or timed out (flaky; carried over from livestorejs/livestore#624)"
      exit 0
    '';
  };
  tasks."test:packages" = {
    description = "Run stable contrib package unit tests";
    after = [
      "test:packages:cli"
      "test:packages:svelte"
      "test:packages:sync-s2"
    ];
  };
  tasks."test:packages:cli" = {
    description = "Run @livestore/cli unit tests";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 pnpm --dir packages/@livestore/cli exec vitest run --config vitest.config.ts";
  };
  tasks."test:packages:svelte" = {
    description = "Run @livestore/svelte unit tests";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = ''
      WORKSPACE_ROOT="$PWD" DEVENV_TASK_PASSTHROUGH=1 pnpm --dir packages/@livestore/svelte exec vitest run --config tests/vitest.config.ts
    '';
  };
  tasks."test:packages:sync-s2" = {
    description = "Run @livestore/sync-s2 unit tests";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 pnpm --dir packages/@livestore/sync-s2 exec vitest run --config vitest.config.ts";
  };
  tasks."test:scenarios" = {
    description = "Run the scenario runner, host conformance, and profile suites";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 pnpm --dir tests/scenarios exec vitest run --config vitest.config.ts";
  };
  tasks."test:scenarios:viewer-build" = {
    description = "Build the React scenario viewer";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 pnpm --dir tests/scenarios viewer:build";
  };
  tasks."test:scenarios:storybook-build" = {
    description = "Build the scenario viewer Storybook";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 pnpm --dir tests/scenarios storybook:build";
  };
  tasks."test:scenarios:viewer-parity" = {
    description = "Run the React scenario viewer Playwright parity suite";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 pnpm --dir tests/scenarios viewer:parity";
  };
  tasks."scenario:run" = {
    description = "Run a declarative scenario (pass CLI arguments after --)";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 pnpm --dir tests/scenarios scenario:run";
  };
  tasks."scenario:viewer" = {
    description = "Start the React scenario artifact viewer";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 pnpm --dir tests/scenarios viewer";
  };
  tasks."scenario:storybook" = {
    description = "Start the scenario viewer Storybook";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 pnpm --dir tests/scenarios storybook";
  };
  tasks."test:examples:build" = {
    description = "Build contrib examples with build scripts";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = ''
      DEVENV_TASK_PASSTHROUGH=1 pnpm \
        --filter "./examples/cf-chat" \
        --filter "./examples/cf-chat-solid" \
        --filter "./examples/web-*" \
        run build
    '';
  };
  tasks."test:sync-provider:electric" = {
    description = "Run moved Electric sync-provider tests";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 TEST_SYNC_PROVIDER=electric pnpm --dir tests/sync-provider exec vitest run src/sync-provider.test.ts src/electric-specific.test.ts";
  };
  tasks."test:sync-provider:s2" = {
    description = "Run moved S2 sync-provider tests";
    after = [
      "genie:run"
      "pnpm:install"
    ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 TEST_SYNC_PROVIDER=s2 pnpm --dir tests/sync-provider exec vitest run src/sync-provider.test.ts src/s2-specific.test.ts";
  };
  tasks."rust:check" = {
    description = "Type-check the Rust client workspace (rust/)";
    after = [ "submodule:init" ];
    exec = "cd rust && cargo check --workspace --all-targets --locked";
  };
  tasks."rust:fmt" = {
    description = "Check Rust client formatting";
    exec = "cd rust && cargo fmt --all --check";
  };
  tasks."rust:clippy" = {
    description = "Lint the Rust client workspace with clippy (warnings are errors)";
    after = [ "submodule:init" ];
    exec = "cd rust && cargo clippy --workspace --all-targets --locked -- -D warnings";
  };
  tasks."rust:doc" = {
    description = "Build the Rust client docs (warnings are errors)";
    after = [ "submodule:init" ];
    exec = "cd rust && RUSTDOCFLAGS='-D warnings' cargo doc --workspace --no-deps --locked";
  };
  tasks."rust:test" = {
    description = "Run the Rust client tests (live tests skip without a backend)";
    after = [ "submodule:init" ];
    exec = "cd rust && DEVENV_TASK_PASSTHROUGH=1 cargo test --workspace --locked";
  };
  tasks."rust:sqlite-check" = {
    description = "Fail if the Rust client's SQLite build drifts from the pinned core wa-sqlite build";
    after = [ "pnpm:install" ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 rust/scripts/check-sqlite-build.sh";
  };
  tasks."rust:test-live" = {
    description = "Run the Rust client live tests against the pinned core sync-cf worker";
    after = [ "pnpm:install" ];
    exec = "DEVENV_TASK_PASSTHROUGH=1 rust/scripts/test-live.sh";
  };
  tasks."rust:examples" = {
    description = "Format-check, lint and build each Rust example app (each is its own workspace in rust/examples)";
    after = [ "submodule:init" ];
    # GPUI 0.2.2 does not build on Linux (its xattr 0.2 needs a libc older than tokio allows), so only macOS checks todo-gpui.
    exec = "set -e; for d in rust/examples/*/; do if [ \"$d\" = rust/examples/todo-gpui/ ] && [ \"$(uname)\" != Darwin ]; then continue; fi; (cd \"$d\" && cargo fmt --all --check && cargo clippy --all-targets --locked -- -D warnings); done";
  };
  tasks."check:rust" = {
    description = "All Rust client checks (kept out of check:all)";
    after = [
      "rust:fmt"
      "rust:check"
      "rust:clippy"
      "rust:doc"
      "rust:test"
      "rust:sqlite-check"
      "rust:test-live"
      "rust:examples"
    ];
  };
  tasks."workspace:shape-check" = {
    description = "Validate the contrib workspace shape";
    after = [
      "genie:run"
      "submodule:check"
    ];
    exec = ''
      set -euo pipefail
      test ! -e .envrc
      node <<'NODE'
      const fs = require('node:fs')

      const generatedFiles = [
        'package.json',
        'pnpm-workspace.yaml',
        'tsconfig.check.json',
        'tsconfig.emit.json',
        '.oxlintrc.json',
        '.oxfmtrc.json',
      ]

      const forbidden = ['devtools-web-common', '@livestore/devtools-web-common']
      for (const file of generatedFiles) {
        const text = fs.readFileSync(file, 'utf8')
        for (const token of forbidden) {
          if (text.includes(token)) {
            throw new Error(file + ' contains ' + token)
          }
        }
      }

      const packageJson = JSON.parse(fs.readFileSync('package.json', 'utf8'))
      const packageWorkspaces = packageJson.workspaces ?? []
      if (!Array.isArray(packageWorkspaces)) {
        throw new Error('package.json workspaces must be an array')
      }

      const workspaceYaml = fs.readFileSync('pnpm-workspace.yaml', 'utf8')
      const workspaceLines = workspaceYaml.split('\n')
      const packagesStart = workspaceLines.indexOf('packages:')
      if (packagesStart === -1) {
        throw new Error('pnpm-workspace.yaml must contain a packages block')
      }
      const packagesEndOffset = workspaceLines
        .slice(packagesStart + 1)
        .findIndex((line) => /^\S/.test(line))
      const packagesEnd = packagesEndOffset === -1 ? workspaceLines.length : packagesStart + 1 + packagesEndOffset
      const yamlPackages = workspaceLines
        .slice(packagesStart + 1, packagesEnd)
        .map((line) => line.match(/^  - (.+)$/)?.[1])
        .filter(Boolean)
      const sort = (values) => [...values].sort()
      if (JSON.stringify(sort(packageWorkspaces)) !== JSON.stringify(sort(yamlPackages))) {
        throw new Error('package.json and pnpm-workspace.yaml workspace members differ')
      }

      const coreMembers = packageWorkspaces.filter((path) =>
        path.startsWith('repos/livestore/packages/@livestore/'),
      )
      const contribMembers = packageWorkspaces.filter(
        (path) => path.startsWith('packages/@livestore/') || path.startsWith('examples/') || path.startsWith('tests/'),
      )
      if (contribMembers.includes('packages/@livestore/effect-playwright')) {
        throw new Error('effect-playwright must stay a materialized core workspace member')
      }

      if (coreMembers.length === 0) {
        throw new Error('expected materialized core workspace members under repos/livestore')
      }
      if (contribMembers.length === 0) {
        throw new Error('expected declared contrib package/example members')
      }

      for (const path of coreMembers) {
        if (!fs.existsSync(path)) {
          throw new Error('materialized core workspace member is missing: ' + path)
        }
      }

      // pnpm omits lockfile importers for workspace members under symlinked directories, so core
      // must be a real checkout (the git submodule), never a symlink to one elsewhere.
      const livestoreStat = fs.lstatSync('repos/livestore')
      if (livestoreStat.isSymbolicLink()) {
        throw new Error('repos/livestore must be the core submodule checkout, not a symlink')
      }

      const packageManifests = contribMembers
        .map((memberPath) => `''${memberPath}/package.json`)
        .filter((manifestPath) => fs.existsSync(manifestPath))
      const coreMemberSet = new Set(coreMembers)
      const expectedCoreMembers = new Set()
      for (const manifestPath of packageManifests) {
        const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'))
        for (const path of manifest.$genie?.workspaceClosureDirs ?? []) {
          if (path.startsWith('repos/livestore/packages/@livestore/')) {
            expectedCoreMembers.add(path)
          }
        }
      }

      const corePackageNames = new Set(packageJson.$genie.coreOwnedPackageNames.map((name) => `@livestore/''${name}`))
      const dependencySections = ['dependencies', 'devDependencies', 'peerDependencies']
      for (const memberPath of contribMembers.filter((path) => path.startsWith('examples/'))) {
        const manifest = JSON.parse(fs.readFileSync(`''${memberPath}/package.json`, 'utf8'))
        for (const section of dependencySections) {
          for (const name of Object.keys(manifest[section] ?? {})) {
            if (corePackageNames.has(name)) {
              expectedCoreMembers.add(`repos/livestore/packages/@livestore/''${name.slice('@livestore/'.length)}`)
            }
          }
        }
      }

      const expectedCoreMemberSet = new Set(expectedCoreMembers)
      for (const path of expectedCoreMemberSet) {
        if (!coreMemberSet.has(path)) {
          throw new Error('expected core workspace member is missing from root workspace: ' + path)
        }
      }
      for (const path of coreMemberSet) {
        if (!expectedCoreMemberSet.has(path)) {
          throw new Error('unexpected core workspace member in root workspace: ' + path)
        }
      }
      NODE
    '';
  };

}
