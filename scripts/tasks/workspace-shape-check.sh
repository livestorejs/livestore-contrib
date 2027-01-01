#!/usr/bin/env bash
# Validate the contrib workspace shape: generated files never mention the retired devtools-web-common,
# package.json and pnpm-workspace.yaml agree on members, and the materialized core members are
# exactly the closure the contrib packages and examples need.
source "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"

node <<'NODE'
const fs = require('node:fs')

const generatedFiles = [
  'package.json',
  'pnpm-workspace.yaml',
  'tsconfig.check.json',
  'tsconfig.emit.json',
  '.oxlintrc.json',
  '.oxfmtrc.json',
]

const forbidden = ['devtools-web-common', '@livestore/devtools-web-common']
for (const file of generatedFiles) {
  const text = fs.readFileSync(file, 'utf8')
  for (const token of forbidden) {
    if (text.includes(token)) {
      throw new Error(file + ' contains ' + token)
    }
  }
}

const packageJson = JSON.parse(fs.readFileSync('package.json', 'utf8'))
const packageWorkspaces = packageJson.workspaces ?? []
if (!Array.isArray(packageWorkspaces)) {
  throw new Error('package.json workspaces must be an array')
}

const workspaceYaml = fs.readFileSync('pnpm-workspace.yaml', 'utf8')
const workspaceLines = workspaceYaml.split('\n')
const packagesStart = workspaceLines.indexOf('packages:')
if (packagesStart === -1) {
  throw new Error('pnpm-workspace.yaml must contain a packages block')
}
const packagesEndOffset = workspaceLines
  .slice(packagesStart + 1)
  .findIndex((line) => /^\S/.test(line))
const packagesEnd = packagesEndOffset === -1 ? workspaceLines.length : packagesStart + 1 + packagesEndOffset
const yamlPackages = workspaceLines
  .slice(packagesStart + 1, packagesEnd)
  .map((line) => line.match(/^  - (.+)$/)?.[1])
  .filter(Boolean)
const sort = (values) => [...values].sort()
if (JSON.stringify(sort(packageWorkspaces)) !== JSON.stringify(sort(yamlPackages))) {
  throw new Error('package.json and pnpm-workspace.yaml workspace members differ')
}

const coreMembers = packageWorkspaces.filter((path) =>
  path.startsWith('repos/livestore/packages/@livestore/'),
)
const contribMembers = packageWorkspaces.filter(
  (path) => path.startsWith('packages/@livestore/') || path.startsWith('examples/') || path.startsWith('tests/'),
)
if (contribMembers.includes('packages/@livestore/effect-playwright')) {
  throw new Error('effect-playwright must stay a materialized core workspace member')
}

if (coreMembers.length === 0) {
  throw new Error('expected materialized core workspace members under repos/livestore')
}
if (contribMembers.length === 0) {
  throw new Error('expected declared contrib package/example members')
}

for (const path of coreMembers) {
  if (!fs.existsSync(path)) {
    throw new Error('materialized core workspace member is missing: ' + path)
  }
}

// pnpm omits lockfile importers for workspace members under symlinked directories, so core
// must be a real checkout (the git submodule), never a symlink to one elsewhere.
const livestoreStat = fs.lstatSync('repos/livestore')
if (livestoreStat.isSymbolicLink()) {
  throw new Error('repos/livestore must be the core submodule checkout, not a symlink')
}

const packageManifests = contribMembers
  .map((memberPath) => `${memberPath}/package.json`)
  .filter((manifestPath) => fs.existsSync(manifestPath))
const coreMemberSet = new Set(coreMembers)
const expectedCoreMembers = new Set()
for (const manifestPath of packageManifests) {
  const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'))
  for (const path of manifest.$genie?.workspaceClosureDirs ?? []) {
    if (path.startsWith('repos/livestore/packages/@livestore/')) {
      expectedCoreMembers.add(path)
    }
  }
}

const corePackageNames = new Set(packageJson.$genie.coreOwnedPackageNames.map((name) => `@livestore/${name}`))
const dependencySections = ['dependencies', 'devDependencies', 'peerDependencies']
for (const memberPath of contribMembers.filter((path) => path.startsWith('examples/'))) {
  const manifest = JSON.parse(fs.readFileSync(`${memberPath}/package.json`, 'utf8'))
  for (const section of dependencySections) {
    for (const name of Object.keys(manifest[section] ?? {})) {
      if (corePackageNames.has(name)) {
        expectedCoreMembers.add(`repos/livestore/packages/@livestore/${name.slice('@livestore/'.length)}`)
      }
    }
  }
}

const expectedCoreMemberSet = new Set(expectedCoreMembers)
for (const path of expectedCoreMemberSet) {
  if (!coreMemberSet.has(path)) {
    throw new Error('expected core workspace member is missing from root workspace: ' + path)
  }
}
for (const path of coreMemberSet) {
  if (!expectedCoreMemberSet.has(path)) {
    throw new Error('unexpected core workspace member in root workspace: ' + path)
  }
}
NODE
