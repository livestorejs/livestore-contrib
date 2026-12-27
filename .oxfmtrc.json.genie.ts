import coreOxfmt from './repos/livestore/.oxfmtrc.json.genie.ts'
import { oxfmtConfig } from './genie/repo.ts'

const { ignorePatterns: coreIgnorePatterns, ...coreOxfmtOptions } = coreOxfmt.data

/**
 * Core's shared baseline ignores: everything up to its generated-manifest entries. The patterns
 * after that are core-repo paths (docs, Astro, Netlify) that do not exist here.
 */
const baseOxfmtIgnorePatterns = coreIgnorePatterns.slice(0, coreIgnorePatterns.indexOf('**/tsconfig.*.json') + 1)

export default oxfmtConfig({
  ...coreOxfmtOptions,
  printWidth: 120,
  ignorePatterns: [
    ...baseOxfmtIgnorePatterns,
    '**/node_modules/**',
    '**/.pnpm/**',
    '**/.pnpm-store/**',
    '**/dist/**',
    '**/tmp/**',
    '**/*.gen.ts',
    '**/*.gen.tsx',
    '**/*.generated.ts',
    '**/*.generated.tsx',
    '**/package.json',
    '**/tsconfig.json',
    '**/tsconfig.*.json',
    '**/*.mdx',
    'examples/**',
    'packages/@livestore/*/src/**',
    'packages/@livestore/*/test/**',
    'packages/@livestore/*/tests/**',
  ],
})
