import { textFileArtifact } from '../../genie/repo.ts'

// The PR snapshot validator is shared with core, which keeps it as a verbatim template.
export default textFileArtifact(
  new URL('../../repos/livestore/genie/templates/pr-snapshot-artifact.test.mjs', import.meta.url),
)
