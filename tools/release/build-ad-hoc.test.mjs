import assert from 'node:assert/strict'
import { execFileSync, spawnSync } from 'node:child_process'
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { test } from 'node:test'

const values = {
  AD_HOC_TEAM_ID: 'ABCDE12345',
  AD_HOC_BUNDLE_ID: 'com.example.gym',
  AD_HOC_APP_PROFILE: 'Gym ad hoc',
  AD_HOC_LIVE_ACTIVITY_PROFILE: 'Gym Live Activity ad hoc',
  AD_HOC_URL: 'https://apps.example.com/gym',
}

/** Runs the script in a repository with one commit; xcodegen and xcodebuild are stubs. */
function build({ tag, env = {} }) {
  const root = mkdtempSync(join(tmpdir(), 'ad-hoc-'))
  const repo = join(root, 'repo')
  const bin = join(root, 'bin')
  mkdirSync(join(repo, 'tools/release'), { recursive: true })
  mkdirSync(join(repo, 'App'))
  mkdirSync(bin)
  cpSync('tools/release/build-ad-hoc.sh', join(repo, 'tools/release/build-ad-hoc.sh'))
  cpSync('.gitignore', join(repo, '.gitignore'))
  writeFileSync(join(bin, 'xcodegen'), `#!/bin/sh\ncp App/ad-hoc.yml '${root}/spec.yml'\n`, { mode: 0o755 })
  writeFileSync(
    join(bin, 'xcodebuild'),
    `#!/bin/sh
echo "$@" >> '${root}/xcodebuild.txt'
if [ "$1" = -exportArchive ]; then
  cp build/ad-hoc/ExportOptions.plist '${root}/'
  mkdir build/ad-hoc/export && touch build/ad-hoc/export/JustAnotherGymApp.ipa
fi
`,
    { mode: 0o755 },
  )
  const git = (...args) => execFileSync('git', args, { cwd: repo })
  git('init', '-q')
  git('add', '.')
  git('-c', 'user.name=Test', '-c', 'user.email=test@example.com', 'commit', '-qm', 'test')
  if (tag) git('tag', tag)
  const result = spawnSync('bash', ['tools/release/build-ad-hoc.sh'], {
    cwd: repo,
    encoding: 'utf8',
    env: { ...process.env, PATH: `${bin}:${process.env.PATH}`, ...values, ...env },
  })
  return { ...result, repo, read: (file) => readFileSync(join(root, file), 'utf8') }
}

test('signs app and Live Activity with their own profiles and versions the build', () => {
  const result = build({ tag: 'v1.2.0-beta.3' })
  assert.equal(result.status, 0, result.stderr)

  const spec = result.read('spec.yml')
  assert.match(spec, /JustAnotherGymApp:[^]*"com\.example\.gym"[^]*"Gym ad hoc"/)
  assert.match(spec, /"com\.example\.gym\.RestTimerLiveActivity"[^]*"Gym Live Activity ad hoc"/)
  assert.match(result.read('ExportOptions.plist'), /<key>com\.example\.gym<\/key><string>Gym ad hoc</)
  assert.match(
    result.read('xcodebuild.txt'),
    /MARKETING_VERSION=1\.2\.0 APP_DISPLAY_VERSION=1\.2\.0-beta\.3 CURRENT_PROJECT_VERSION=1 archive/,
  )
})

test('the manifest points to the built file and no signing values stay in the checkout', () => {
  const result = build({ tag: 'v1.2.0' })
  const ipa = 'JustAnotherGymApp-1.2.0-1.ipa'
  assert.ok(existsSync(join(result.repo, 'build/ad-hoc', ipa)))
  const manifest = readFileSync(join(result.repo, 'build/ad-hoc/manifest.plist'), 'utf8')
  assert.match(manifest, new RegExp(`<string>https://apps\\.example\\.com/gym/${ipa}</string>`))
  assert.match(manifest, /<key>bundle-identifier<\/key><string>com\.example\.gym</)
  assert.ok(!existsSync(join(result.repo, 'App/ad-hoc.yml')))
  assert.equal(execFileSync('git', ['status', '--porcelain'], { cwd: result.repo, encoding: 'utf8' }), '')
})

for (const [name, options, message] of [
  ['a commit without a release tag', {}, /release tag/],
  ['a missing value', { tag: 'v1.2.0', env: { AD_HOC_TEAM_ID: '' } }, /AD_HOC_TEAM_ID is not set/],
  ['an address without HTTPS', { tag: 'v1.2.0', env: { AD_HOC_URL: 'http://example.com' } }, /https/],
  ['a profile name that would break the files', { tag: 'v1.2.0', env: { AD_HOC_APP_PROFILE: 'a"b' } }, /profile name/],
]) {
  test(`refuses ${name}`, () => {
    const result = build(options)
    assert.notEqual(result.status, 0)
    assert.match(result.stderr, message)
  })
}
