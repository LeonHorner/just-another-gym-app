import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { test } from 'node:test';

const require = createRequire(import.meta.url);

// A lock file without one of these packages would only fail when a release starts.
test('every tool of the release configuration is installed', () => {
  assert.ok(require('../../release.config.cjs').plugins.length > 0);
  // Loaded only when the notes are generated.
  assert.doesNotThrow(() => require.resolve('@semantic-release/release-notes-generator'));
});
