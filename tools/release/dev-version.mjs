// Prints the version of a build that is not a release: the next version after the
// latest stable release, as X.Y.Z-dev or, for a pull request, X.Y.Z-pr.NUMBER.
// The size of the step follows docs/releasing.md. Releases do not use this, their
// version comes from semantic-release.
import { execFileSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';

const isBreaking = message =>
  /^\w+(\([^)]*\))?!:/.test(message) || /^BREAKING[ -]CHANGE:/m.test(message);
const isFeature = message => /^feat(\([^)]*\))?:/.test(message);

/** @param latest latest stable version, or undefined before the first one */
export function nextVersion(latest, messages) {
  if (!latest) return '1.0.0';
  const [major, minor, patch] = latest.split('.').map(Number);
  if (messages.some(isBreaking)) return `${major + 1}.0.0`;
  if (messages.some(isFeature)) return `${major}.${minor + 1}.0`;
  // Also without a fix, because the build is newer than the release.
  return `${major}.${minor}.${patch + 1}`;
}

/** Picks the latest stable version from Git tags, ignoring betas and other tags. */
export function latestStable(tags) {
  return tags
    .filter(tag => /^v\d+\.\d+\.\d+$/.test(tag))
    .map(tag => tag.slice(1))
    .sort((a, b) => a.localeCompare(b, 'en', { numeric: true }))
    .at(-1);
}

function main({ PR_NUMBER, PR_TITLE }) {
  const git = (...args) => execFileSync('git', args, { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 }).trim();
  // A pull request is checked out as its merge commit. Its first parent is main, and
  // its title becomes the squash commit. The number of commits on main as the build
  // number keeps every later build of main newer.
  const base = PR_NUMBER ? 'HEAD^1' : 'HEAD';
  const latest = latestStable(git('tag', '--merged', base).split('\n'));
  const messages = latest ? git('log', '-z', '--format=%B', `v${latest}..${base}`).split('\0') : [];
  if (PR_NUMBER) messages.push(PR_TITLE);
  const version = nextVersion(latest, messages);
  console.log(`version=${version}`);
  console.log(`display_version=${version}-${PR_NUMBER ? `pr.${PR_NUMBER}` : 'dev'}`);
  console.log(`build=${git('rev-list', '--count', base)}`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) main(process.env);
