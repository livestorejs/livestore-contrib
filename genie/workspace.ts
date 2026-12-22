/**
 * Cross-repo package composition for the contrib workspace.
 *
 * Core's `genie/lib/package-json.ts` composes packages that all live in one repository: workspace
 * dependencies render as `workspace:^` and closure paths are repo-relative. Contrib depends on core
 * packages through the `repos/livestore` submodule, so a core package imported from
 * `repos/livestore/.../package.json.genie.ts` carries a core-relative `memberPath`. This module
 * re-roots such packages under `repos/<repo>/` and renders them as `link:` dependencies, then hands
 * the result to core's renderers unchanged.
 */

import path from 'node:path'

import {
  defineCatalog as defineCoreCatalog,
  type Catalog,
  type PackageJsonComposition,
  type PackageJsonData,
  packageJson as corePackageJson,
  type WorkspacePackage,
  type WorkspacePackageLike,
} from '../repos/livestore/genie/lib/package-json.ts'

export const CONTRIB_REPO_NAME = 'livestore-contrib'

type ComposeArgs = Parameters<Catalog<Record<string, string>>['compose']>[0]
type DependencyBucket = NonNullable<ComposeArgs['dependencies']>

/** Contrib-root-relative directory of a workspace package from any repository. */
const contribRootedPath = (workspace: { readonly repoName: string; readonly memberPath: string }) =>
  workspace.repoName === CONTRIB_REPO_NAME
    ? workspace.memberPath
    : `repos/${workspace.repoName}/${workspace.memberPath}`

const views = new WeakMap<WorkspacePackageLike, WorkspacePackageLike>()
const isView = new WeakSet<WorkspacePackageLike>()

/**
 * A core package as seen from the contrib root: same manifest data, member paths (its own and its
 * transitive workspace deps') prefixed with `repos/<repo>/`. Contrib packages are composed through
 * this module already, so they pass through unchanged.
 */
const contribView = (pkg: WorkspacePackageLike): WorkspacePackageLike => {
  if (pkg.meta.workspace.repoName === CONTRIB_REPO_NAME || isView.has(pkg) === true) return pkg
  const cached = views.get(pkg)
  if (cached !== undefined) return cached
  const view: WorkspacePackageLike = {
    data: pkg.data,
    meta: {
      workspace: {
        ...pkg.meta.workspace,
        memberPath: contribRootedPath(pkg.meta.workspace),
        deps: pkg.meta.workspace.deps.map(contribView),
      },
    },
  }
  views.set(pkg, view)
  isView.add(view)
  return view
}

const viewBucket = (bucket: DependencyBucket): DependencyBucket =>
  bucket.workspace === undefined ? bucket : { ...bucket, workspace: bucket.workspace.map(contribView) }

/** Re-root the workspace packages of every dependency bucket the composition declares. */
const viewBuckets = (args: ComposeArgs): ComposeArgs => {
  const viewed: { -readonly [K in keyof ComposeArgs]: ComposeArgs[K] } = { ...args }
  if (args.dependencies !== undefined) viewed.dependencies = viewBucket(args.dependencies)
  if (args.devDependencies !== undefined) viewed.devDependencies = viewBucket(args.devDependencies)
  if (args.peerDependencies !== undefined) viewed.peerDependencies = viewBucket(args.peerDependencies)
  return viewed
}

/**
 * Compose with core's catalog helper, then point every cross-repo workspace dependency at its
 * checkout with a `link:` path relative to the consuming package. Same-repo dependencies keep
 * core's `workspace:^`.
 */
const composeAcrossRepos = (
  compose: (args: ComposeArgs) => PackageJsonComposition,
  args: ComposeArgs,
): PackageJsonComposition => {
  const composition = compose(viewBuckets(args))
  const crossRepoLinks = new Map(
    [args.dependencies, args.devDependencies]
      .flatMap((bucket) => bucket?.workspace ?? [])
      .filter((pkg) => pkg.meta.workspace.repoName !== args.workspace.repoName && pkg.data.name !== undefined)
      .map((pkg) => [
        pkg.data.name!,
        `link:${path.posix.relative(args.workspace.memberPath, contribRootedPath(pkg.meta.workspace))}`,
      ]),
  )
  const relink = (deps: Readonly<Record<string, string>>) =>
    Object.fromEntries(Object.entries(deps).map(([name, spec]) => [name, crossRepoLinks.get(name) ?? spec]))
  return {
    ...composition,
    dependencies: relink(composition.dependencies),
    devDependencies: relink(composition.devDependencies),
  }
}

/** Core's {@link defineCoreCatalog} with a cross-repo aware `compose`. */
export const defineCatalog = <const T extends Record<string, string>>(versions: T): Catalog<T> => {
  const base = defineCoreCatalog(versions)
  const catalog: Record<string, string> = { ...versions }
  /** Core's helpers silently yield `undefined` for unknown names; fail generation instead. */
  const known = <K extends string>(keys: K[]) => {
    const missing = keys.filter((key) => Object.hasOwn(versions, key) === false)
    if (missing.length > 0) throw new Error(`Catalog has no version for: ${missing.join(', ')}`)
    return keys
  }
  const helpers = {
    pick: (...keys: (keyof T & string)[]) => base.pick(...known(keys)),
    peers: (...keys: (keyof T & string)[]) => base.peers(...known(keys)),
    compose: (args: ComposeArgs) => composeAcrossRepos(base.compose, args),
  }
  // Non-enumerable, as in core, so spreading a catalog only yields versions.
  for (const [key, value] of Object.entries(helpers)) Object.defineProperty(catalog, key, { value })
  return Object.freeze(catalog) as unknown as Catalog<T>
}

const emptyComposition: PackageJsonComposition = {
  dependencies: {},
  devDependencies: {},
  peerDependencies: {},
  workspace: { repoName: CONTRIB_REPO_NAME, memberPath: '.', deps: [] },
}

/**
 * Core's `packageJson`, plus a one-argument form for standalone manifests (e.g. the Discord bot's
 * nested workspace) that carry no workspace closure.
 */
export const packageJson = Object.assign(
  <const TData extends PackageJsonData>(
    data: TData,
    composition?: PackageJsonComposition,
  ): WorkspacePackage<TData & PackageJsonData> => {
    if (composition !== undefined) return corePackageJson(data, composition)
    const output = corePackageJson(data, emptyComposition)
    return {
      ...output,
      stringify: (ctx) => {
        const rendered = JSON.parse(output.stringify(ctx)) as { $genie: Record<string, unknown> }
        delete rendered.$genie.workspaceClosureDirs
        return `${JSON.stringify(rendered, null, 2)}\n`
      },
    }
  },
  {
    aggregateFromPackages: (args: Parameters<typeof corePackageJson.aggregateFromPackages>[0]) =>
      corePackageJson.aggregateFromPackages({ ...args, packages: args.packages.map(contribView) }),
  },
)
