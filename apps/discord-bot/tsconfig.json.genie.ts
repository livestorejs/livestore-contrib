import { baseTsconfigCompilerOptions, packageTsconfigExclude, tsconfigJson } from '../../genie/repo.ts'

const {
  target,
  lib,
  module,
  allowImportingTsExtensions,
  rewriteRelativeImportExtensions,
  resolveJsonModule,
  outDir,
  plugins: [effectLanguageService],
  declaration: _declaration,
  declarationMap: _declarationMap,
  sourceMap: _sourceMap,
  ...strictnessOptions
} = baseTsconfigCompilerOptions
const { allowedDuplicatedPackages: _allowedDuplicatedPackages, ...strictEffectGate } = effectLanguageService

/**
 * The bot is a standalone nested workspace (its own Effect cohort), so it keeps the explicit strict
 * baseline core's shared options omit as TypeScript defaults, and the full Effect diagnostics gate
 * without core's `@livestore/utils` duplicate-package allowance.
 */
export const discordBotCompilerOptions = {
  target,
  lib,
  module,
  moduleResolution: 'NodeNext',
  allowImportingTsExtensions,
  rewriteRelativeImportExtensions,
  resolveJsonModule,
  esModuleInterop: true,
  allowJs: false,
  declaration: false,
  declarationMap: false,
  sourceMap: false,
  outDir,
  strict: true,
  ...strictnessOptions,
  forceConsistentCasingInFileNames: true,
  plugins: [strictEffectGate],
  noEmit: true,
  types: ['node'],
} as const

export default tsconfigJson({
  compilerOptions: discordBotCompilerOptions,
  include: ['src/**/*.ts'],
  exclude: [...packageTsconfigExclude],
})
