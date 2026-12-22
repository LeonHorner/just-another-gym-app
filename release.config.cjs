// semantic-release configuration. The toolchain is pinned in tools/release.
// Releases create a tag and a GitHub Release only; they never commit to main.
const { appendFileSync } = require('node:fs');

const tool = name => require.resolve(name, { paths: [`${__dirname}/tools/release`] });

const conventional = { preset: 'conventionalcommits' };

// Hands the next version to later workflow steps, also in a dry run.
const exposeVersion = {
  verifyRelease: async (_config, { nextRelease }) => {
    if (process.env.GITHUB_OUTPUT) {
      appendFileSync(process.env.GITHUB_OUTPUT, `version=${nextRelease.version}\n`);
    }
  },
};

// Stable file names keep the releases/latest/download links in README.md valid.
const assets = [
  { path: 'build/JustAnotherGymApp.ipa', label: 'iOS app (IPA, unsigned)' },
  { path: 'build/JustAnotherGymApp.apk', label: 'Android app (APK)' },
];

module.exports = {
  branches: ['main'],
  tagFormat: 'v${version}',
  plugins: [
    [tool('@semantic-release/commit-analyzer'), conventional],
    [tool('@semantic-release/release-notes-generator'), conventional],
    exposeVersion,
    [tool('@semantic-release/github'), { assets, successComment: false, failComment: false, releasedLabels: false }],
  ],
};
