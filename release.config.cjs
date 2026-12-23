// semantic-release configuration. The toolchain is pinned in tools/release.
// Releases create a tag and a GitHub Release only; they never commit to main.
const { appendFileSync, writeFileSync } = require('node:fs');
const { pathToFileURL } = require('node:url');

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

// Reuses semantic-release's generated notes when publishing a beta pre-release.
const generateNotesWithExport = {
  generateNotes: async (pluginConfig, context) => {
    const mod = await import(pathToFileURL(tool('@semantic-release/release-notes-generator')).href);
    const generator = mod.generateNotes ?? mod.default?.generateNotes;
    const notes = await generator(pluginConfig, context);
    if (process.env.RELEASE_NOTES_FILE && notes) {
      writeFileSync(process.env.RELEASE_NOTES_FILE, notes);
    }
    return notes;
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
    [generateNotesWithExport, conventional],
    `${__dirname}/tools/release/release-approval.mjs`,
    exposeVersion,
    [tool('@semantic-release/github'), { assets, successComment: false, failComment: false, releasedLabels: false }],
  ],
};
