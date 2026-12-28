import { oxfmtConfig } from './genie/repo.ts'
import { baseOxfmtIgnorePatterns, livestoreOxfmtOptions } from './repos/livestore/.oxfmtrc.json.genie.ts'

/** Core's LiveStore formatting options and shared baseline ignores, plus contrib-local ignores. */
export default oxfmtConfig({
  ...livestoreOxfmtOptions,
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
