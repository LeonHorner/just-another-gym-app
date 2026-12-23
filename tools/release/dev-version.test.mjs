import assert from 'node:assert/strict';
import { test } from 'node:test';
import { latestStable, nextVersion } from './dev-version.mjs';

test('is 1.0.0 before the first stable release', () => {
  assert.equal(nextVersion(undefined, ['feat!: a']), '1.0.0');
});

test('follows the largest change since the latest release', () => {
  assert.equal(nextVersion('1.2.3', ['fix: a', 'docs: b']), '1.2.4');
  assert.equal(nextVersion('1.2.3', ['fix: a', 'feat(app): b']), '1.3.0');
  assert.equal(nextVersion('1.2.3', ['feat: a', 'fix(app)!: b']), '2.0.0');
  assert.equal(nextVersion('1.2.3', ['fix: a\n\nText\n\nBREAKING CHANGE: b']), '2.0.0');
});

test('is newer than the release even without a fix or feature', () => {
  assert.equal(nextVersion('1.2.3', []), '1.2.4');
  assert.equal(nextVersion('1.2.3', ['docs: explain the feat: prefix']), '1.2.4');
});

test('finds the latest stable tag by number and ignores betas', () => {
  assert.equal(latestStable(['v1.9.0', 'v1.10.0', 'v1.11.0-beta.1', 'v2', 'other']), '1.10.0');
  assert.equal(latestStable(['v1.0.0-beta.1', '']), undefined);
});
