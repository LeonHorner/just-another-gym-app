import assert from 'node:assert/strict';
import { test } from 'node:test';
import { assertExpectedVersion, assertReleaseApproval, verifyRelease } from './release-approval.mjs';

const inputs = [undefined, true, 'true', false, 'false', '', 'TRUE'];
const approved = value => value === true || value === 'true';

test('a patch release needs no approval', () => {
  for (const minor of inputs) {
    for (const major of inputs) {
      assert.doesNotThrow(() => assertReleaseApproval({ type: 'patch', version: '1.0.1' }, minor, major));
    }
  }
});

test('a minor release depends only on allow_minor and is allowed when it is not set', () => {
  for (const minor of inputs) {
    for (const major of inputs) {
      const check = () => assertReleaseApproval({ type: 'minor', version: '1.1.0' }, minor, major);
      if (minor === undefined || approved(minor)) assert.doesNotThrow(check);
      else assert.throws(check, /1\.1\.0 is a minor release.*allow_minor/);
    }
  }
});

test('a major release depends only on allow_major and is refused when it is not set', () => {
  for (const minor of inputs) {
    for (const major of inputs) {
      const check = () => assertReleaseApproval({ type: 'major', version: '2.0.0' }, minor, major);
      if (approved(major)) assert.doesNotThrow(check);
      else assert.throws(check, /2\.0\.0 is a major release.*allow_major/);
    }
  }
});

test('an unknown release type is refused', () => {
  assert.throws(() => assertReleaseApproval({ type: 'premajor', version: '2.0.0' }, true, true), /Unsupported/);
});

test('the version must match the builds once they exist', () => {
  assert.doesNotThrow(() => assertExpectedVersion({ version: '1.1.0' }, undefined));
  assert.doesNotThrow(() => assertExpectedVersion({ version: '1.1.0' }, '1.1.0'));
  assert.throws(() => assertExpectedVersion({ version: '1.2.0' }, '1.1.0'), /1\.1\.0.*1\.2\.0/);
});

test('verifyRelease reads the workflow inputs and reports a refusal on the run page', () => {
  const output = [];
  const context = env => ({
    nextRelease: { type: 'major', version: '2.0.0' },
    env: { GITHUB_ACTIONS: 'true', ...env },
    stdout: { write: text => output.push(text) },
  });
  assert.throws(() => verifyRelease({}, context({ ALLOW_MINOR: 'true', ALLOW_MAJOR: 'false' })), /allow_major/);
  assert.match(output.join(''), /^::error::2\.0\.0 is a major release/);
  assert.doesNotThrow(() => verifyRelease({}, context({ ALLOW_MAJOR: 'true' })));
});
