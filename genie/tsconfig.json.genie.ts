import { baseTsconfigCompilerOptions, tsconfigJson } from './repo.ts'

/**
 * Type-checks contrib's config generator: `genie/**`, the runner and every `*.genie.ts` source,
 * plus the core generator modules they import through the submodule. Sources run directly with
 * bun, so nothing is emitted. Globs skip dot-directories and dotfiles unless a pattern segment
 * starts with `.`, hence the explicit dot entries. Core's own sources under `repos/` are checked by
 * core's CI, so only what contrib imports from them is pulled in here.
 */
export default tsconfigJson({
  compilerOptions: {
    ...baseTsconfigCompilerOptions,
    module: 'ESNext',
    moduleResolution: 'Bundler',
    moduleDetection: 'force',
    noEmit: true,
    declaration: false,
    declarationMap: false,
    sourceMap: false,
    rootDir: '..',
    types: ['node'],
  },
  include: [
    './**/*.ts',
    '../**/*.genie.ts',
    '../.*.genie.ts',
    '../.github/**/*.genie.ts',
    '../**/.oxlintrc.json.genie.ts',
  ],
  exclude: ['../**/node_modules', '../**/dist', '../repos', '../examples'],
})
