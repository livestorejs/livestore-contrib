# Keep the tag equal to .bun-version; the build fails below if they differ.
FROM oven/bun:1.4.4 AS bun

FROM node:24-bookworm-slim

# Git (with CA certificates for HTTPS remotes) lets the Compose shell run ordinary Git commands on
# the bind-mounted checkout. The image itself has no Git metadata (see .dockerignore).
RUN apt-get update \
  && apt-get install --yes --no-install-recommends ca-certificates git \
  && rm -rf /var/lib/apt/lists/*

# bunx is a symlink to the same binary; recreate it so `bunx ...` commands work.
COPY --from=bun /usr/local/bin/bun /usr/local/bin/bun
RUN ln -s bun /usr/local/bin/bunx

WORKDIR /workspace

COPY package.json .bun-version ./
RUN test "$(bun --version)" = "$(cat .bun-version)" \
  && npm install --global "$(node -p "require('./package.json').packageManager")"

COPY . .

# The bootstrap owns the tool checks, the core submodule check (the build context carries the
# submodule checkout, see .dockerignore) and the frozen install. The rest is a finite cold-start
# oracle: a TypeScript emit, the stable package unit tests, a CLI smoke, the node adapter
# integration suite, a representative Vite build and a local Worker build. Browser, Rust, release
# and native work runs outside the build.
RUN ./scripts/bootstrap.sh \
  && pnpm --dir packages/@livestore/solid exec tsc -b ../../../tsconfig.emit.json --pretty false \
  && pnpm run test:unit \
  && pnpm --dir packages/@livestore/cli exec bun src/bin.ts --help \
  && pnpm run test:integration:node-misc \
  && pnpm --dir examples/web-todomvc-solid run build \
  && pnpm --dir examples/web-todomvc-solid exec wrangler deploy --dry-run --outdir /tmp/wrangler-web-todomvc-solid
