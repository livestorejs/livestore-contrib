import type { WorkspaceIdentity } from '../repos/livestore/genie/lib/package-json.ts'
import { catalog as coreCatalog } from '../repos/livestore/genie/repo.ts'
import { coreOwnedPackageNames, contribPackageNames } from './internal.ts'
import { CONTRIB_REPO_NAME, defineCatalog } from './workspace.ts'

/**
 * Core's catalog (shared pins, Effect v4, LiveStore pins) is the base for every external version,
 * so a core bump moves contrib with it. Its helpers are non-enumerable, so spreading it copies only
 * the versions.
 */
const coreCatalogVersions: Omit<typeof coreCatalog, 'pick' | 'peers' | 'compose'> = coreCatalog

export const coreWorkspaceCatalog = Object.fromEntries(
  coreOwnedPackageNames.map((name) => [`@livestore/${name}`, 'workspace:*']),
) as Record<`@livestore/${(typeof coreOwnedPackageNames)[number]}`, 'workspace:*'>

export const livestoreContribWorkspaceCatalog = Object.fromEntries(
  contribPackageNames.map((name) => [`@livestore/${name}`, 'workspace:*']),
) as Record<`@livestore/${(typeof contribPackageNames)[number]}`, 'workspace:*'>

/**
 * Contrib-only catalog entries, spread last so they shadow core's.
 *
 * `@livestore/devtools-vite` is keyed to `LIVESTORE_RELEASE_VERSION` in core's
 * `livestoreOnlyCatalog` because core *republishes* the DevTools artifact under its own
 * release version, so during a core publish that version exists. Contrib sets the same env
 * var when packing a snapshot but only consumes devtools-vite, so inheriting core's entry
 * rewrites the dependency to a contrib snapshot version that is never published — the packed
 * tarballs then fail to install with ERR_PNPM_NO_MATCHING_VERSION.
 *
 * Pinning the plain version keeps the dependency resolvable regardless of what contrib is
 * publishing. Release generation selects the explicit core release version so mirrored stable/dev
 * cohorts do not retain this checkout's fallback; ordinary generation deliberately falls back to a
 * reviewed, published version.
 */
const requestedContribReleaseVersion = process.env.LIVESTORE_RELEASE_VERSION
const requestedCoreReleaseVersion = process.env.LIVESTORE_CORE_RELEASE_VERSION
const mirroredVersionPattern = /^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-dev\.(0|[1-9][0-9]*))?$/

const isMirroredRelease =
  requestedContribReleaseVersion === requestedCoreReleaseVersion &&
  requestedCoreReleaseVersion !== undefined &&
  mirroredVersionPattern.test(requestedCoreReleaseVersion)

export const contribCoreReleaseVersion = isMirroredRelease === true ? requestedCoreReleaseVersion : '0.5.1'

export const contribConsumedCoreArtifacts = {
  '@livestore/devtools-vite': contribCoreReleaseVersion,
} as const

export const livestoreContribOnlyCatalog = {
  ...contribConsumedCoreArtifacts,
} as const

export const catalog = defineCatalog({
  ...coreCatalogVersions,
  ...coreWorkspaceCatalog,
  ...livestoreContribWorkspaceCatalog,
  ...livestoreContribOnlyCatalog,
})

export const contribWorkspaceMember = (memberPath: string): WorkspaceIdentity => ({
  repoName: CONTRIB_REPO_NAME,
  memberPath,
})
