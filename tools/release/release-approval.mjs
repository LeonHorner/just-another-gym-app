// semantic-release plugin: a minor or major release needs the approval that the
// owner gives when starting the Release workflow. Patch releases need none.
// It runs in the dry run before the builds and again before publishing.

const isTrue = value => value === true || value === 'true';

export function assertReleaseApproval({ type, version }, allowMinor, allowMajor) {
  if (!['patch', 'minor', 'major'].includes(type)) {
    throw new Error(`Unsupported release type '${type}' for ${version}.`);
  }
  // Minor is allowed unless it is switched off, so local dry runs need no setup.
  if (type === 'minor' && allowMinor !== undefined && !isTrue(allowMinor)) {
    throw new Error(
      `${version} is a minor release. To publish it, start the workflow again with 'Authorize a minor release' (allow_minor) switched on.`
    );
  }
  if (type === 'major' && !isTrue(allowMajor)) {
    throw new Error(
      `${version} is a major release because a commit contains a breaking change. If that is intended, start the workflow again with 'Authorize an intentional major release' (allow_major) switched on.`
    );
  }
}

export function assertExpectedVersion({ version }, expected) {
  if (expected && expected !== version) {
    throw new Error(`The builds have version ${expected}, but the release would be ${version}. Start the release again.`);
  }
}

export function verifyRelease(_config, { nextRelease, env, stdout }) {
  try {
    assertReleaseApproval(nextRelease, env.ALLOW_MINOR, env.ALLOW_MAJOR);
    assertExpectedVersion(nextRelease, env.EXPECTED_VERSION);
  } catch (error) {
    // Shows the reason on the summary page of the workflow run.
    if (env.GITHUB_ACTIONS) stdout.write(`::error::${error.message}\n`);
    throw error;
  }
}
