import { oxlintConfig } from './genie/repo.ts'
import {
  livestoreOxlintCategories,
  livestoreOxlintIgnorePatterns,
  livestoreOxlintOverrides,
  livestoreOxlintPlugins,
  livestoreOxlintRules,
} from './repos/livestore/.oxlintrc.json.genie.ts'

export default oxlintConfig({
  plugins: [...new Set(livestoreOxlintPlugins)],
  // Core's vendored `overeng/*` rules, loaded from the core checkout.
  jsPlugins: ['./repos/livestore/scripts/oxlint/mod.ts'],
  categories: livestoreOxlintCategories,
  rules: livestoreOxlintRules,
  ignorePatterns: [
    ...livestoreOxlintIgnorePatterns,
    '**/node_modules/**',
    '**/.pnpm/**',
    '**/.pnpm-store/**',
    '**/dist/**',
    '**/.devenv/**',
    '**/tmp/**',
    '**/playwright-report/**',
    '**/test-results/**',
    '**/.vite/**',
    'examples/**',
  ],
  overrides: livestoreOxlintOverrides,
})
