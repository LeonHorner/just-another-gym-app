// semantic-release configuration. The toolchain is pinned in tools/release.
// Releases create a tag and a GitHub Release only; they never commit to main.
const tool = name => require.resolve(name, { paths: [`${__dirname}/tools/release`] });

const conventional = { preset: 'conventionalcommits' };

module.exports = {
  branches: ['main'],
  tagFormat: 'v${version}',
  plugins: [
    [tool('@semantic-release/commit-analyzer'), conventional],
    [tool('@semantic-release/release-notes-generator'), conventional],
    [tool('@semantic-release/github'), { successComment: false, failComment: false, releasedLabels: false }],
  ],
};
