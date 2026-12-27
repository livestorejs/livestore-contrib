import { tsconfigJson } from './genie/repo.ts'
import { rootTsconfigProjects } from './genie/tsconfig-projects.ts'

/** Projects that emit: `noEmit` and non-composite projects cannot be build references. */
const isTsconfigReferenceTarget = (tsconfig: { compilerOptions?: Readonly<Record<string, unknown>> }) =>
  tsconfig.compilerOptions?.composite !== false && tsconfig.compilerOptions?.noEmit !== true

export default tsconfigJson({
  files: [],
  references: rootTsconfigProjects
    .filter((project) => isTsconfigReferenceTarget(project.tsconfig.data))
    .map((project) => ({ path: `./${project.path}` }))
    .toSorted((a, b) => a.path.localeCompare(b.path)),
})
